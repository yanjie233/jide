import asyncio
import json
import sqlite3
import threading
import time
from concurrent.futures import ThreadPoolExecutor

import httpx
import pytest
from fastapi.testclient import TestClient

from server.app import create_app, hash_password


def client(tmp_path):
    secret = {"admin_password_hash": hash_password("quote'\"$;<safe>"), "session_secret": "test-session-secret"}
    app = create_app(tmp_path / "state.sqlite3", secret)
    return TestClient(app, base_url="https://testserver")


def login(c):
    r = c.post("/api/admin/login", json={"password": "quote'\"$;<safe>"})
    assert r.status_code == 200
    return {"X-CSRF-Token": r.json()["csrf"]}


def device(c, headers, name="phone"):
    r = c.post("/api/admin/pairing", headers=headers, json={"expires_hours": 24})
    assert r.status_code == 200
    code = r.json()["code"]
    r = c.post("/api/pair", json={"code": code, "name": name})
    assert r.status_code == 200
    assert c.post("/api/pair", json={"code": code, "name": name}).status_code == 401
    return {"Authorization": "Bearer " + r.json()["token"]}


def task(task_id="one", title="取快递"):
    return {"id": task_id, "title": title, "status": "pending", "priority": 3,
            "updatedAt": "2026-12-10T12:00:00Z", "createdAt": "2026-12-10T12:00:00Z"}


def exchange(c, auth, changes=None, cursor=0):
    r = c.post("/api/sync", headers=auth, json={"cursor": cursor, "changes": changes or []})
    assert r.status_code == 200, r.text
    return r.json()


def test_health_reports_async_jobs_version(tmp_path):
    with client(tmp_path) as c:
        assert c.get("/api/health").json() == {"ok": True, "service": "jide-cloud", "version": "0.2.9-beta.1", "protocol": 1}


def test_auth_cookie_csrf_and_injection(tmp_path):
    c = client(tmp_path)
    assert c.get("/api/admin/overview").status_code == 401
    assert c.post("/api/admin/login", json={"password": "' OR 1=1--"}).status_code == 401
    headers = login(c)
    cookie = c.cookies.get("jide_session")
    assert cookie and "quote" not in cookie
    assert c.post("/api/admin/pairing", json={}).status_code == 403
    assert c.get("/api/admin/overview").status_code == 200
    assert c.post("/api/admin/logout", headers=headers).status_code == 200
    assert c.get("/api/admin/overview").status_code == 401


def test_sync_two_devices_idempotence_tombstone_and_stale_edit(tmp_path):
    c = client(tmp_path)
    h = login(c)
    a, b = device(c, h, "A"), device(c, h, "B")
    first = exchange(c, a, [{"id": "one", "base_rev": 0, "deleted": False, "data": task()}])
    assert first["items"][0]["data"]["title"] == "取快递"
    rev = first["items"][0]["rev"]
    assert exchange(c, b)["items"] == first["items"]
    repeated = exchange(c, a, [{"id": "one", "base_rev": 0, "deleted": False, "data": task()}])
    assert repeated["cursor"] == first["cursor"]
    deleted = exchange(c, a, [{"id": "one", "base_rev": rev, "deleted": True, "data": None}])
    assert deleted["items"][0]["deleted"] is True
    stale = exchange(c, b, [{"id": "one", "base_rev": rev, "deleted": False, "data": task(title="旧手机编辑")}])
    assert stale["items"][0]["deleted"] is True
    assert stale["conflicts"] == ["one"]
    assert exchange(c, b, cursor=first["cursor"])["items"][0]["deleted"] is True
    assert exchange(c, b, cursor=deleted["cursor"])["items"] == []


def test_atomic_validation_and_device_revocation(tmp_path):
    c = client(tmp_path)
    h = login(c)
    auth = device(c, h)
    r = c.post("/api/sync", headers=auth, json={"cursor": 0, "changes": [
        {"id": "one", "base_rev": 0, "deleted": False, "data": task()},
        {"id": "bad", "base_rev": 0, "deleted": False, "data": {"id": "bad", "title": ""}},
    ]})
    assert r.status_code == 422
    assert exchange(c, auth)["items"] == []
    overview = c.get("/api/admin/overview").json()
    dev_id = overview["devices"][0]["id"]
    assert c.delete(f"/api/admin/devices/{dev_id}", headers=h).status_code == 200
    assert c.post("/api/sync", headers=auth, json={"cursor": 0, "changes": []}).status_code == 401


