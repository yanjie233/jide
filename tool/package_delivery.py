"""Package source and Web deliverables without machine paths or signing material."""
from pathlib import Path
import zipfile

root = Path(__file__).resolve().parents[1]
out = root / 'artifacts'
out.mkdir(exist_ok=True)
allowed_roots = {'lib', 'test', 'tool', 'android', 'ios', 'web', '.github'}
allowed_files = {'pubspec.yaml', 'pubspec.lock', 'analysis_options.yaml', 'README.md', 'SELF-BUILD.md', '.gitignore', '.metadata'}
skip_dirs = {'build', '.gradle', '.dart_tool', '.cxx', 'ephemeral', 'Pods', '.symlinks', '__pycache__', 'xcuserdata'}
skip_names = {'local.properties', 'Generated.xcconfig', 'flutter_export_environment.sh', 'GeneratedPluginRegistrant.java', 'key.properties', '.DS_Store'}
for name, source in [('jide-source-0.1.0.zip', True), ('jide-web-0.1.0.zip', False)]:
    with zipfile.ZipFile(out / name, 'w', zipfile.ZIP_DEFLATED) as archive:
        base = root if source else root / 'build/web'
        for path in sorted(base.rglob('*')):
            if not path.is_file():
                continue
            relative = path.relative_to(base)
            if source:
                if relative.parts[0] not in allowed_roots and str(relative) not in allowed_files:
                    continue
                if skip_dirs.intersection(relative.parts) or path.name in skip_names:
                    continue
                if path.suffix.lower() in {'.p12', '.mobileprovision', '.jks', '.keystore', '.pem', '.key'}:
                    raise RuntimeError(f'Secret-like file in source: {relative}')
            archive.write(path, str(Path('jide') / relative) if source else str(relative))
    with zipfile.ZipFile(out / name) as archive:
        assert archive.testzip() is None
        if source:
            assert 'jide/lib/live_preview.dart' in archive.namelist()
    print(name, (out / name).stat().st_size)
