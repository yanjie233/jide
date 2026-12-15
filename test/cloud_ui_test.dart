import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jide/cloud_controller.dart';
import 'package:jide/domain.dart';
import 'package:jide/main.dart';
import 'package:jide/connection_page.dart';

import 'cloud_controller_test.dart' show MemoryVault;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets('首页三态图标在搜索左侧，未配对可打开配置', (tester) async {
    final store = TaskStore();
    await store.load();
    final cloud = CloudController(store, vault: MemoryVault());
    await tester.pumpWidget(JideApp(store: store, cloud: cloud));
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(find.byKey(const Key('cloudSync'))).dx,
      lessThan(tester.getCenter(find.byTooltip('搜索任务')).dx),
    );
    expect(find.byTooltip('同步失败'), findsOneWidget);
    cloud.status = CloudStatus.syncing;
    await tester.pumpWidget(JideApp(store: store, cloud: cloud));
    await tester.pump();
    expect(find.byTooltip('同步中'), findsOneWidget);
    cloud.status = CloudStatus.synced;
    await tester.pumpWidget(JideApp(store: store, cloud: cloud));
    await tester.pumpAndSettle();
    expect(find.byTooltip('已同步'), findsOneWidget);
    await tester.tap(find.byKey(const Key('cloudSync')));
    await tester.pumpAndSettle();
    expect(find.byType(ConnectionPage), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    cloud.dispose();
  });

  testWidgets('小屏配置AI与超时可保存并重载，不出现布局溢出', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = TaskStore();
    await store.load();
    final cloud = CloudController(store, vault: MemoryVault());
    await tester.pumpWidget(
      MaterialApp(
        home: ConnectionPage(store: store, cloud: cloud),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('aiMode')).hitTestable(),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('aiMode')).hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.text('App 内配置 OpenAI 兼容接口').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.text('OpenAI 兼容地址'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    final base = find.byKey(const Key('aiBase'));
    final model = find.byKey(const Key('aiModel'));
    await tester.ensureVisible(base);
    await tester.enterText(base, 'https://ai.example/v1');
    await tester.ensureVisible(model);
    await tester.enterText(model, 'custom-model');
    await tester.scrollUntilVisible(
      find.byKey(const Key('aiTimeout')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(find.byKey(const Key('aiTimeout')), '0');
    await tester.ensureVisible(find.text('保存 AI 配置'));
    await tester.tap(find.text('保存 AI 配置'));
    await tester.pumpAndSettle();
    expect(find.text('请输入 1–120 秒'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('aiTimeout')), '7');
    await tester.ensureVisible(find.text('保存 AI 配置'));
    await tester.tap(find.text('保存 AI 配置'));
    await tester.pumpAndSettle();
    final loaded = TaskStore();
    await loaded.load();
    expect(loaded.settings.aiMode, 'local');
    expect(loaded.settings.aiTimeoutSeconds, 7);
    expect(loaded.settings.aiBaseUrl, 'https://ai.example/v1');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    cloud.dispose();
  });
}