def test_ai_schema_proxy_and_key_redaction(tmp_path):
    c = client(tmp_path)
    h = login(c)
    auth = device(c, h)
    assert c.post("/api/ai/parse", headers=auth, json={"text": "买牛奶", "now": "2026-12-10T20:00:00+08:00", "timeout_seconds": 5}).status_code == 503
    config = {"enabled": True, "base_url": "https://provider.example/v1", "api_key": "provider-secret", "model": "test-model", "timeout_seconds": 12}
    assert c.put("/api/admin/ai", headers=h, json=config).status_code == 200
    saved = c.get("/api/admin/ai").json()
    assert saved["has_key"] is True and "provider-secret" not in json.dumps(saved)
    def handler(request):
        body = json.loads(request.content)
        assert request.url.path == "/v1/chat/completions"
        assert request.headers["Authorization"] == "Bearer provider-secret"
        assert body["stream"] is False and body["model"] == "test-model"
        content = {"title": "买牛奶", "priority": 2, "due": None, "anchor": "超市", "note": "", "repeat": "不重复"}
        return httpx.Response(200, json={"choices": [{"message": {"content": json.dumps(content)}}]})
    c.app.state.ai_transport = httpx.MockTransport(handler)
    result = c.post("/api/ai/parse", headers=auth, json={"text": "买牛奶", "now": "2026-12-10T20:00:00+08:00", "timeout_seconds": 5})
    assert result.status_code == 200, result.text
    assert result.json()["title"] == "买牛奶"
    assert exchange(c, auth)["items"] == []  # AI never writes cloud tasks directly.
    c.app.state.ai_transport = httpx.MockTransport(lambda _: httpx.Response(200, json={"choices": [{"message": {"content": '{"title":"bad","priority":99}'}}]}))
    assert c.post("/api/ai/parse", headers=auth, json={"text": "x", "now": "2026-12-10T20:00:00+08:00", "timeout_seconds": 5}).status_code == 502


def configure_ai(c, headers, timeout_seconds=12):
    config = {"enabled": True, "base_url": "https://provider.example/v1", "api_key": "provider-secret", "model": "test-model", "timeout_seconds": timeout_seconds}
    assert c.put("/api/admin/ai", headers=headers, json=config).status_code == 200


def ai_input(request_id=None, timeout_seconds=5):
    body = {"text": "去超市买牛奶", "now": "2026-12-10T20:00:00+08:00", "timeout_seconds": timeout_seconds}
    if request_id is not None:
        body["request_id"] = request_id
    return body


def ai_task():
    return {"title": "买牛奶", "priority": 2, "due": None, "anchor": "超市", "note": "识别完成", "repeat": "不重复"}


def ai_response(content=None):
    return httpx.Response(200, json={"choices": [{"message": {"content": json.dumps(ai_task() if content is None else content, ensure_ascii=False)}}]})


def wait_for_job(c, auth, job_id, timeout=3):
    deadline = time.monotonic() + timeout
    value = None
    while time.monotonic() < deadline:
        response = c.get(f"/api/ai/jobs/{job_id}", headers=auth)
        assert response.status_code == 200, response.text
        value = response.json()
        if value["status"] in {"completed", "failed"}:
            return value
        time.sleep(0.01)
    raise AssertionError(f"AI job did not finish: {value}")


