"""Build complete and server-only source archives from a reviewed index."""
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
    'LICENSE', 'NOTICE', 'THIRD_PARTY_NOTICES.md', 'docs/SERVER_DEPLOYMENT.md',
    'server/manage.py', 'server/requirements.lock.txt', 'assets/licenses/Glasmio.txt',
    'lib/main.dart', 'server/app.py', 'server/requirements.txt',
    'server/tests/test_api.py', 'assets/branding/jide-mark.png',
    'packages/jide_island/lib/jide_island.dart',
    'packages/jide_island/android/src/main/kotlin/top/yanjie233/jide/island/RootIslandEntry.kt',
    'android/gradlew', 'android/gradle/wrapper/gradle-wrapper.jar',
    'ios/Runner/Info.plist', 'web/index.html', '.github/workflows/build.yml',
    'docs/ARCHITECTURE.md', 'docs/DEVELOPMENT.md', 'test/island_test.dart',
}
EXCLUDED_SOURCE_PATHS = {
    'docs/evidence/release-0.2.6/keyboard-visible.png',
    'artifacts/jide-ios-glass-0.2.8.jpg',
}
RELEASE_NAMES = {
    'jide-android-0.2.9-beta.1-arm64.apk',
    'jide-ios-0.2.9-beta.1-unsigned.ipa',
    'jide-source-0.2.9-beta.1.zip',
    'jide-server-0.2.9-beta.1.zip',
    'jide-source-0.2.9-beta.1.manifest.json',
    'jide-server-0.2.9-beta.1.manifest.json',
    'SHA256SUMS.txt', 'release-manifest.json', 'SERVER_DEPLOYMENT.md',
}


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def ensure_clean_checkout(repo: Path = ROOT) -> str:
    """Require every packaged path to match the commit recorded in the manifest."""
    status = subprocess.run(
        ['git', 'status', '--porcelain', '--untracked-files=all'],
        cwd=repo, capture_output=True, check=True, text=True,
    ).stdout
    if status.strip():
        raise ValueError('Git working tree is not clean; commit intended source and evidence before packaging')
    return subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=repo, text=True).strip()


def tracked_files(repo: Path = ROOT) -> list[Path]:
    names = subprocess.run(
        ['git', 'ls-files', '-z'], cwd=repo, capture_output=True, check=True,
    ).stdout.decode('utf-8').split('\0')
    paths = []
    for name in sorted(set(filter(None, names))):
        relative = PurePosixPath(name)
        if relative.is_absolute() or '..' in relative.parts:
            raise ValueError(f'Invalid tracked path: {name}')
        path = repo / name
        if not path.is_file() or path.is_symlink():
            raise ValueError(f'Missing, non-regular or symlink source file: {name}')
        if BLOCKED_PARTS.intersection(relative.parts):
            raise ValueError(f'Generated/runtime directory tracked: {name}')
        if (path.name in BLOCKED_NAMES or path.name == '.env'
                or path.name.startswith('.env.')
                or path.suffix.lower() in BLOCKED_SUFFIXES
                or any(marker in path.name for marker in ('.db-', '.sqlite-', '.sqlite3-'))):
            raise ValueError(f'Private, runtime or archive file tracked: {name}')
        if name not in EXCLUDED_SOURCE_PATHS:
            paths.append(path)
    missing = REQUIRED - {p.relative_to(repo).as_posix() for p in paths}
    if missing:
        raise ValueError('Incomplete source index: ' + ', '.join(sorted(missing)))
    return paths


def zip_entry(name: str, executable: bool = False) -> zipfile.ZipInfo:
    entry = zipfile.ZipInfo(name, date_time=(2026, 1, 1, 0, 0, 0))
    entry.create_system = 3
    entry.compress_type = zipfile.ZIP_DEFLATED
    entry.external_attr = (stat.S_IFREG | (0o755 if executable else 0o644)) << 16
    return entry


def record_for(path: Path, display_name: str | None = None) -> dict:
    data = path.read_bytes()
    return {'name': display_name or path.name, 'bytes': len(data), 'sha256': sha256(data)}


