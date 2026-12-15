import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jide/domain.dart';
import 'package:jide/island_page.dart';
import 'package:jide/island_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('jide/island');
  final calls = <MethodCall>[];
  var sdk = 35;
  setUp(() {
    sdk = 35;
    SharedPreferences.setMockInitialValues({});
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'diagnostics') {
            return {
              'sdk': sdk,
              'focusProtocol': 0,
              'focusAllowed': null,
              'notificationsAllowed': true,
              'rootStatus': '尚未检测 Root',
            };
          }
          return {'ok': false, 'message': 'root 未授权'};
        });
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test(
    'snapshot carries current tasks and rules without completed tasks',
    () async {
      final due = DateTime(2026, 12, 12, 12);
      final tasks = [
        Task(id: 'keep', title: '取快递', due: due, priority: 1),
        Task(id: 'done', title: '已完成', due: due, status: 'done'),
        Task(id: 'no-time', title: '未设时间'),
      ];
      final settings = Settings()..islandHours = 0;
      // This regression explicitly covers the optional important-only filter.
      settings.islandRule = '仅紧急和重要';
      await IslandService.synchronize(tasks, settings);
      final snapshot = jsonDecode(
        (calls.single.arguments as Map)['snapshot'] as String,
      ) as Map;
      expect(snapshot['hours'], 0);
      expect(snapshot['onlyImportant'], true);
      expect((snapshot['tasks'] as List).length, 1);
      expect(snapshot['tasks'][0]['id'], 'keep');
      expect(snapshot['tasks'][0]['due'], due.millisecondsSinceEpoch);
      expect(IslandService.lastError, isNull);
      tasks.first.status = 'done';
      await IslandService.synchronize(tasks, settings);
      expect(
        (jsonDecode((calls.last.arguments as Map)['snapshot'] as String)
            as Map)['tasks'],
        isEmpty,
      );
    },
  );

  for (final oldSdk in [24, 25]) {
    testWidgets(
      'Android $oldSdk blocks test notifications and keeps root detection available',
      (tester) async {
        sdk = oldSdk;
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final store = TaskStore();
        await store.load();
        await tester.pumpWidget(MaterialApp(home: IslandPage(store: store)));
        await tester.pumpAndSettle();
        expect(
          find.text('测试通知需要 Android 8.0 及以上；当前系统无法保证 60 秒自动清除。Root 检测仍可使用。'),
          findsOneWidget,
        );
        final normal = find.byKey(const Key('islandTest'));
        await tester.scrollUntilVisible(normal, 250);
        expect(tester.widget<FilledButton>(normal).onPressed, isNull);
        final root = find.byKey(const Key('islandRootTest'));
        await tester.scrollUntilVisible(root, 250);
        expect(tester.widget<OutlinedButton>(root).onPressed, isNull);
        final rootCheck = find.byKey(const Key('islandRootCheck'));
        expect(tester.widget<OutlinedButton>(rootCheck).onPressed, isNotNull);
        expect(
          calls.where((c) => c.method == 'test' || c.method == 'rootTest'),
          isEmpty,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        store.dispose();
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }

  testWidgets(
    'Android 26 enables and routes ordinary and root test notification buttons',
    (tester) async {
      sdk = 26;
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = TaskStore();
      await store.load();
      await tester.pumpWidget(MaterialApp(home: IslandPage(store: store)));
      await tester.pumpAndSettle();
      final normal = find.byKey(const Key('islandTest'));
      await tester.scrollUntilVisible(normal, 250);
      expect(tester.widget<FilledButton>(normal).onPressed, isNotNull);
      await tester.tap(normal);
      await tester.pumpAndSettle();
      expect(calls.where((c) => c.method == 'test').length, 1);
      final root = find.byKey(const Key('islandRootTest'));
      await tester.scrollUntilVisible(
        root,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.widget<OutlinedButton>(root).onPressed, isNotNull);
      await tester.tap(root);
      await tester.pumpAndSettle();
      expect(calls.where((c) => c.method == 'rootTest').length, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      store.dispose();
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets(
    'root is requested only from its explicit button and rejection stays visible',
    (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = TaskStore();
      await store.load();
      await tester.pumpWidget(MaterialApp(home: IslandPage(store: store)));
      await tester.pumpAndSettle();
      expect(calls.where((c) => c.method.startsWith('root')), isEmpty);
      final root = find.byKey(const Key('islandRootCheck'));
      await tester.scrollUntilVisible(root.hitTestable(), 200);
      await tester.pumpAndSettle();
      await tester.tap(root.hitTestable());
      await tester.pumpAndSettle();
      expect(calls.where((c) => c.method == 'rootCheck').length, 1);
      expect(find.text('root 未授权'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      store.dispose();
      debugDefaultTargetPlatformOverride = null;
    },
  );
}