def test_async_ai_job_returns_before_slow_upstream_and_is_idempotent(tmp_path):
    started, release, finished = threading.Event(), threading.Event(), threading.Event()
    calls = []

    async def handler(request):
        calls.append(json.loads(request.content))
        started.set()
        while not release.is_set():
            await asyncio.sleep(0.01)
        finished.set()
        return ai_response()

    with client(tmp_path) as c:
        h = login(c)
        auth = device(c, h)
        configure_ai(c, h)
        c.app.state.ai_transport = httpx.MockTransport(handler)
        request_body = ai_input("stable-request-1234567890")
        try:
            before = time.monotonic()
            submitted = c.post("/api/ai/jobs", headers=auth, json=request_body)
            elapsed = time.monotonic() - before
            assert submitted.status_code == 202, submitted.text
            assert elapsed < 0.5
            assert started.wait(1)
            assert not finished.is_set()
            job_id = submitted.json()["job_id"]
            assert job_id == request_body["request_id"]
            pending = c.get(f"/api/ai/jobs/{job_id}", headers=auth).json()
            assert pending == {"job_id": job_id, "status": "running", "result": None, "error": None}
            with sqlite3.connect(tmp_path / "state.sqlite3") as con:
                stored = con.execute("SELECT request_data FROM ai_jobs WHERE job_id=?", (job_id,)).fetchone()
                assert json.loads(stored[0]) == request_body
            repeated = c.post("/api/ai/jobs", headers=auth, json={**request_body, "text": "重复投递不得覆盖"})
            assert repeated.status_code == 202
            assert repeated.json()["job_id"] == job_id
            assert repeated.json()["status"] == "running"
            assert len(calls) == 1
        finally:
            release.set()
        result = wait_for_job(c, auth, job_id)
        assert result == {"job_id": job_id, "status": "completed", "result": ai_task(), "error": None}
        repeated = c.post("/api/ai/jobs", headers=auth, json=request_body)
        assert repeated.status_code == 202 and repeated.json()["status"] == "completed"
        assert len(calls) == 1
        assert exchange(c, auth)["items"] == []  # AI only returns a proposal.
        with sqlite3.connect(tmp_path / "state.sqlite3") as con:
            assert con.execute("SELECT request_data FROM ai_jobs WHERE job_id=?", (job_id,)).fetchone()[0] is None


@pytest.mark.parametrize("old_outcome", ["completed", "cancelled"])
def test_expired_ai_job_cannot_write_result_into_reused_request_id(tmp_path, old_outcome):
    old_started, new_started = threading.Event(), threading.Event()
    release_old, release_new = threading.Event(), threading.Event()

    async def handler(request):
        text = json.loads(json.loads(request.content)["messages"][1]["content"])["text"]
        started, release = (old_started, release_old) if text == "旧设备的私有内容" else (new_started, release_new)
        started.set()
        while not release.is_set():
            await asyncio.sleep(0.005)
        return ai_response({**ai_task(), "title": text})

    with client(tmp_path) as c:
        h = login(c)
        old_auth, new_auth = device(c, h, "old"), device(c, h, "new")
        configure_ai(c, h)
        c.app.state.ai_transport = httpx.MockTransport(handler)
        body = ai_input("reused-after-expiry-123456")
        try:
            assert c.post("/api/ai/jobs", headers=old_auth, json={**body, "text": "旧设备的私有内容"}).status_code == 202
            assert old_started.wait(1)
            old_tasks = list(c.app.state.ai_job_tasks)
            with sqlite3.connect(tmp_path / "state.sqlite3") as con:
                con.execute("UPDATE ai_jobs SET expires=? WHERE job_id=?", (time.time() - 1, body["request_id"]))
            assert c.post("/api/ai/jobs", headers=new_auth, json={**body, "text": "新设备的内容"}).status_code == 202
            assert new_started.wait(1)
            if old_outcome == "completed":
                release_old.set()

            async def wait_for_old_execution():
                if old_outcome == "cancelled":
                    for task in old_tasks:
                        task.cancel()
                await asyncio.gather(*old_tasks, return_exceptions=True)

            c.portal.call(wait_for_old_execution)
            new_job = c.get(f"/api/ai/jobs/{body['request_id']}", headers=new_auth).json()
            assert new_job == {"job_id": body["request_id"], "status": "running", "result": None, "error": None}
            assert c.get(f"/api/ai/jobs/{body['request_id']}", headers=old_auth).status_code == 404
        finally:
            release_old.set()
            release_new.set()
        completed = wait_for_job(c, new_auth, body["request_id"])
        assert completed["status"] == "completed" and completed["result"]["title"] == "新设备的内容"


