"""Execute actual admin.js form handlers with an isolated DOM/fetch boundary."""
import json
from html.parser import HTMLParser
from pathlib import Path
import shutil
import subprocess

import pytest

from server.tests.test_api import client


class Elements(HTMLParser):
    def __init__(self):
        super().__init__()
        self.by_id = {}

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if "id" in attrs:
            self.by_id[attrs["id"]] = {"tag": tag, **attrs}


def test_admin_prompt_edit_reset_save_and_test_interactions(tmp_path):
    node = shutil.which("node")
    if not node:
        pytest.skip("Node.js is required to execute admin.js form interactions")
    assert node is not None
    with client(tmp_path) as c:
        html = c.get("/admin")
        script = c.get("/admin.js")
        assert html.status_code == script.status_code == 200
        elements = Elements()
        elements.feed(html.text)
        assert elements.by_id["system-prompt"]["tag"] == "textarea"
        assert elements.by_id["system-prompt"]["maxlength"] == "12000"
        assert elements.by_id["reset-prompt"]["type"] == "button"
        assert elements.by_id["timeout"]["value"] == "60"
        completed = subprocess.run(
            [node, str(Path(__file__).with_name("admin_interactions.cjs"))],
            input=json.dumps({"elements": elements.by_id, "script": script.text}),
            capture_output=True, text=True, timeout=10,
        )
        assert completed.returncode == 0, completed.stdout + completed.stderr
        assert "prompt interactions passed" in completed.stdout
