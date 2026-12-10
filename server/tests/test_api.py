import json
from pathlib import Path

import httpx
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