def short_ai_db_timeout(monkeypatch):
    real_connect = sqlite3.connect
    blocked = threading.Event()
    failures = []

    class Connection(sqlite3.Connection):
        def execute(self, sql, parameters=()):
            try:
                return super().execute(sql, parameters)
            except sqlite3.OperationalError as exc:
                if sql.startswith("UPDATE ai_jobs") and "locked" in str(exc):
                    failures.append(sql)
                    blocked.set()
                raise

    def connect(*args, **kwargs):
        kwargs.update(timeout=0.005, factory=Connection)
        return real_connect(*args, **kwargs)

    monkeypatch.setattr("server.app.sqlite3.connect", connect)
    return real_connect, blocked, failures


def test_ai_job_retries_final_write_after_sqlite_lock(tmp_path, monkeypatch):
    real_connect, blocked, failures = short_ai_db_timeout(monkeypatch)
    started, release = threading.Event(), threading.Event()
    calls = []

    async def handler(request):
        calls.append(request)
        started.set()
        while not release.is_set():
            await asyncio.sleep(0.005)
        return ai_response()

    with client(tmp_path) as c:
        h = login(c)
        auth = device(c, h)
        configure_ai(c, h)
        c.app.state.ai_transport = httpx.MockTransport(handler)
        body = ai_input("locked-final-write-123456")
        assert c.post("/api/ai/jobs", headers=auth, json=body).status_code == 202
        assert started.wait(1)
        blocker = real_connect(tmp_path / "state.sqlite3")
        try:
            blocker.execute("BEGIN IMMEDIATE")
            release.set()
            assert blocked.wait(1), "The real SQLite write lock was not reached"
        finally:
            blocker.rollback()
            blocker.close()
            release.set()
        result = wait_for_job(c, auth, body["request_id"])
        assert result["status"] == "completed" and result["result"] == ai_task()
        assert failures and len(calls) == 1
        assert c.post("/api/ai/jobs", headers=auth, json=body).json()["status"] == "completed"
        assert len(calls) == 1


@pytest.mark.parametrize("recovery", ["get", "post"])
def test_ai_job_recovers_after_persistent_write_lock(tmp_path, monkeypatch, recovery):
    real_connect, blocked, failures = short_ai_db_timeout(monkeypatch)
    started, release = threading.Event(), threading.Event()
    calls = []

    async def handler(request):
        calls.append(request)
        started.set()
        while not release.is_set():
            await asyncio.sleep(0.005)
        return ai_response()

    with client(tmp_path) as c:
        h = login(c)
        auth = device(c, h)
        configure_ai(c, h)
        c.app.state.ai_transport = httpx.MockTransport(handler)
        body = ai_input("persistent-lock-recovery-123456")
        assert c.post("/api/ai/jobs", headers=auth, json=body).status_code == 202
        assert started.wait(1)
        blocker = real_connect(tmp_path / "state.sqlite3")
        try:
            blocker.execute("BEGIN IMMEDIATE")
            release.set()
            assert blocked.wait(1)

            async def wait_for_bounded_exit():
                await asyncio.wait_for(asyncio.gather(*list(c.app.state.ai_job_tasks), return_exceptions=True), 2)

            c.portal.call(wait_for_bounded_exit)
            assert 1 <= len(failures) <= 4
        finally:
            blocker.rollback()
            blocker.close()
            release.set()
        with real_connect(tmp_path / "state.sqlite3") as con:
            status, payload = con.execute("SELECT status,request_data FROM ai_jobs WHERE job_id=?", (body["request_id"],)).fetchone()
            assert status == "running" and json.loads(payload) == body
        if recovery == "post":
            assert c.post("/api/ai/jobs", headers=auth, json=body).status_code == 202
        result = wait_for_job(c, auth, body["request_id"])
        assert result["status"] == "completed" and result["result"] == ai_task()
        assert len(calls) == 2
        assert c.post("/api/ai/jobs", headers=auth, json=body).json()["status"] == "completed"
        assert len(calls) == 2


