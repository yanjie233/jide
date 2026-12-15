import hashlib
import importlib.util
import json
from pathlib import Path
import shutil
import subprocess
import sys
import zipfile

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("package_delivery", ROOT / "tool/package_delivery.py")
assert spec is not None and spec.loader is not None
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


def init_repo(path: Path) -> None:
    subprocess.run(["git", "init", "-q", str(path)], check=True)
    subprocess.run(["git", "-C", str(path), "config", "user.name", "Test"], check=True)
    subprocess.run(["git", "-C", str(path), "config", "user.email", "test@example.invalid"], check=True)
    (path / "tracked.txt").write_text("committed bytes\n")
    subprocess.run(["git", "-C", str(path), "add", "tracked.txt"], check=True)
    subprocess.run(["git", "-C", str(path), "commit", "-qm", "initial"], check=True)


def test_source_only_preflight_builds_and_verifies_both_source_archives(tmp_path):
    work = tmp_path / "clean-worktree"
    subprocess.run(["git", "worktree", "add", "--detach", str(work), "HEAD"],
                   cwd=ROOT, check=True, capture_output=True, text=True)
    try:
        result = subprocess.run([sys.executable, str(work / "tool/package_delivery.py"), "--out", str(tmp_path)],
                                cwd=work, capture_output=True, text=True)
    finally:
        subprocess.run(["git", "worktree", "remove", "--force", str(work)],
                       cwd=ROOT, check=True, capture_output=True, text=True)
    assert result.returncode == 0, result.stderr
    expected = {"jide-source-0.2.9-beta.1.zip", "jide-server-0.2.9-beta.1.zip",
                "jide-source-0.2.9-beta.1.manifest.json", "jide-server-0.2.9-beta.1.manifest.json",
                "SHA256SUMS.txt", "release-manifest.json", "SERVER_DEPLOYMENT.md"}
    assert {path.name for path in tmp_path.iterdir()} == expected
    preflight = json.loads((tmp_path / "release-manifest.json").read_text())
    assert "not included" in preflight["stage"]
    assert not module.RELEASE_NAMES.issubset({path.name for path in tmp_path.iterdir()})
    checked = subprocess.run(["sha256sum", "-c", "SHA256SUMS.txt"], cwd=tmp_path,
                             capture_output=True, text=True)
    assert checked.returncode == 0, checked.stdout + checked.stderr


def test_source_and_server_manifests_cover_each_archive(tmp_path):
    work = tmp_path / "clean-worktree"
    subprocess.run(["git", "worktree", "add", "--detach", str(work), "HEAD"],
                   cwd=ROOT, check=True, capture_output=True, text=True)
    try:
        result = subprocess.run([sys.executable, str(work / "tool/package_delivery.py"), "--out", str(tmp_path)],
                                cwd=work, capture_output=True, text=True)
    finally:
        subprocess.run(["git", "worktree", "remove", "--force", str(work)],
                       cwd=ROOT, check=True, capture_output=True, text=True)
    assert result.returncode == 0, result.stderr
    for name in ["jide-source-0.2.9-beta.1.zip", "jide-server-0.2.9-beta.1.zip"]:
        path = tmp_path / name
        assert path.exists()
        prefix = "jide-server/" if name.startswith("jide-server-") else "jide/"
        with zipfile.ZipFile(path) as archive:
            assert archive.testzip() is None
            manifest = json.loads(archive.read(prefix + "SOURCE_MANIFEST.json"))
            names = {prefix + entry["path"] for entry in manifest["files"]}
            assert names | {prefix + "SOURCE_MANIFEST.json"} == set(archive.namelist())
            for entry in manifest["files"]:
                data = archive.read(prefix + entry["path"])
                assert len(data) == entry["bytes"]
                assert hashlib.sha256(data).hexdigest() == entry["sha256"]
            assert prefix + "LICENSE" in names
            assert prefix + "docs/SERVER_DEPLOYMENT.md" in names
            assert prefix + "server/manage.py" in names
            if prefix == "jide/":
                assert archive.getinfo(prefix + "android/gradlew").external_attr >> 16 & 0o111
                assert "jide/artifacts/jide-ios-glass-0.2.8.jpg" not in names
                assert "jide/docs/evidence/release-0.2.6/keyboard-visible.png" not in names
            else:
                assert not any("AGENTS.md" in item or "AI_HANDOFF.md" in item for item in names)
                assert all(item.startswith(("jide-server/server/", "jide-server/docs/",
                                           "jide-server/assets/licenses/")) or
                           item.rsplit("/", 1)[-1] in {
                               "LICENSE", "NOTICE", "SECURITY.md", "CONTRIBUTING.md",
                               "CHANGELOG.md", "THIRD_PARTY_NOTICES.md"}
                           for item in names)


