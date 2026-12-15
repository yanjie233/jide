import 'package:flutter_test/flutter_test.dart';
import 'package:jide/domain.dart';
import 'package:jide/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('浅色和深色主题都继承系统字体与回退字体', () {
    for (final brightness in Brightness.values) {
      final base = ThemeData(
        useMaterial3: true,
        brightness: brightness,
      ).textTheme;
      final styled = makeTheme(brightness);
      final type = styled.textTheme;
      for (final (actual, original) in [
        (type.titleLarge!, base.titleLarge!),
        (type.titleMedium!, base.titleMedium!),
        (type.bodyLarge!, base.bodyLarge!),
        (type.bodyMedium!, base.bodyMedium!),
        (type.bodySmall!, base.bodySmall!),
        (type.labelLarge!, base.labelLarge!),
        (
          styled.navigationBarTheme.labelTextStyle!.resolve({})!,
          base.labelMedium!,
        ),
      ]) {
        expect(actual.fontFamily, original.fontFamily);
        expect(actual.fontFamilyFallback, original.fontFamilyFallback);
      }
    }
  });

  Future<TaskStore> launch(WidgetTester tester, {bool large = false}) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(340, 716);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    if (large) {
      tester.platformDispatcher.textScaleFactorTestValue = 1.45;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    }
    final store = TaskStore();
    await store.load();
    store.settings.swipeTutorialSeen = true;
    if (large) store.settings.theme = '深色';
    store.addQuick('取快递 #小区北门');
    store.addQuick('明天9点开会');
    await tester.pumpWidget(JideApp(store: store));
    await tester.pumpAndSettle();
    return store;
  }

  testWidgets('录入页的优先级和快捷日期按钮使用系统字体', (tester) async {
    await launch(tester);
    await tester.tap(find.byTooltip('详细录入'));
    await tester.pumpAndSettle();
    final family = ThemeData().textTheme.labelLarge!.fontFamily;
    for (final label in [...priorities, '明天 09:00']) {
      final target = find.text(label);
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      final rich = find.descendant(of: target, matching: find.byType(RichText));
      expect(
        tester.widget<RichText>(rich).text.style?.fontFamily,
        family,
        reason: label,
      );
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('搜索支持清除，退出搜索后保留快录草稿', (tester) async {
    await launch(tester);
    final quick = find.byKey(const Key('quickInput'));
    await tester.enterText(quick, '买牛奶');
    await tester.tap(find.byTooltip('搜索任务'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('taskSearch')), '北门');
    await tester.pumpAndSettle();
    expect(find.text('开会'), findsNothing);
    expect(find.text('取快递'), findsOneWidget);
    await tester.tap(find.byTooltip('清空搜索'));
    await tester.pumpAndSettle();
    expect(find.text('开会'), findsOneWidget);
    await tester.tap(find.byTooltip('退出搜索'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(quick).controller!.text, '买牛奶');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('快录空白时禁用提交，输入后恢复，保存后再次禁用', (tester) async {
    final store = await launch(tester);
    final save = find.byKey(const Key('quickSave'));
    final field = find.byKey(const Key('quickInput'));
    await tester.enterText(field, '   ');
    await tester.pump();
    expect(tester.widget<IconButton>(save).onPressed, isNull);
    await tester.enterText(field, '提醒我买早餐');
    await tester.pumpAndSettle();
    expect(tester.widget<IconButton>(save).onPressed, isNotNull);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(store.pending.any((task) => task.title == '买早餐'), isTrue);
    expect(tester.widget<IconButton>(save).onPressed, isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('筛选无结果仍可直接回到完整列表', (tester) async {
    await launch(tester);
    await tester.tap(find.text('超时'));
    await tester.pumpAndSettle();
    expect(find.text('开会'), findsNothing);
    await tester.tap(find.text('查看全部待办'));
    await tester.pumpAndSettle();
    expect(find.text('开会'), findsOneWidget);
    expect(find.text('取快递'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('窄屏大字下可看完整详情、复盘和设置，未配对时说明本地状态', (tester) async {
    await launch(tester, large: true);
    await tester.tap(find.text('开会'));
    await tester.pumpAndSettle();
    expect(find.text('下一次提醒'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('复盘').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('最近七天'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('设置').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('未配对'), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