def test_ai_job_shutdown_preserves_request_and_restart_recovers_it(tmp_path):
    started, cancelled = threading.Event(), threading.Event()

    async def interrupted_upstream(request):
        started.set()
        try:
            await asyncio.sleep(30)
        finally:
            cancelled.set()
        return ai_response()

    request_body = ai_input("restart-request-1234567890", timeout_seconds=17)
    with client(tmp_path) as c:
        h = login(c)
        auth = device(c, h)
        configure_ai(c, h, timeout_seconds=19)
        c.app.state.ai_transport = httpx.MockTransport(interrupted_upstream)
        submitted = c.post("/api/ai/jobs", headers=auth, json=request_body)
        assert submitted.status_code == 202
        job_id = submitted.json()["job_id"]
        assert started.wait(1)
    assert cancelled.wait(1)
    with sqlite3.connect(tmp_path / "state.sqlite3") as con:
        status, payload = con.execute("SELECT status,request_data FROM ai_jobs WHERE job_id=?", (job_id,)).fetchone()
        assert status == "queued"  # Shutdown hands unfinished work back to durable storage.
        assert json.loads(payload) == request_body

    resumed = client(tmp_path)
    calls = []

    def recovered_upstream(request):
        calls.append(json.loads(request.content))
        return ai_response()

    resumed.app.state.ai_transport = httpx.MockTransport(recovered_upstream)
    with resumed as c:
        result = wait_for_job(c, auth, job_id)
        assert result["status"] == "completed" and result["result"] == ai_task()
        assert len(calls) == 1
        assert json.loads(calls[0]["messages"][1]["content"]) == {"text": request_body["text"], "now": request_body["now"]}
        assert c.post("/api/ai/jobs", headers=auth, json=request_body).json()["status"] == "completed"
        assert len(calls) == 1


def test_completed_ai_job_survives_app_close_and_seven_day_retention(tmp_path, monkeypatch):
    with client(tmp_path) as c:
        h = login(c)
        auth = device(c, h)
        configure_ai(c, h)
        c.app.state.ai_transport = httpx.MockTransport(lambda _: ai_response())
        submitted = c.post("/api/ai/jobs", headers=auth, json=ai_input())
        assert submitted.status_code == 202
        assert submitted.json()["expires_in"] == 7 * 86400
        job_id = submitted.json()["job_id"]
        original = wait_for_job(c, auth, job_id)
    with sqlite3.connect(tmp_path / "state.sqlite3") as con:
        created, expires = con.execute("SELECT created,expires FROM ai_jobs WHERE job_id=?", (job_id,)).fetchone()
        assert expires >= created + 7 * 86400
    clock = time.time()
    monkeypatch.setattr("server.app.time.time", lambda: clock + 16 * 60)
    with client(tmp_path) as c:
        assert c.get(f"/api/ai/jobs/{job_id}", headers=auth).json() == original
        monkeypatch.setattr("server.app.time.time", lambda: clock + 6 * 86400)
        assert c.get(f"/api/ai/jobs/{job_id}", headers=auth).json() == original
        monkeypatch.setattr("server.app.time.time", lambda: expires)
        assert c.get(f"/api/ai/jobs/{job_id}", headers=auth).status_code == 404


def test_ai_jobs_keep_waiting_work_queued_and_limit_global_concurrency(tmp_path):
    release, three_started = threading.Event(), threading.Event()
    active, peak, calls = 0, 0, 0

    async def handler(request):
        nonlocal active, peak, calls
        active += 1
        calls += 1
        peak = max(peak, active)
        if active == 3:
            three_started.set()
        try:
            while not release.is_set():
                await asyncio.sleep(0.01)
            return ai_response()
        finally:
            active -= 1

    with client(tmp_path) as c:
        h = login(c)
        auth = device(c, h)
        configure_ai(c, h)
        c.app.state.ai_transport = httpx.MockTransport(handler)
        job_ids = []
        try:
            for _ in range(3):
                response = c.post("/api/ai/jobs", headers=auth, json=ai_input())
                assert response.status_code == 202
                job_ids.append(response.json()["job_id"])
            assert three_started.wait(1)
            response = c.post("/api/ai/jobs", headers=auth, json=ai_input(timeout_seconds=1))
            assert response.status_code == 202
            queued_id = response.json()["job_id"]
            job_ids.append(queued_id)
            assert c.get(f"/api/ai/jobs/{queued_id}", headers=auth).json()["status"] == "queued"
            time.sleep(1.1)  # A job's upstream timeout starts once its slot is available.
            assert c.get(f"/api/ai/jobs/{queued_id}", headers=auth).json()["status"] == "queued"
            assert calls == 3
        finally:
            release.set()
        for job_id in job_ids:
            assert wait_for_job(c, auth, job_id)["status"] == "completed"
        assert calls == 4 and peak == 3


