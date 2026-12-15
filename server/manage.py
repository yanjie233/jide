"""Local administration: private config initialization and SQLite online backup."""
from __future__ import annotations

import argparse
import getpass
import json
import os
from pathlib import Path
import secrets
import sqlite3

from server.app import hash_password


def create_private_file(path: Path) -> int:
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    return os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)


def init_config(config: Path, password_file: Path | None) -> None:
    if password_file:
        password = password_file.read_text().removesuffix("\n").removesuffix("\r")
    else:
        password = getpass.getpass("Admin password (at least 12 characters): ")
        if password != getpass.getpass("Repeat password: "):
            raise ValueError("Passwords do not match")
    if len(password) < 12:
        raise ValueError("Admin password must contain at least 12 characters")
    data = {"admin_password_hash": hash_password(password),
            "session_secret": secrets.token_urlsafe(48)}
    with os.fdopen(create_private_file(config), "w") as stream:
        json.dump(data, stream, indent=2)
        stream.write("\n")
    print("Private config created; password was not printed.")


def backup_database(source: Path, target: Path) -> None:
    source = source.resolve(strict=True)
    with sqlite3.connect(source.as_uri() + "?mode=ro", uri=True, timeout=30) as origin:
        os.close(create_private_file(target))
        try:
            with sqlite3.connect(target) as destination:
                origin.backup(destination, pages=256, sleep=0.05)
                if destination.execute("PRAGMA integrity_check").fetchone() != ("ok",):
                    raise ValueError("Backup integrity check failed")
        except BaseException:
            target.unlink(missing_ok=True)
            raise
    print("SQLite online backup complete; integrity_check=ok.")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    init = commands.add_parser("init", help="Create a private admin config; never overwrite")
    init.add_argument("--config", type=Path, required=True)
    init.add_argument("--password-file", type=Path, help="Read password from a private file, not argv")
    backup = commands.add_parser("backup", help="Copy a live SQLite database through its backup API")
    backup.add_argument("--db", type=Path, required=True)
    backup.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    try:
        if args.command == "init":
            init_config(args.config, args.password_file)
        else:
            backup_database(args.db, args.out)
    except (OSError, ValueError, sqlite3.Error) as error:
        parser.exit(1, f"Error: {error}\n")


if __name__ == "__main__":
    main()
