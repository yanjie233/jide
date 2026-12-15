import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jide/domain.dart';
import 'package:jide/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const capability = MethodChannel('jide/glass');
  Future<TaskStore> launch(
    WidgetTester tester,
    TargetPlatform platform, {
    bool supported = true,
  }) async {
    debugDefaultTargetPlatformOverride = platform;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.physicalSize = const Size(360, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(capability, (call) async => supported);
    messenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      (call) async => null,
    );
    addTearDown(() {
      messenger.setMockMethodCallHandler(capability, null);
      messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
    });
    SharedPreferences.setMockInitialValues({});
    final store = TaskStore();
    await store.load();
    store.settings.swipeTutorialSeen = true;
    store.addQuick('整理发票');
    await tester.pumpWidget(JideApp(store: store));
    await tester.pumpAndSettle();
    return store;
  }

  testWidgets('老系统保留原导航和快录', (tester) async {
    await launch(tester, TargetPlatform.iOS, supported: false);
    expect(find.byType(UiKitView), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
    await tester.tap(find.text('设置').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('待办').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quickInput')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('原生玻璃覆盖操作栏且不拦截快录、搜索和详细录入', (tester) async {
    await launch(tester, TargetPlatform.iOS);
    final panes = find.byWidgetPredicate(
      (w) => w is UiKitView && w.viewType == 'jide/glass/pane',
    );
    expect(panes, findsNWidgets(2));
    final field = find.byKey(const Key('quickInput'));
    await tester.enterText(field, '会后整理');
    await tester.pump();
    await tester.tap(find.byTooltip('搜索任务').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('退出搜索'));
    await tester.pumpAndSettle();
    expect(find.text('会后整理'), findsOneWidget);
    await tester.tap(find.byTooltip('详细录入').hitTestable());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('taskTitle')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('iOS 26 用系统标签栏，切换后保留待办草稿，拒绝越界索引', (tester) async {
    await launch(tester, TargetPlatform.iOS);
    final tabs = find.byWidgetPredicate(
      (w) => w is UiKitView && w.viewType == 'jide/glass/tabs',
    );
    expect(tabs, findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    final view = tester.widget<UiKitView>(tabs);
    expect((view.creationParams as Map)['index'], 0);
    await tester.enterText(find.byKey(const Key('quickInput')), '保留这条草稿');
    await tester.pump();
    Future<void> select(int index) async {
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'jide/glass/tabs/events',
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('select', index),
        ),
        (_) {},
      );
      await tester.pumpAndSettle();
    }

    await select(3);
    expect(find.text('整理发票'), findsOneWidget);
    await select(1);
    expect(find.byKey(const Key('quickInput')), findsNothing);
    expect(find.text('复盘'), findsOneWidget);
    await select(0);
    expect(find.text('保留这条草稿'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
