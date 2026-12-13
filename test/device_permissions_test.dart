import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jide/local_reminders.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  var enabled = false;
  bool? requestResult;
  var requests = 0;
  final calls = <MethodCall>[];
  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    SharedPreferences.setMockInitialValues({});
    enabled = false;
    requestResult = null;
    requests = 0;
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          switch (call.method) {
            case 'initialize':
              return true;
            case 'areNotificationsEnabled':
              return enabled;
            case 'requestNotificationsPermission':
              requests++;
              return requestResult;
            case 'openAppNotificationSettings':
              return true;
            default:
              return null;
          }
        });
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('a missing request result cannot claim that blocked notifications are granted', () async {
    expect(await LocalReminderService.instance.requestPermission(), isFalse);
  });

  test(
    'startup asks once after denial, including concurrent callers',
    () async {
      requestResult = false;
      final results = await Future.wait([
        LocalReminderService.instance.ensureStartupPermission(),
        LocalReminderService.instance.ensureStartupPermission(),
      ]);
      expect(results, [false, false]);
      expect(requests, 1);
      expect(
        await LocalReminderService.instance.ensureStartupPermission(),
        isFalse,
      );
      expect(requests, 1);
      expect(LocalReminderService.instance.notificationsGranted, isFalse);
    },
  );

  test(
    'an existing system grant skips the startup permission dialog',
    () async {
      enabled = true;
      expect(
        await LocalReminderService.instance.ensureStartupPermission(),
        isTrue,
      );
      expect(requests, 0);
      expect(LocalReminderService.instance.notificationsGranted, isTrue);
    },
  );

  test(
    'refresh reads changes made in the system settings without prompting',
    () async {
      final service = LocalReminderService.instance;
      enabled = false;
      expect(await service.refreshPermissionStatus(), isFalse);
      enabled = true;
      expect(await service.refreshPermissionStatus(), isTrue);
      expect(service.notificationsGranted, isTrue);
      enabled = false;
      expect(await service.refreshPermissionStatus(), isFalse);
      expect(service.notificationsGranted, isFalse);
      expect(requests, 0);
    },
  );

  test(
    'system notification settings can be opened without requesting a grant',
    () async {
      expect(
        await LocalReminderService.instance.openNotificationSettings(),
        isTrue,
      );
      expect(requests, 0);
      expect(
        calls.any((c) => c.method == 'openAppNotificationSettings'),
        isTrue,
      );
    },
  );

  test('AI completion notices respect the current system permission', () async {
    final service = LocalReminderService.instance;
    enabled = false;
    await service.showAiNotice('识别完成');
    expect(calls.where((c) => c.method == 'show'), isEmpty);
    enabled = true;
    await service.showAiNotice('识别完成');
    final shown = calls.singleWhere((c) => c.method == 'show');
    expect((shown.arguments as Map)['body'], '识别完成');
    expect(requests, 0);
  });
}
