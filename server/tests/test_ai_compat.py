"""Isolated gateway regressions; no production service or upstream is contacted."""
import json
import sqlite3

import httpx
import pytest

from server.tests.test_api import ai_input, ai_response, ai_task, client, configure_ai, device, login, wait_for_job


def test_admin_prompt_defaults_migrate_edit_and_reach_upstream(tmp_path):
    with client(tmp_path) as c:
        headers = login(c)
        auth = device(c, headers)
        configure_ai(c, headers, timeout_seconds=20)
        # Simulate the exact stored configuration before prompt support.
        with sqlite3.connect(tmp_path / "state.sqlite3") as con:
            row = json.loads(con.execute("SELECT value FROM config WHERE key='ai'").fetchone()[0])
            row.pop("system_prompt", None)
            con.execute("UPDATE config SET value=? WHERE key='ai'", (json.dumps(row),))
        saved = c.get("/api/admin/ai").json()
        assert saved["system_prompt"] == saved["default_system_prompt"]
        assert "任务解析" in saved["system_prompt"]
        assert saved["timeout_seconds"] == 20  # Explicit old values must survive.
        assert "api_key" not in saved and saved["has_key"] is True

        prompt = "优先提取要完成的动作，保留地点和补充说明。"
        response = c.put("/api/admin/ai", headers=headers, json={**row, "api_key": "", "system_prompt": prompt})
        assert response.status_code == 200, response.text
        loaded = c.get("/api/admin/ai").json()
        assert loaded["system_prompt"] == prompt
        assert loaded["has_key"] is True
        seen = []

        def handler(request):
            body = json.loads(request.content)
            seen.append(body)
            assert request.headers["Authorization"] == "Bearer provider-secret"
            system = body["messages"][0]
            assert system["role"] == "system" and prompt in system["content"]
            for field in ("title", "priority", "due", "anchor", "note", "repeat", "JSON", "时区"):
                assert field in system["content"]  # Contract is always appended.
            return ai_response()

        c.app.state.ai_transport = httpx.MockTransport(handler)
        assert c.post("/api/ai/parse", headers=auth, json=ai_input()).status_code == 200
        assert len(seen) == 1
    with client(tmp_path) as c:
        login(c)
        assert c.get("/api/admin/ai").json()["system_prompt"] == prompt


def test_blank_prompt_restores_default_and_length_is_validated(tmp_path):
    with client(tmp_path) as c:
        headers = login(c)
        default = c.get("/api/admin/ai").json()["default_system_prompt"]
        for blank in ("", " \n\t\u3000"):
            response = c.put("/api/admin/ai", headers=headers, json={"system_prompt": blank})
            assert response.status_code == 200, response.text
            assert c.get("/api/admin/ai").json()["system_prompt"] == default
        response = c.put("/api/admin/ai", headers=headers, json={"system_prompt": "长" * 12001})
        assert response.status_code == 422
        assert c.get("/api/admin/ai").json()["system_prompt"] == default


@pytest.mark.parametrize(("due", "canonical"), [
    ("2026-12-11T15:30+08:00", "2026-12-11T15:30:00+08:00"),
    ("2026-12-11T07:30Z", "2026-12-11T07:30:00+00:00"),
    ("2026-12-11T07:30:12.123456-03:30", "2026-12-11T07:30:12.123456-03:30"),
])
def test_ai_dates_are_emitted_with_seconds_and_timezone_without_losing_fields(tmp_path, due, canonical):
    with client(tmp_path) as c:
        headers = login(c)
        auth = device(c, headers)
        configure_ai(c, headers)
        task = {**ai_task(), "due": due, "note": "带原始数量：2盒；不要丢失", "anchor": "南门"}
        c.app.state.ai_transport = httpx.MockTransport(lambda _: ai_response(task))
        response = c.post("/api/ai/parse", headers=auth, json=ai_input())
        assert response.status_code == 200, response.text
        assert response.json() == {**task, "due": canonical}


