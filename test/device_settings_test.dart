import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jide/domain.dart';
import 'package:jide/settings_page.dart';
import 'package:jide/local_reminders.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const notifications = MethodChannel(
    'dexterous.com/flutter/local_notifications',
  );
  const device = MethodChannel('jide/device');
  const homeWidget = MethodChannel('home_widget');
  const island = MethodChannel('jide/island');
  var enabled = false;
  final deviceCalls = <String>[];
  final widgetData = <String, dynamic>{};
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    enabled = false;
    deviceCalls.clear();
    widgetData.clear();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      island,
      (_) async => <String, dynamic>{'ok': true},
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('flutter_timezone'),
      (_) async => 'Asia/Shanghai',
    );
    messenger.setMockMethodCallHandler(notifications, (call) async {
      switch (call.method) {
        case 'initialize':
          return true;
        case 'areNotificationsEnabled':
          return enabled;
        case 'requestNotificationsPermission':
          enabled = true;
          return true;
        case 'openAppNotificationSettings':
          return true;
        default:
          return null;
      }
    });
    messenger.setMockMethodCallHandler(homeWidget, (call) async {
      switch (call.method) {
        case 'getInstalledWidgets':
          return <dynamic>[];
        case 'getWidgetData':
          return widgetData[(call.arguments as Map)['id']];
        case 'saveWidgetData':
          final args = call.arguments as Map;
          widgetData[args['id'] as String] = args['data'];
          return true;
        case 'updateWidget':
          return true;
        default:
          return null;
      }
    });
    messenger.setMockMethodCallHandler(device, (call) async {
      deviceCalls.add(call.method);
      return false;
    });
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final c in [notifications, device, homeWidget, island]) {
      messenger.setMockMethodCallHandler(c, null);
    }
  });

  testWidgets(
    'settings show permission changes and launcher fallback on a small screen',
    (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = TaskStore();
      await store.load();
      await LocalReminderService.instance.initialize();
      await LocalReminderService.instance.refreshPermissionStatus();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SettingsPage(store: store)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('notificationPermission')),
        250,
      );
      expect(find.textContaining('未授权'), findsWidgets);
      await tester.tap(find.byKey(const Key('notificationPermission')));
      await tester.pumpAndSettle();
      expect(find.textContaining('已授权'), findsWidgets);
      await tester.scrollUntilVisible(
        find.byKey(const Key('addHomeWidget')),
        250,
      );
      await tester.pumpAndSettle();
      final add = find.byKey(const Key('addHomeWidget')).hitTestable();
      expect(add, findsOneWidget);
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(deviceCalls, contains('pinWidget'));
      expect(find.textContaining('长按桌面空白处'), findsWidgets);
      expect(widgetData['pending_count'], 0);
      expect(widgetData['widget_tasks'], '[]');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    },
  );
}
