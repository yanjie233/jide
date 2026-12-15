import json
import os
from pathlib import Path
import sqlite3
import subprocess
import sys

from server.app import verify_password

ROOT = Path(__file__).resolve().parents[2]


def cli(*args):
    return subprocess.run([sys.executable, "-m", "server.manage", *map(str, args)],
                          cwd=ROOT, capture_output=True, text=True)


def test_init_config_is_private_valid_and_does_not_echo_or_overwrite(tmp_path):
    password = tmp_path / "password.txt"
    password.write_text("synthetic-only-password-for-tests")
    config = tmp_path / "secrets.json"
    result = cli("init", "--config", config, "--password-file", password)
    assert result.returncode == 0, result.stderr
    data = json.loads(config.read_text())
    assert verify_password(password.read_text(), data["admin_password_hash"])
    assert os.stat(config).st_mode & 0o777 == 0o600
    assert password.read_text() not in result.stdout + result.stderr
    before = config.read_bytes()
    assert cli("init", "--config", config, "--password-file", password).returncode != 0
    assert config.read_bytes() == before


def test_backup_captures_committed_wal_data_and_refuses_overwrite(tmp_path):
    source, target = tmp_path / "state.sqlite3", tmp_path / "backup.sqlite3"
    with sqlite3.connect(source) as con:
        con.execute("PRAGMA journal_mode=WAL")
        con.execute("CREATE TABLE tasks(id TEXT)")
        con.execute("INSERT INTO tasks VALUES('synthetic')")
        con.commit()
        result = cli("backup", "--db", source, "--out", target)
        assert result.returncode == 0, result.stderr
        assert sqlite3.connect(target).execute("SELECT id FROM tasks").fetchone() == ("synthetic",)
        assert os.stat(target).st_mode & 0o777 == 0o600
        assert cli("backup", "--db", source, "--out", target).returncode != 0
    assert cli("backup", "--db", tmp_path / "absent.db", "--out", tmp_path / "bad.db").returncode != 0
    assert not (tmp_path / "bad.db").exists()