@pytest.mark.parametrize("due", [
    "2026-02-30T15:30+08:00", "2026-12-11T15:30", "2026-12-11",
    "2026-12-11T15:30:00+08:60", "2026-12-11T15:30:00+24:00",
    "2026-12-11T15:30:00.1234567+08:00", "2026-12-11T15:30:00+08:00:30",
])
def test_ai_dates_reject_invalid_or_lossy_timezone_values(tmp_path, due):
    with client(tmp_path) as c:
        headers = login(c)
        auth = device(c, headers)
        configure_ai(c, headers)
        c.app.state.ai_transport = httpx.MockTransport(lambda _: ai_response({**ai_task(), "due": due}))
        response = c.post("/api/ai/parse", headers=auth, json=ai_input())
        assert response.status_code == 502


@pytest.mark.parametrize("wrapper", ["json-fence", "inline-fence", "text-array", "fenced-text-array"])
def test_ai_accepts_complete_json_fences_and_text_content_arrays(tmp_path, wrapper):
    with client(tmp_path) as c:
        headers = login(c)
        auth = device(c, headers)
        configure_ai(c, headers)
        serialized = json.dumps(ai_task(), ensure_ascii=False)
        if wrapper == "json-fence":
            content = " \r\n```JSON\r\n" + serialized + "\r\n```\r\n "
        elif wrapper == "inline-fence":
            content = "```json " + serialized + " ```"
        elif wrapper == "text-array":
            content = [{"type": "text", "text": serialized[:30]}, {"type": "text", "text": serialized[30:]}]
        else:
            content = [{"type": "text", "text": "```json\n" + serialized}, {"type": "text", "text": "\n```"}]
        c.app.state.ai_transport = httpx.MockTransport(lambda _: httpx.Response(200, json={"choices": [{"message": {"content": content}}]}))
        response = c.post("/api/ai/parse", headers=auth, json=ai_input())
        assert response.status_code == 200, response.text
        assert response.json() == ai_task()


@pytest.mark.parametrize("content", [
    [{"type": "text", "text": json.dumps(ai_task())}, {"type": "image_url", "image_url": {"url": "https://example.com/private.png"}}],
    [{"type": "text", "text": json.dumps(ai_task())}, {"type": "text", "text": None}],
    [json.dumps(ai_task())], [],
    "```json\n" + json.dumps(ai_task()) + "\nmissing-closing-fence",
    "```json\n" + json.dumps(ai_task()) + "\n```\n额外解释",
    json.dumps(ai_task())[:-1] + ', "title": "duplicate field"}',
])
def test_ai_rejects_content_that_would_need_silent_discard(tmp_path, content):
    with client(tmp_path) as c:
        headers = login(c)
        auth = device(c, headers)
        configure_ai(c, headers)
        c.app.state.ai_transport = httpx.MockTransport(lambda _: httpx.Response(200, json={"choices": [{"message": {"content": content}}]}))
        response = c.post("/api/ai/parse", headers=auth, json=ai_input())
        assert response.status_code == 502, response.text