def test_ai_job_startup_recovers_queued_and_running_and_fails_missing_requests(tmp_path):
    with client(tmp_path) as c:
        h = login(c)
        auth = device(c, h)
        configure_ai(c, h)
    now = time.time()
    with sqlite3.connect(tmp_path / "state.sqlite3") as con:
        device_id = con.execute("SELECT id FROM devices").fetchone()[0]
        for job_id, status, payload in [
            ("queued-after-crash-1234", "queued", json.dumps(ai_input("queued-after-crash-1234"))),
            ("running-after-crash-123", "running", json.dumps(ai_input("running-after-crash-123"))),
            ("missing-request-123456", "queued", None),
            ("invalid-request-123456", "running", '{"text": "incomplete"}'),
            ("expired-request-123456", "running", json.dumps(ai_input())),
        ]:
            con.execute(
                "INSERT INTO ai_jobs(job_id,device_id,status,request_data,created,expires) VALUES(?,?,?,?,?,?)",
                (job_id, device_id, status, payload, now - 100, now - 1 if job_id.startswith("expired") else now + 100),
            )
    resumed = client(tmp_path)
    calls = []

    def handler(request):
        calls.append(request)
        return ai_response()

    resumed.app.state.ai_transport = httpx.MockTransport(handler)
    with resumed as c:
        for job_id in ["missing-request-123456", "invalid-request-123456"]:
            result = c.get(f"/api/ai/jobs/{job_id}", headers=auth).json()
            assert result["status"] == "failed" and result["error"] and result["result"] is None
        for job_id in ["queued-after-crash-1234", "running-after-crash-123"]:
            assert wait_for_job(c, auth, job_id)["status"] == "completed"
        assert len(calls) == 2
        assert c.get("/api/ai/jobs/expired-request-123456", headers=auth).status_code == 404
    with sqlite3.connect(tmp_path / "state.sqlite3") as con:
        assert con.execute("SELECT COUNT(*) FROM ai_jobs WHERE request_data IS NOT NULL").fetchone()[0] == 0


@pytest.mark.parametrize("content", [
    {**ai_task(), "priority": True},
    {**ai_task(), "priority": "2"},
    {**ai_task(), "priority": 9},
    {**ai_task(), "title": "  "},
    {**ai_task(), "due": "2026-12-11T12:00:00"},
    {**ai_task(), "unexpected": "field"},
    [ai_task()],
])
def test_ai_job_invalid_output_is_a_persisted_failure(tmp_path, content):
    calls = []

    def handler(request):
        calls.append(request)
        return ai_response(content)

    with client(tmp_path) as c:
        h = login(c)
        auth = device(c, h)
        configure_ai(c, h)
        c.app.state.ai_transport = httpx.MockTransport(handler)
        body = ai_input("invalid-output-1234567890")
        response = c.post("/api/ai/jobs", headers=auth, json=body)
        assert response.status_code == 202
        job_id = response.json()["job_id"]
        result = wait_for_job(c, auth, job_id)
        assert result["status"] == "failed" and result["result"] is None
        assert "不符合任务格式" in result["error"]
        assert "provider-secret" not in json.dumps(result)
        assert c.post("/api/ai/jobs", headers=auth, json=body).json()["status"] == "failed"
        assert len(calls) == 1
        assert exchange(c, auth)["items"] == []
    with client(tmp_path) as c:
        assert c.get(f"/api/ai/jobs/{job_id}", headers=auth).json() == result
    with sqlite3.connect(tmp_path / "state.sqlite3") as con:
        assert con.execute("SELECT request_data FROM ai_jobs WHERE job_id=?", (job_id,)).fetchone()[0] is None