def test_packager_rejects_staged_and_unstaged_changes(tmp_path):
    repo = tmp_path / "repo"
    init_repo(repo)
    module.ensure_clean_checkout(repo)

    assert module.ensure_clean_checkout(repo)

    (repo / "tracked.txt").write_text("unstaged bytes\n")
    try:
        module.ensure_clean_checkout(repo)
    except ValueError as exc:
        assert "working tree is not clean" in str(exc)
    else:
        raise AssertionError("unstaged source changes must not be packaged under the old commit")

    (repo / "tracked.txt").write_text("staged bytes\n")
    subprocess.run(["git", "-C", str(repo), "add", "tracked.txt"], check=True)
    try:
        module.ensure_clean_checkout(repo)
    except ValueError as exc:
        assert "working tree is not clean" in str(exc)
    else:
        raise AssertionError("staged source changes must not be packaged under the old commit")

    subprocess.run(["git", "-C", str(repo), "reset", "--hard", "HEAD"], check=True,
                   capture_output=True, text=True)
    (repo / "untracked.txt").write_text("untracked source\n")
    try:
        module.ensure_clean_checkout(repo)
    except ValueError as exc:
        assert "working tree is not clean" in str(exc)
    else:
        raise AssertionError("untracked source must not be silently omitted from the manifest")


def test_full_release_bundle_requires_both_verified_binaries_and_checksums(tmp_path):
    apk = tmp_path / "android.apk"
    ipa = tmp_path / "ios.ipa"
    apk.write_bytes(b"synthetic verified apk")
    ipa.write_bytes(b"synthetic unsigned ipa")
    work = tmp_path / "clean-worktree"
    subprocess.run(["git", "worktree", "add", "--detach", str(work), "HEAD"],
                   cwd=ROOT, check=True, capture_output=True, text=True)
    try:
        result = subprocess.run([sys.executable, str(work / "tool/package_delivery.py"),
                                 "--out", str(tmp_path), "--apk", str(apk), "--ipa", str(ipa)],
                                cwd=work, capture_output=True, text=True)
    finally:
        subprocess.run(["git", "worktree", "remove", "--force", str(work)],
                       cwd=ROOT, check=True, capture_output=True, text=True)
    assert result.returncode == 0, result.stderr
    expected = module.RELEASE_NAMES
    assert {p.name for p in tmp_path.iterdir() if p.name in expected} == expected
    manifest = json.loads((tmp_path / "release-manifest.json").read_text())
    assert manifest["version"] == "0.2.9-beta.1"
    assert manifest["client_build"] == 11
    source_commit = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    assert manifest["source_commit"] == source_commit
    assert manifest["client_build_commit"] == "bd449a1a24dda7f052f8f8c51b143743042b0002"
    for item in manifest["files"]:
        path = tmp_path / item["name"]
        assert path.stat().st_size == item["bytes"]
        assert hashlib.sha256(path.read_bytes()).hexdigest() == item["sha256"]
    checksums = subprocess.run(["sha256sum", "-c", "SHA256SUMS.txt"], cwd=tmp_path,
                               capture_output=True, text=True)
    assert checksums.returncode == 0, checksums.stdout + checksums.stderr


def test_private_files_are_rejected():
    assert ".sqlite3" in module.BLOCKED_SUFFIXES
    assert "secrets.json" in module.BLOCKED_NAMES