def verify_checksums(checksum_path: Path, directory: Path) -> None:
    entries = {}
    for line in checksum_path.read_text().splitlines():
        digest, separator, name = line.partition('  ')
        if not separator or len(digest) != 64 or not re.fullmatch(r'[0-9a-f]{64}', digest):
            raise ValueError(f'Invalid checksum line: {line}')
        if Path(name).name != name or name in entries:
            raise ValueError(f'Invalid or duplicate checksum path: {name}')
        entries[name] = digest
    for name, digest in entries.items():
        path = directory / name
        if not path.is_file() or sha256(path.read_bytes()) != digest:
            raise ValueError(f'Checksum verification failed: {name}')


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out', type=Path, default=ROOT / 'artifacts')
    parser.add_argument('--apk', type=Path, help='Verified ARM64 APK for the final release bundle')
    parser.add_argument('--ipa', type=Path, help='Verified unsigned device IPA for the final release bundle')
    args = parser.parse_args()
    match = re.search(r'^version:\s*([0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?)\+(\d+)\s*$',
                      (ROOT / 'pubspec.yaml').read_text(), re.MULTILINE)
    if not match:
        raise ValueError('pubspec.yaml must define a numeric version name+code')
    version, code = match.groups()
    if version != '0.2.9-beta.1' or code != '11':
        raise ValueError('This release bundle targets exactly 0.2.9-beta.1+11')
    paths = tracked_files()
    indexed = {p.relative_to(ROOT).as_posix(): p for p in paths}
    args.out.mkdir(parents=True, exist_ok=True)
    commit = ensure_clean_checkout()
    client_manifest = {'version': version + '+' + code, 'commit': commit,
                       'selection': 'Git indexed paths; packaged bytes are from working tree', 'files': []}
    source_package = args.out / f'jide-source-{version}.zip'
    with zipfile.ZipFile(source_package, 'w') as archive:
        for path in paths:
            name = path.relative_to(ROOT).as_posix()
            data = path.read_bytes()
            archive.writestr(zip_entry('jide/' + name, bool(path.stat().st_mode & 0o111)), data)
            client_manifest['files'].append({'path': name, 'bytes': len(data), 'sha256': sha256(data)})
        encoded = (json.dumps(client_manifest, ensure_ascii=False, indent=2) + '\n').encode()
        archive.writestr(zip_entry('jide/SOURCE_MANIFEST.json'), encoded)
    verify_archive(source_package, client_manifest, 'jide/')
    (args.out / f'jide-source-{version}.manifest.json').write_bytes(encoded)

    server_common = {
        'LICENSE', 'NOTICE', 'THIRD_PARTY_NOTICES.md', 'SECURITY.md',
        'CONTRIBUTING.md', 'CHANGELOG.md', 'docs/RELEASING.md', 'docs/USER_GUIDE.md',
        'docs/SERVER_DEPLOYMENT.md', 'docs/PRIVACY.md', 'docs/KNOWN_ISSUES.md',
        'assets/licenses/Glasmio.txt',
    }
    server_paths = [p for p in paths if p.relative_to(ROOT).as_posix().startswith('server/')
                    or p.relative_to(ROOT).as_posix() in server_common]
    server_manifest = {'version': version, 'commit': commit,
                       'selection': 'server/ plus required open-source legal and deployment documents',
                       'files': []}
    server_package = args.out / f'jide-server-{version}.zip'
    with zipfile.ZipFile(server_package, 'w') as archive:
        for path in server_paths:
            name = path.relative_to(ROOT).as_posix()
            data = path.read_bytes()
            archive.writestr(zip_entry('jide-server/' + name, bool(path.stat().st_mode & 0o111)), data)
            server_manifest['files'].append({'path': name, 'bytes': len(data), 'sha256': sha256(data)})
        server_encoded = (json.dumps(server_manifest, ensure_ascii=False, indent=2) + '\n').encode()
        archive.writestr(zip_entry('jide-server/SOURCE_MANIFEST.json'), server_encoded)
    verify_archive(server_package, server_manifest, 'jide-server/')
    (args.out / f'jide-server-{version}.manifest.json').write_bytes(server_encoded)

    if args.apk is None and args.ipa is None:
        source_only = [source_package, server_package,
                       args.out / f'jide-source-{version}.manifest.json',
                       args.out / f'jide-server-{version}.manifest.json']
        deployment = args.out / 'SERVER_DEPLOYMENT.md'
        deployment.write_bytes(indexed['docs/SERVER_DEPLOYMENT.md'].read_bytes())
        source_only.append(deployment)
        checksum_path = args.out / 'SHA256SUMS.txt'
        checksum_path.write_text(''.join(
            f'{sha256(path.read_bytes())}  {path.name}\n'
            for path in sorted(source_only, key=lambda item: item.name)))
        verify_checksums(checksum_path, args.out)
        preflight = {
            'version': version, 'client_build': int(code), 'server_version': version,
            'protocol': 1, 'source_commit': commit,
            'stage': 'source packages prepared; Android and iOS build artifacts are not included',
            'files': [record_for(path) for path in source_only],
            'checksum_file': checksum_path.name,
        }
        release_manifest_path = args.out / 'release-manifest.json'
        release_manifest_path.write_text(json.dumps(preflight, ensure_ascii=False, indent=2) + '\n')
        for path in source_only + [release_manifest_path, checksum_path]:
            print(json.dumps({'file': path.name, **record_for(path)}, ensure_ascii=False))
        print(json.dumps({'source_files_verified': len(paths), 'server_files_verified': len(server_paths),
                          'source_zip_integrity': 'passed', 'server_zip_integrity': 'passed'}, ensure_ascii=False))
        return
    if args.apk is None or args.ipa is None:
        raise ValueError('A full release bundle requires both --apk and --ipa')
    package_inputs = []
    for source, expected in [
        (args.apk, 'jide-android-' + version + '-arm64.apk'),
        (args.ipa, 'jide-ios-' + version + '-unsigned.ipa'),
    ]:
        if source.suffix not in {'.apk', '.ipa'} or not source.is_file():
            raise ValueError(f'Invalid release binary path: {source}')
        package_inputs.append((expected, source.read_bytes()))
    deliverables = [
        (f'jide-source-{version}.zip', source_package.read_bytes()),
        (f'jide-server-{version}.zip', server_package.read_bytes()),
        (f'jide-source-{version}.manifest.json', (args.out / f'jide-source-{version}.manifest.json').read_bytes()),
        (f'jide-server-{version}.manifest.json', (args.out / f'jide-server-{version}.manifest.json').read_bytes()),
        ('SERVER_DEPLOYMENT.md', indexed['docs/SERVER_DEPLOYMENT.md'].read_bytes()),
        *package_inputs,
    ]
    actual_names = {name for name, _ in deliverables}
    if actual_names != RELEASE_NAMES - {'SHA256SUMS.txt', 'release-manifest.json'}:
        raise ValueError(f'Release deliverables missing or unexpected: expected {sorted(RELEASE_NAMES - {"SHA256SUMS.txt", "release-manifest.json"})}, got {sorted(actual_names)}')
    for name, data in deliverables:
        (args.out / name).write_bytes(data)
    release_manifest = {
        'version': version, 'client_build': int(code), 'server_version': version,
        'protocol': 1,
        'source_commit': commit,
        'client_build_commit': 'bd449a1a24dda7f052f8f8c51b143743042b0002',
        'android_signing': 'local Android debug key; verify certificate before distribution',
        'ios_signing': 'unsigned; signing is required before installation',
        'files': [{'name': name, 'bytes': len(data), 'sha256': sha256(data)}
                  for name, data in deliverables],
        'checksum_file': 'SHA256SUMS.txt',
    }
    release_manifest_path = args.out / 'release-manifest.json'
    release_manifest_path.write_text(json.dumps(release_manifest, ensure_ascii=False, indent=2) + '\n')
    checksum_files = sorted([args.out / name for name in actual_names] + [release_manifest_path])
    checksum_path = args.out / 'SHA256SUMS.txt'
    checksum_path.write_text(''.join(
        f'{sha256(path.read_bytes())}  {path.name}\n' for path in checksum_files))
    verify_checksums(checksum_path, args.out)
    for path in checksum_files + [checksum_path]:
        print(json.dumps({'file': path.name, **record_for(path)}, ensure_ascii=False))
    print(json.dumps({'source_files_verified': len(paths), 'server_files_verified': len(server_paths),
                      'source_zip_integrity': 'passed', 'server_zip_integrity': 'passed'}, ensure_ascii=False))


def verify_archive(path: Path, manifest: dict, prefix: str) -> None:
    with zipfile.ZipFile(path) as archive:
        if archive.testzip() is not None:
            raise ValueError(f'ZIP integrity check failed: {path}')
        expected = {prefix + item['path'] for item in manifest['files']} | {prefix + 'SOURCE_MANIFEST.json'}
        if set(archive.namelist()) != expected:
            raise ValueError(f'ZIP content differs from manifest: {path}')
        for item in manifest['files']:
            data = archive.read(prefix + item['path'])
            if len(data) != item['bytes'] or sha256(data) != item['sha256']:
                raise ValueError(f'Archive bytes differ: {item["path"]}')


if __name__ == '__main__':
    main()
