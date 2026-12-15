"""Check indexed release paths, versions, and local Markdown links."""
from __future__ import annotations
import re
import subprocess
from pathlib import Path
from urllib.parse import unquote, urlsplit

ROOT = Path(__file__).resolve().parents[1]
BLOCKED_NAMES = {'.env', 'secrets.json', 'key.properties', 'local.properties'}
BLOCKED_SUFFIXES = {'.db', '.sqlite', '.sqlite3', '.jks', '.keystore', '.p12', '.p8', '.key', '.pem', '.ipa', '.apk'}


def main():
    names = subprocess.check_output(['git', 'ls-files', '-z'], cwd=ROOT).decode().split('\0')
    errors = []
    markdown = []
    for name in filter(None, names):
        path = ROOT / name
        if not path.is_file():
            errors.append(f'Missing indexed file: {name}')
            continue
        if path.name in BLOCKED_NAMES or path.suffix.lower() in BLOCKED_SUFFIXES:
            errors.append(f'Private/runtime file indexed: {name}')
        if path.suffix == '.md':
            markdown.append(path)
    for path in markdown:
        text = re.sub(r'```.*?```', '', path.read_text(), flags=re.S)
        for match in re.finditer(r'!?\[[^\]]*\]\(([^)]+)\)', text):
            href = match.group(1).split(' "', 1)[0].strip('<>')
            url = urlsplit(href)
            if url.scheme or not url.path or href.startswith('#'):
                continue
            target = (path.parent / unquote(url.path)).resolve()
            if not target.exists():
                errors.append(f'Broken link: {path.relative_to(ROOT)} -> {href}')
    version = re.search(r'^version:\s*(.+)\+(\d+)\s*$', (ROOT / 'pubspec.yaml').read_text(), re.M)
    server = re.search(r'__version__\s*=\s*"([^"]+)"', (ROOT / 'server/__init__.py').read_text())
    if not version or not server or version[1] != server[1]:
        errors.append('Client/server versions disagree')
    required = ['LICENSE', 'NOTICE', 'CONTRIBUTING.md', 'SECURITY.md', 'THIRD_PARTY_NOTICES.md', 'docs/SERVER_DEPLOYMENT.md']
    errors += [f'Missing release document: {name}' for name in required if not (ROOT / name).is_file()]
    if errors:
        raise SystemExit('\n'.join(errors))
    assert version is not None
    print(f'Validated {len(markdown)} Markdown documents, indexed paths and release version {version[1]}')


if __name__ == '__main__':
    main()
