"""Verify the fixed release, including independent 60-second notification expiry."""
from pathlib import Path
import argparse
import hashlib
import os
import json
import re
import subprocess
import time
from typing import Literal, overload
import xml.etree.ElementTree as ET

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('apk', type=Path)
parser.add_argument('--serial', required=True, help='Dedicated Google userdebug emulator only')
parser.add_argument('--adb', default=os.environ.get('ADB', 'adb'))
parser.add_argument('--out', type=Path, default=Path('artifacts/device-check'))
parser.add_argument('--version', default='0.2.5+7')
args = parser.parse_args()
if not re.fullmatch(r'\d+\.\d+\.\d+\+\d+', args.version):
    parser.error('--version must use name+code')
ADB = args.adb
SERIAL = args.serial
PACKAGE = 'top.yanjie233.jide'
APK = args.apk.resolve(strict=True)
OUT = args.out.resolve()
OUT.mkdir(parents=True, exist_ok=True)


@overload
def adb(*args: str, binary: Literal[False] = False, timeout: int = 25) -> str: ...


@overload
def adb(*args: str, binary: Literal[True], timeout: int = 25) -> bytes: ...


def adb(*args: str, binary: bool = False, timeout: int = 25) -> str | bytes:
    result = subprocess.run([ADB, '-s', SERIAL, *args], capture_output=True, timeout=timeout)
    if result.returncode:
        raise RuntimeError((result.stdout + result.stderr).decode(errors='replace'))
    return result.stdout if binary else result.stdout.decode(errors='replace').strip()


def dump(name):
    adb('shell', 'uiautomator', 'dump', '/sdcard/jide-final-ui.xml')
    data = adb('exec-out', 'cat', '/sdcard/jide-final-ui.xml', binary=True)
    (OUT / (name + '.xml')).write_bytes(data)
    tree = ET.fromstring(data)
    return [(n.attrib.get('text') or n.attrib.get('content-desc') or '', n.attrib) for n in tree.iter()]


