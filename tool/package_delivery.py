"""Build complete, versioned source archives from Git's tracked working tree.

Run after staging new files. No network calls or production data are required.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import stat
import subprocess
import zipfile

ROOT = Path(__file__).resolve().parents[1]
BLOCKED_PARTS = {
    '.git', '.dart_tool', '.gradle', '.kotlin', '.venv', 'venv', '__pycache__',
    '.pytest_cache', '.cxx', 'ephemeral', 'Pods', '.symlinks', 'xcuserdata',
    'build', 'node_modules',
}
BLOCKED_NAMES = {
    'local.properties', 'key.properties', 'secrets.json',
    'Generated.xcconfig', 'flutter_export_environment.sh',
    'GeneratedPluginRegistrant.java', '.DS_Store',
}
BLOCKED_SUFFIXES = {
    '.p12', '.p8', '.mobileprovision', '.jks', '.keystore', '.key', '.pem',
    '.sqlite', '.sqlite3', '.db', '.apk', '.aab', '.ipa', '.zip', '.pyc',
}
REQUIRED = {
    'README.md', 'AI_HANDOFF.md', 'AGENTS.md', 'pubspec.yaml', 'pubspec.lock',
    'lib/main.dart', 'server/app.py', 'server/requirements.txt',
    'server/tests/test_api.py', 'assets/branding/jide-mark.png',
    'packages/jide_island/lib/jide_island.dart',
    'packages/jide_island/android/src/main/kotlin/top/yanjie233/jide/island/RootIslandEntry.kt',
    'android/gradlew', 'android/gradle/wrapper/gradle-wrapper.jar',
    'ios/Runner/Info.plist', 'web/index.html', '.github/workflows/build.yml',
    'docs/ARCHITECTURE.md', 'docs/DEVELOPMENT.md', 'test/island_test.dart',
}


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def tracked_files() -> list[Path]:
    names = subprocess.run(
        ['git', 'ls-files', '-z'], cwd=ROOT, capture_output=True, check=True,
    ).stdout.decode('utf-8').split('\0')
    paths = []
    for name in sorted(set(filter(None, names))):
        relative = PurePosixPath(name)
        if relative.is_absolute() or '..' in relative.parts:
            raise ValueError(f'Invalid tracked path: {name}')
        path = ROOT / name
        if not path.is_file() or path.is_symlink():
            raise ValueError(f'Missing, non-regular or symlink source file: {name}')
        if BLOCKED_PARTS.intersection(relative.parts):
            raise ValueError(f'Generated/runtime directory tracked: {name}')
        if (path.name in BLOCKED_NAMES or path.name == '.env'
                or path.name.startswith('.env.')
                or path.suffix.lower() in BLOCKED_SUFFIXES
                or any(marker in path.name for marker in ('.db-', '.sqlite-', '.sqlite3-'))):
            raise ValueError(f'Private, runtime or archive file tracked: {name}')
        paths.append(path)
    missing = REQUIRED - {p.relative_to(ROOT).as_posix() for p in paths}
    if missing:
        raise ValueError('Incomplete source index: ' + ', '.join(sorted(missing)))
    return paths


def zip_entry(name: str, data: bytes, executable: bool = False) -> zipfile.ZipInfo:
    entry = zipfile.ZipInfo(name, date_time=(2026, 1, 1, 0, 0, 0))
    entry.create_system = 3
    entry.compress_type = zipfile.ZIP_DEFLATED
    entry.external_attr = (stat.S_IFREG | (0o755 if executable else 0o644)) << 16
    return entry


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--web', action='store_true', help='Also archive an existing build/web')
    parser.add_argument('--out', type=Path, default=ROOT / 'artifacts')
    args = parser.parse_args()
    match = re.search(r'^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+(\d+)\s*$',
                      (ROOT / 'pubspec.yaml').read_text(), re.MULTILINE)
    if not match:
        raise ValueError('pubspec.yaml must define a numeric version name+code')
    version, code = match.groups()
    paths = tracked_files()
    args.out.mkdir(parents=True, exist_ok=True)
    package = args.out / f'jide-source-{version}.zip'
    manifest = {
        'version': version + '+' + code,
        'selection': 'git ls-files; working tree bytes, including staged new files',
        'files': [],
    }
    with zipfile.ZipFile(package, 'w') as archive:
        for path in paths:
            name = path.relative_to(ROOT).as_posix()
            data = path.read_bytes()
            archive.writestr(zip_entry('jide/' + name, data, bool(path.stat().st_mode & 0o111)), data)
            manifest['files'].append({'path': name, 'bytes': len(data), 'sha256': sha256(data)})
        encoded = (json.dumps(manifest, ensure_ascii=False, indent=2) + '\n').encode()
        archive.writestr(zip_entry('jide/SOURCE_MANIFEST.json', encoded), encoded)
    with zipfile.ZipFile(package) as archive:
        if archive.testzip() is not None:
            raise ValueError('Source ZIP failed integrity verification')
        for record in manifest['files']:
            data = archive.read('jide/' + record['path'])
            if len(data) != record['bytes'] or sha256(data) != record['sha256']:
                raise ValueError('Archive bytes differ: ' + record['path'])
    manifest_path = args.out / f'jide-source-{version}.manifest.json'
    manifest_path.write_bytes(encoded)
    outputs = [package, manifest_path]
    if args.web:
        web = ROOT / 'build/web'
        if not (web / 'index.html').is_file():
            raise ValueError('Build Web release before using --web')
        web_package = args.out / f'jide-web-{version}.zip'
        with zipfile.ZipFile(web_package, 'w') as archive:
            for path in sorted(web.rglob('*')):
                if path.is_symlink():
                    raise ValueError('Symlink in Web output')
                if path.is_file():
                    data = path.read_bytes()
                    archive.writestr(zip_entry(path.relative_to(web).as_posix(), data), data)
        with zipfile.ZipFile(web_package) as archive:
            if archive.testzip() is not None:
                raise ValueError('Web ZIP failed integrity verification')
        outputs.append(web_package)
    checksum_path = args.out / f'jide-source-{version}.SHA256SUMS.txt'
    checksum_path.write_text(''.join(f'{sha256(p.read_bytes())}  {p.name}\n' for p in outputs))
    for path in outputs + [checksum_path]:
        print(json.dumps({'file': str(path), 'bytes': path.stat().st_size,
                          'sha256': sha256(path.read_bytes())}, ensure_ascii=False))
    print(json.dumps({'source_files_verified': len(paths), 'zip_integrity': 'passed'}))


if __name__ == '__main__':
    main()