@pytest.mark.parametrize(("configured_timeout", "request_timeout"), [(1, 5), (5, 1)])
def test_ai_job_timeout_uses_the_shorter_setting(tmp_path, configured_timeout, request_timeout):
    cancelled = threading.Event()

    async def handler(request):
        try:
            await asyncio.sleep(10)
        finally:
            cancelled.set()
        return ai_response()

    with client(tmp_path) as c:
        h = login(c)
        auth = device(c, h)
        configure_ai(c, h, configured_timeout)
        c.app.state.ai_transport = httpx.MockTransport(handler)
        before = time.monotonic()
        response = c.post("/api/ai/jobs", headers=auth, json=ai_input(timeout_seconds=request_timeout))
        assert response.status_code == 202
        job_id = response.json()["job_id"]
        result = wait_for_job(c, auth, job_id)
        assert 0.8 <= time.monotonic() - before < 2.5
        assert cancelled.is_set()
        assert result["status"] == "failed" and result["result"] is None
        assert "超时" in result["error"]
        with sqlite3.connect(tmp_path / "state.sqlite3") as con:
            assert con.execute("SELECT request_data FROM ai_jobs WHERE job_id=?", (job_id,)).fetchone()[0] is None


@pytest.mark.parametrize("failure", ["disabled", "http", "network"])
def test_ai_job_upstream_errors_are_durable_and_do_not_expose_credentials(tmp_path, failure):
    with client(tmp_path) as c:
        h = login(c)
        auth = device(c, h)
        if failure != "disabled":
            configure_ai(c, h)

        def handler(request):
            if failure == "network":
                raise httpx.ConnectError("provider-secret", request=request)
            return httpx.Response(401, text="provider-secret")

        c.app.state.ai_transport = httpx.MockTransport(handler)
        response = c.post("/api/ai/jobs", headers=auth, json=ai_input())
        assert response.status_code == 202
        result = wait_for_job(c, auth, response.json()["job_id"])
        assert result["status"] == "failed" and result["result"] is None and result["error"]
        assert "provider-secret" not in json.dumps(result)


def test_ai_jobs_are_device_scoped_and_revocation_blocks_access(tmp_path):
    with client(tmp_path) as c:
        h = login(c)
        a, b = device(c, h, "A"), device(c, h, "B")
        configure_ai(c, h)
        c.app.state.ai_transport = httpx.MockTransport(lambda _: ai_response())
        body = ai_input("device-scope-1234567890")
        assert c.post("/api/ai/jobs", json=body).status_code == 401
        response = c.post("/api/ai/jobs", headers=a, json=body)
        assert response.status_code == 202
        job_id = response.json()["job_id"]
        original = wait_for_job(c, a, job_id)
        assert c.get(f"/api/ai/jobs/{job_id}").status_code == 401
        assert c.get(f"/api/ai/jobs/{job_id}", headers=b).status_code == 404
        conflict = c.post("/api/ai/jobs", headers=b, json={**body, "text": "试图覆盖"})
        assert conflict.status_code == 409
        assert c.get(f"/api/ai/jobs/{job_id}", headers=a).json() == original
        devices = c.get("/api/admin/overview").json()["devices"]
        device_id = next(row["id"] for row in devices if row["name"] == "A")
        assert c.delete(f"/api/admin/devices/{device_id}", headers=h).status_code == 200
        assert c.get(f"/api/ai/jobs/{job_id}", headers=a).status_code == 401
        assert c.post("/api/ai/jobs", headers=a, json=body).status_code == 401


@pytest.mark.parametrize("request_id", ["short", "a" * 97, "a" * 15 + ".", "a" * 15 + "\n", 1234567890123456])
def test_ai_jobs_reject_invalid_request_ids_before_creating_work(tmp_path, request_id):
    with client(tmp_path) as c:
        h = login(c)
        auth = device(c, h)
        assert c.post("/api/ai/jobs", headers=auth, json=ai_input(request_id)).status_code == 422
        with sqlite3.connect(tmp_path / "state.sqlite3") as con:
            assert con.execute("SELECT COUNT(*) FROM ai_jobs").fetchone()[0] == 0