@pytest.mark.parametrize(("failure", "status", "diagnostic"), [
    ("http", 502, "HTTP 401"),
    ("network", 502, "连接失败"),
    ("read-error", 502, "连接中断"),
    ("timeout", 504, "超时"),
    ("outer-json", 502, "响应不是 JSON"),
    ("envelope", 502, "choices[0].message"),
    ("content-json", 502, "任务 JSON"),
    ("task-fields", 502, "priority"),
    ("oversize", 502, "256000"),
    ("truncated", 502, "截断"),
    ("refusal", 502, "拒绝"),
])
def test_ai_errors_are_distinct_short_redacted_and_never_retried(tmp_path, failure, status, diagnostic):
    calls = []

    def handler(request):
        calls.append(request)
        if failure == "http":
            return httpx.Response(401, json={"error": {"code": "invalid_api_key", "message": "Bearer provider-secret: rejected private user text"}})
        if failure == "network":
            raise httpx.ConnectError("provider-secret private user text", request=request)
        if failure == "read-error":
            raise httpx.ReadError("provider-secret private user text", request=request)
        if failure == "timeout":
            raise httpx.ReadTimeout("provider-secret private user text", request=request)
        if failure == "outer-json":
            return httpx.Response(200, text="not json provider-secret private user text")
        if failure == "envelope":
            return httpx.Response(200, json={"choices": []})
        if failure == "oversize":
            return httpx.Response(200, content=b"x" * 256001)
        if failure == "content-json":
            content = '{"title": "provider-secret private user text"'
        else:
            content = json.dumps({**ai_task(), "priority": "provider-secret private user text"}) if failure == "task-fields" else json.dumps(ai_task())
        choice = {"message": {"content": content}, "finish_reason": "length" if failure == "truncated" else "stop"}
        if failure == "refusal":
            choice["message"]["refusal"] = "provider-secret private user text"
        return httpx.Response(200, json={"choices": [choice]})

    with client(tmp_path) as c:
        headers = login(c)
        auth = device(c, headers)
        configure_ai(c, headers)
        c.app.state.ai_transport = httpx.MockTransport(handler)
        response = c.post("/api/ai/parse", headers=auth, json=ai_input())
        assert response.status_code == status, response.text
        detail = response.json()["detail"]
        assert diagnostic in detail
        if failure == "http":
            assert "invalid_api_key" in detail
        assert len(detail) <= 240
        assert "provider-secret" not in detail and "private user text" not in detail
        assert len(calls) == 1
        body = ai_input("diagnostic-failure-1234567890")
        response = c.post("/api/ai/jobs", headers=auth, json=body)
        assert response.status_code == 202
        result = wait_for_job(c, auth, response.json()["job_id"])
        assert result["status"] == "failed" and diagnostic in result["error"]
        assert len(result["error"]) <= 240
        assert "provider-secret" not in json.dumps(result) and "private user text" not in json.dumps(result)
        assert c.post("/api/ai/jobs", headers=auth, json=body).json()["status"] == "failed"
        assert len(calls) == 2  # One explicit sync request and one job; no retries.


def test_new_ai_settings_and_jobs_default_to_60_seconds(tmp_path):
    from server.app import AIInput

    assert AIInput.model_validate({"text": "慢模型", "now": "2026-12-10T20:00:00+08:00"}).timeout_seconds == 60
    with client(tmp_path) as c:
        headers = login(c)
        auth = device(c, headers)
        assert c.get("/api/admin/ai").json()["timeout_seconds"] == 60
        assert c.put("/api/admin/ai", headers=headers, json={"enabled": True, "base_url": "https://provider.example/v1", "model": "slow-model"}).status_code == 200
        seen_timeouts = []

        def handler(request):
            seen_timeouts.append(request.extensions["timeout"])
            return ai_response()

        c.app.state.ai_transport = httpx.MockTransport(handler)
        response = c.post("/api/ai/jobs", headers=auth, json={"text": "慢模型", "now": "2026-12-10T20:00:00+08:00"})
        assert response.status_code == 202
        assert wait_for_job(c, auth, response.json()["job_id"])["status"] == "completed"
        assert seen_timeouts == [{"connect": 60, "read": 60, "write": 60, "pool": 60}]


@pytest.mark.parametrize("timeout", [20, 95])
def test_admin_ai_test_uses_the_saved_timeout(tmp_path, timeout):
    with client(tmp_path) as c:
        headers = login(c)
        configure_ai(c, headers, timeout_seconds=timeout)
        seen = []

        def handler(request):
            seen.append(request.extensions["timeout"])
            return ai_response()

        c.app.state.ai_transport = httpx.MockTransport(handler)
        response = c.post("/api/admin/ai/test", headers=headers, json={})
        assert response.status_code == 200, response.text
        assert seen == [{"connect": timeout, "read": timeout, "write": timeout, "pool": timeout}]
        assert c.get("/api/admin/ai").json()["timeout_seconds"] == timeout


