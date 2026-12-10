#!/usr/bin/env python3
"""Run on the target as root after copying files into /opt/jide-cloud."""
import os
from pathlib import Path
import shutil
import subprocess


def run(*args):
    subprocess.run(args, check=True)


if subprocess.run(["id", "jide-cloud"], capture_output=True).returncode:
    run("useradd", "--system", "--home", "/var/lib/jide-cloud", "--shell", "/usr/sbin/nologin", "jide-cloud")
for path in ["/etc/jide-cloud", "/var/lib/jide-cloud"]:
    Path(path).mkdir(parents=True, exist_ok=True)
run("chown", "-R", "jide-cloud:jide-cloud", "/var/lib/jide-cloud")
run("chown", "root:jide-cloud", "/etc/jide-cloud", "/etc/jide-cloud/secrets.json")
os.chmod("/etc/jide-cloud", 0o750)
os.chmod("/etc/jide-cloud/secrets.json", 0o640)
shutil.copyfile("/opt/jide-cloud/server/deploy/jide-cloud.service", "/etc/systemd/system/jide-cloud.service")
shutil.copyfile("/opt/jide-cloud/server/deploy/nginx.conf", "/etc/nginx/sites-available/jide-cloud")
enabled = Path("/etc/nginx/sites-enabled/jide-cloud")
if not enabled.exists():
    enabled.symlink_to("/etc/nginx/sites-available/jide-cloud")
run("nginx", "-t")
run("systemctl", "daemon-reload")
run("systemctl", "enable", "jide-cloud")
run("systemctl", "restart", "jide-cloud")
run("systemctl", "reload", "nginx")
print("jide-cloud installed; verify /api/health over TLS before delivery")