def test_concurrent_retries_create_one_ai_job_and_one_upstream_request(tmp_path):
    release, started = threading.Event(), threading.Event()
    calls = []

    async def handler(request):
        calls.append(request)
        started.set()
        while not release.is_set():
            await asyncio.sleep(0.01)
        return ai_response()

    with client(tmp_path) as c:
        h = login(c)
        auth = device(c, h)
        configure_ai(c, h)
        c.app.state.ai_transport = httpx.MockTransport(handler)
        body = ai_input("concurrent-retry-1234567890")
        try:
            with ThreadPoolExecutor(max_workers=8) as pool:
                futures = [pool.submit(c.post, "/api/ai/jobs", headers=auth, json=body) for _ in range(8)]
                responses = [future.result(timeout=3) for future in futures]
            assert all(response.status_code == 202 for response in responses)
            assert {response.json()["job_id"] for response in responses} == {body["request_id"]}
            assert started.wait(1) and len(calls) == 1
            with sqlite3.connect(tmp_path / "state.sqlite3") as con:
                assert con.execute("SELECT COUNT(*) FROM ai_jobs").fetchone()[0] == 1
        finally:
            release.set()
        assert wait_for_job(c, auth, body["request_id"])["status"] == "completed"
        assert len(calls) == 1


def test_existing_ai_job_table_without_request_data_is_migrated(tmp_path):
    with sqlite3.connect(tmp_path / "state.sqlite3") as con:
        con.execute("CREATE TABLE ai_jobs(job_id TEXT PRIMARY KEY,device_id TEXT NOT NULL,status TEXT NOT NULL,result TEXT,error TEXT,created REAL NOT NULL,expires REAL NOT NULL)")
        con.execute("INSERT INTO ai_jobs VALUES(?,?,?,?,?,?,?)", ("legacy-request-123456", "legacy-device", "running", None, None, time.time(), time.time() + 100))
    with client(tmp_path) as c:
        h = login(c)
        auth = device(c, h)
        configure_ai(c, h)
        c.app.state.ai_transport = httpx.MockTransport(lambda _: ai_response())
        response = c.post("/api/ai/jobs", headers=auth, json=ai_input("a" * 16))
        assert response.status_code == 202
        assert wait_for_job(c, auth, response.json()["job_id"])["status"] == "completed"
    with sqlite3.connect(tmp_path / "state.sqlite3") as con:
        columns = {row[1] for row in con.execute("PRAGMA table_info(ai_jobs)")}
        assert {"request_data", "generation"} <= columns
        assert con.execute("SELECT status,error FROM ai_jobs WHERE job_id='legacy-request-123456'").fetchone() == ("failed", "任务恢复失败，可在本机重试")
        generations = [row[0] for row in con.execute("SELECT generation FROM ai_jobs")]
        assert all(generations) and len(set(generations)) == len(generations)


def test_legacy_ai_parse_keeps_its_timeout_while_job_slots_are_busy(tmp_path):
    release, three_started = threading.Event(), threading.Event()
    calls = 0

    async def handler(request):
        nonlocal calls
        calls += 1
        if calls == 3:
            three_started.set()
        while not release.is_set():
            await asyncio.sleep(0.01)
        return ai_response()

    with client(tmp_path) as c:
        h = login(c)
        auth = device(c, h)
        configure_ai(c, h)
        c.app.state.ai_transport = httpx.MockTransport(handler)
        try:
            for _ in range(3):
                assert c.post("/api/ai/jobs", headers=auth, json=ai_input()).status_code == 202
            assert three_started.wait(1)
            before = time.monotonic()
            response = c.post("/api/ai/parse", headers=auth, json=ai_input(timeout_seconds=1))
            elapsed = time.monotonic() - before
            assert response.status_code == 504 and "超时" in response.json()["detail"]
            assert elapsed < 2.5
            assert calls == 3  # Legacy parsing shares the same three upstream slots.
        finally:
            release.set()