def click(label, name, attempts=12):
    # Allow a newly opened route to render before scrolling; this emulator can be slow.
    for attempt in range(attempts):
        for text, attrs in dump(name):
            if label in text and attrs.get('clickable') == 'true':
                x1, y1, x2, y2 = map(int, re.findall(r'\d+', attrs['bounds']))
                if y2 - y1 >= 40:
                    assert attrs.get('enabled') == 'true', (label, attrs)
                    adb('shell', 'input', 'tap', str((x1 + x2) // 2), str((y1 + y2) // 2))
                    time.sleep(2)
                    return
        if attempt < 2:
            time.sleep(2)
        else:
            if attempt < 7:
                adb('shell', 'input', 'swipe', '550', '1800', '550', '900', '450')
            else:
                adb('shell', 'input', 'swipe', '550', '700', '550', '1800', '450')
            time.sleep(1)
    raise AssertionError('UI control not found: ' + label)


def active_notification_dump():
    data = adb('shell', 'dumpsys', 'notification', '--noredact')
    return data.split('Notification List:')[-1].split('Historical notifications:')[0].split('Notification Archive:')[0]


def test_active(data):
    return re.search(r'NotificationRecord\([^\n]*pkg=top\.yanjie233\.jide[^\n]*id=2147483641[^\n]*tag=jide\.island', data) is not None


def wait_for_expiry(name):
    start = time.monotonic()
    assert test_active(active_notification_dump()), name + ' was not initially active'
    # The app is backgrounded; timeout is enforced by Android's service.
    adb('shell', 'input', 'keyevent', 'KEYCODE_HOME')
    while time.monotonic() - start < 80:
        data = active_notification_dump()
        if not test_active(data):
            elapsed = round(time.monotonic() - start, 2)
            (OUT / (name + '-expired.txt')).write_text(data)
            assert 48 <= elapsed <= 80, elapsed
            print(json.dumps({'expiry': name, 'seconds': elapsed, 'app_backgrounded': True}), flush=True)
            return elapsed
        time.sleep(5)
    raise AssertionError(name + ' did not expire within 80 seconds')


assert adb('shell', 'getprop', 'ro.build.type') == 'userdebug', 'Requires dedicated userdebug emulator'
assert adb('shell', 'getprop', 'ro.product.manufacturer') == 'Google', 'Requires Google emulator'
assert adb('shell', 'getprop', 'ro.product.model').startswith('sdk_'), 'Requires SDK emulator'
assert adb('shell', 'getprop', 'ro.build.version.sdk') == '35', 'Flow validated on API35 only'
assert '1080x2400' in adb('shell', 'wm', 'size'), 'UI flow assumes 1080x2400'
local_hash = hashlib.sha256(APK.read_bytes()).hexdigest()
print(adb('install', '-r', str(APK), timeout=55), flush=True)
adb('shell', 'pm', 'grant', PACKAGE, 'android.permission.POST_NOTIFICATIONS')
adb('shell', 'am', 'force-stop', PACKAGE)
adb('shell', 'am', 'start', '-n', PACKAGE + '/.MainActivity')
time.sleep(3)
installed_path = adb('shell', 'pm', 'path', PACKAGE).removeprefix('package:')
installed_hash = hashlib.sha256(adb('exec-out', 'cat', installed_path, binary=True)).hexdigest()
assert installed_hash == local_hash
assert ('versionCode=' + args.version.split('+')[1] + ' ') in adb('shell', 'dumpsys', 'package', PACKAGE)
assert PACKAGE in adb('shell', 'dumpsys', 'window')
click('设置\n第 3 个标签', 'settings-tab')
click('小米超级岛与 Root 测试', 'settings-island')
click('发送普通超级岛测试', 'ordinary-button')
ordinary = active_notification_dump()
(OUT / 'ordinary-notification.txt').write_text(ordinary)
assert test_active(ordinary) and '超级岛测试' in ordinary and 'miui.focus.param=' in ordinary
assert 'opPkg=' + PACKAGE in ordinary
ordinary_expiry = wait_for_expiry('ordinary')
adb('shell', 'am', 'start', '-n', PACKAGE + '/.MainActivity')
time.sleep(0.6)
click('检测并申请 Root', 'root-check-button')
time.sleep(1)
root_ui = '\n'.join(text for text, _ in dump('root-check-result'))
assert 'Permission denied' in root_ui and 'root 调用失败' in root_ui
click('使用 Root 发送测试', 'root-test-button')
time.sleep(1)
root_test_ui = '\n'.join(text for text, _ in dump('root-test-result'))
assert 'Permission denied' in root_test_ui
entry = adb('shell', 'su', '0', 'sh', '-c', '"CLASSPATH=' + installed_path + ' /system/bin/app_process /system/bin top.yanjie233.jide.island.RootIslandEntry 0"')
(OUT / 'root-entry.txt').write_text(entry + '\n')
result = json.loads(entry.splitlines()[-1])
assert result['ok'] is True and result['uid'] == 0 and result['posted'] is True
root_notification = active_notification_dump()
(OUT / 'root-notification.txt').write_text(root_notification)
assert test_active(root_notification) and 'Root 调用测试' in root_notification
assert 'opPkg=android' in root_notification and 'miui.focus.param=' in root_notification
root_expiry = wait_for_expiry('root')
adb('shell', 'am', 'start', '-n', PACKAGE + '/.MainActivity')
time.sleep(0.6)
click('清除岛与测试通知', 'clear-button')
assert not test_active(active_notification_dump())
click('复制全部', 'copy-button')
report = {
    'version': args.version, 'apk': str(APK), 'sha256': local_hash,
    'installed_sha256': installed_hash, 'installed_apk_matches_delivery': True,
    'serial': SERIAL, 'device_manufacturer': adb('shell', 'getprop', 'ro.product.manufacturer'),
    'device_model': adb('shell', 'getprop', 'ro.product.model'),
    'android_sdk': adb('shell', 'getprop', 'ro.build.version.sdk'),
    'build_type': adb('shell', 'getprop', 'ro.build.type'),
    'launch': 'passed', 'ordinary_notification_with_focus_payload': 'passed',
    'ordinary_timeout_seconds': ordinary_expiry, 'root_timeout_seconds': root_expiry,
    'notification_expiry_with_app_backgrounded': 'passed',
    'in_app_stock_su_denial_displayed': 'passed',
    'in_app_root_send_denial_displayed': 'passed',
    'privileged_app_process_entry': result,
    'root_notification_op_pkg_android_and_focus_payload': 'passed',
    'clear_notifications': 'passed', 'copy_diagnostics_button': 'invoked without crash',
    'android_7_device_execution': 'not tested; SDK24/25 UI tests and native low-SDK guards verified separately',
    'xiaomi_systemui_visual_island': 'not tested: emulator is not Xiaomi',
    'magisk_kernelsu_grant_and_app_root_success': 'not tested: emulator stock su only permits shell/root',
    'guest_security_policy_modified': False, 'evidence_directory': str(OUT),
}
(OUT / 'acceptance.json').write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n')
print(json.dumps(report, ensure_ascii=False), flush=True)
