import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jide/main.dart';
import 'package:jide/domain.dart';
import 'package:jide/live_preview.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  Future<TaskStore> store() async {
    final s = TaskStore();
    await s.load();
    return s;
  }

  testWidgets('快录、编辑、顺延保留截止、滑动完成与撤销', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final s = await store();
    await tester.pumpWidget(JideApp(store: s));
    await tester.pumpAndSettle();
    expect(find.text('这里暂时没有任务'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('quickInput')),
      '明天下午3点去南门取快递 紧急 #南门顺丰',
    );
    await tester.tap(find.byKey(const Key('quickSave')));
    await tester.pumpAndSettle();
    expect(s.tasks.length, 1);
    final task = s.tasks.single;
    final due = task.due;
    expect(task.priority, 0);
    expect(task.anchor, '南门顺丰');
    await tester.tap(find.byTooltip('任务操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('稍后提醒'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('15 分钟后'));
    await tester.pumpAndSettle();
    expect(task.due, due);
    expect(task.nextReminder, isNot(due));
    await tester.drag(
      find.byKey(ValueKey('${task.id}-${task.status}')),
      const Offset(500, 0),
    );
    await tester.pumpAndSettle();
    expect(task.status, 'done');
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(s.pending.length, 1);
    await tester.tap(find.byTooltip('任务操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑 / 改期'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('taskTitle')), '带上取件码');
    await tester.tap(find.byKey(const Key('editorSave')));
    await tester.pumpAndSettle();
    expect(s.pending.single.title, '带上取件码');
    expect(find.text('带上取件码'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('编辑器校验、复盘、设置和组件预览在小屏正常', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final s = await store();
    await tester.pumpWidget(JideApp(store: s));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('详细录入'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('editorSave')));
    await tester.pumpAndSettle();
    expect(find.text('请填写任务标题'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('taskTitle')), '测试详细录入');
    await tester.tap(find.byKey(const Key('editorSave')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('复盘').last);
    await tester.pumpAndSettle();
    expect(find.text('今天，收个尾'), findsOneWidget);
    await tester.tap(find.text('设置').last);
    await tester.pumpAndSettle();
    expect(find.text('提醒策略'), findsOneWidget);
    await tester.tap(find.text('每 5 分钟 · 铃声 6 秒'));
    await tester.pumpAndSettle();
    expect(find.text('提示音时长'), findsOneWidget);
    await tester.tapAt(const Offset(20, 60));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('组件预览'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('组件预览'));
    await tester.pumpAndSettle();
    expect(find.text('小号 · 当前第一件事'), findsOneWidget);
    await tester.tap(find.byTooltip('完成任务').first);
    await tester.pumpAndSettle();
    expect(s.pending, isEmpty);
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(s.pending.length, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('实时展示按规则筛选、稍后提醒、完成与撤销', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final s = await store();
    final task = s.addQuick('10分钟后取快递 紧急 #南门');
    s.addQuick('明天9点开会 重要');
    s.addQuick('10分钟后买牛奶 普通');
    final due = task.due;
    await tester.pumpWidget(MaterialApp(home: LivePreview(store: s)));
    await tester.pumpAndSettle();
    expect(find.text('南门'), findsOneWidget);
    expect(find.text('开会'), findsNothing);
    expect(find.text('买牛奶'), findsNothing);
    await tester.tap(find.text('+15 分钟'));
    await tester.pumpAndSettle();
    expect(task.due, due);
    expect(task.nextReminder, isNot(due));
    await tester.tap(find.byKey(const Key('liveComplete')));
    await tester.pumpAndSettle();
    expect(task.status, 'done');
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(s.pending.any((t) => t.id == task.id), true);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('深色大字体布局不溢出', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final s = await store();
    s.settings.theme = '深色';
    s.addQuick('10分钟后提交一份名字比较长的任务清单和项目资料 重要 #办公室');
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
        child: JideApp(store: s),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