@pytest.mark.parametrize("nullable_fields", [("anchor",), ("note",), ("repeat",), ("anchor", "note", "repeat")])
def test_ai_nullable_optional_fields_get_defaults_without_losing_task_data(tmp_path, nullable_fields):
    # The first case reproduces the synthetic GLM response captured by the parent.
    task = {"title": "买早餐", "priority": 3, "due": "2026-12-13T03:41:38+00:00", "anchor": "早餐店", "note": "一小时后提醒", "repeat": "不重复"}
    content = {**task, **dict.fromkeys(nullable_fields)}
    defaults = {"anchor": "", "note": "", "repeat": "不重复"}
    expected = {**task, **{field: defaults[field] for field in nullable_fields}}
    with client(tmp_path) as c:
        headers = login(c)
        auth = device(c, headers)
        configure_ai(c, headers)
        c.app.state.ai_transport = httpx.MockTransport(lambda _: ai_response(content))
        response = c.post("/api/ai/parse", headers=auth, json=ai_input())
        assert response.status_code == 200, response.text
        assert response.json() == expected
        response = c.post("/api/ai/jobs", headers=auth, json=ai_input())
        assert response.status_code == 202
        result = wait_for_job(c, auth, response.json()["job_id"])
        assert result["status"] == "completed" and result["result"] == expected


@pytest.mark.parametrize(("field", "value"), [("title", None), ("priority", None), ("anchor", 42), ("note", []), ("repeat", "每年")])
def test_ai_optional_null_compatibility_keeps_other_field_validation_strict(tmp_path, field, value):
    with client(tmp_path) as c:
        headers = login(c)
        auth = device(c, headers)
        configure_ai(c, headers)
        c.app.state.ai_transport = httpx.MockTransport(lambda _: ai_response({**ai_task(), field: value}))
        response = c.post("/api/ai/parse", headers=auth, json=ai_input())
        assert response.status_code == 502, response.text


@pytest.mark.parametrize("tool_result", [
    {"finish_reason": "tool_calls"},
    {"message": {"tool_calls": [{"type": "function", "function": {"name": "private-tool"}}]}},
    {"message": {"function_call": {"name": "private-tool"}}},
])
def test_ai_does_not_silently_ignore_tool_calls_alongside_task_text(tmp_path, tool_result):
    with client(tmp_path) as c:
        headers = login(c)
        auth = device(c, headers)
        configure_ai(c, headers)
        choice = {"finish_reason": "stop", **tool_result}
        choice["message"] = {"content": json.dumps(ai_task()), **tool_result.get("message", {})}
        c.app.state.ai_transport = httpx.MockTransport(lambda _: httpx.Response(200, json={"choices": [choice]}))
        response = c.post("/api/ai/parse", headers=auth, json=ai_input())
        assert response.status_code == 502, response.text
        assert "工具调用" in response.json()["detail"]
        assert "private-tool" not in response.text


@pytest.mark.parametrize("raw", [b'{"error":' + b'[' * 1200 + b'0' + b']' * 1200 + b'}', b'{"error":{"code":' + b'9' * 5000 + b'}}'])
def test_ai_http_error_body_cannot_mask_the_http_status(tmp_path, raw):
    with client(tmp_path) as c:
        headers = login(c)
        auth = device(c, headers)
        configure_ai(c, headers)
        c.app.state.ai_transport = httpx.MockTransport(lambda _: httpx.Response(429, content=raw))
        response = c.post("/api/ai/parse", headers=auth, json=ai_input())
        assert response.status_code == 502
        assert "HTTP 429" in response.json()["detail"]


def test_ai_invalid_task_json_large_number_is_a_short_structure_error(tmp_path):
    with client(tmp_path) as c:
        headers = login(c)
        auth = device(c, headers)
        configure_ai(c, headers)
        content = '{"title":"买奶","priority":' + '9' * 5000 + ',"due":null}'
        c.app.state.ai_transport = httpx.MockTransport(lambda _: httpx.Response(200, json={"choices": [{"message": {"content": content}}]}))
        response = c.post("/api/ai/parse", headers=auth, json=ai_input())
        assert response.status_code == 502
        assert "任务 JSON" in response.json()["detail"]
        assert len(response.json()["detail"]) <= 240
