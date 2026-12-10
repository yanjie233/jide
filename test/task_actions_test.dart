import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jide/domain.dart';
import 'package:jide/main.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  Future<TaskStore> setup(WidgetTester tester, {bool seen = true}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final s = TaskStore();
    await s.load();
    s.settings.swipeTutorialSeen = seen;
    s.addQuick('取快递');
    await tester.pumpWidget(JideApp(store: s));
    await tester.pumpAndSettle();
    return s;
  }

  testWidgets('快录提示精简，加号打开录入，卡片无完成对勾且右滑完成可撤销', (tester) async {
    final s = await setup(tester);
    final input = tester.widget<TextField>(find.byKey(const Key('quickInput')));
    expect(input.decoration!.hintText, '一句话记下');
    final add = find.byTooltip('详细录入');
    expect(
      find.descendant(of: add, matching: find.byIcon(Icons.add_rounded)),
      findsOneWidget,
    );
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('taskTitle')), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byTooltip('完成任务'), findsNothing);
    final task = s.tasks.single;
    await tester.drag(
      find.byKey(ValueKey('${task.id}-${task.status}')),
      const Offset(500, 0),
    );
    await tester.pumpAndSettle();
    expect(s.tasks.single.status, 'done');
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(s.pending.length, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('无时间收进右侧筛选菜单，选择和返回全部可更新任务列表', (tester) async {
    final s = await setup(tester);
    s.addQuick('明天9点开会');
    await tester.pumpAndSettle();
    expect(find.text('无时间'), findsNothing);
    expect(find.text('开会'), findsOneWidget);
    final filterButton = find.byTooltip('筛选任务');
    expect(filterButton, findsOneWidget);
    expect(tester.getCenter(filterButton).dx, greaterThan(330));
    await tester.tap(filterButton);
    await tester.pumpAndSettle();
    await tester.tap(
      find.ancestor(
        of: find.text('无时间'),
        matching: find.byType(CheckedPopupMenuItem<int>),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('取快递'), findsOneWidget);
    expect(find.text('开会'), findsNothing);
    await tester.tap(filterButton);
    await tester.pumpAndSettle();
    final selected = tester.widget<CheckedPopupMenuItem<int>>(
      find.ancestor(
        of: find.text('无时间'),
        matching: find.byType(CheckedPopupMenuItem<int>),
      ),
    );
    expect(selected.checked, isTrue);
    await tester.tap(
      find.ancestor(
        of: find.text('全部').last,
        matching: find.byType(CheckedPopupMenuItem<int>),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('开会'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('取消须确认，默认保留历史，先划去再移除', (tester) async {
    final s = await setup(tester);
    await tester.tap(find.byTooltip('任务操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('放弃 / 取消'));
    await tester.pumpAndSettle();
    expect(find.text('取消任务？'), findsOneWidget);
    expect(
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
      true,
    );
    expect(s.pending.length, 1);
    await tester.tap(find.text('返回'));
    await tester.pumpAndSettle();
    expect(s.pending.length, 1);
    await tester.tap(find.byTooltip('任务操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('放弃 / 取消'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认取消'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(
      s.pending.length,
      1,
    ); // Visible strike animation precedes state removal.
    await tester.pumpAndSettle();
    expect(s.pending, isEmpty);
    expect(s.tasks.single.status, 'cancelled');
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(s.pending.length, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('取消不保留记录会彻底删除任务，重载也不出现', (tester) async {
    final s = await setup(tester);
    await tester.tap(find.byTooltip('任务操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('放弃 / 取消'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保留该任务记录'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('彻底删除'));
    await tester.pumpAndSettle();
    expect(s.tasks, isEmpty);
    await s.persist();
    final loaded = TaskStore();
    await loaded.load();
    expect(loaded.tasks, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('首次有任务才展示右滑教程，关闭后持久化且不重复显示', (tester) async {
    final s = await setup(tester, seen: false);
    expect(find.text('向右滑到底，完成一件事'), findsOneWidget);
    expect(find.text('试着向右滑'), findsNothing);
    expect(find.textContaining('卡片右侧的勾选按钮'), findsNothing);
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    expect(s.settings.swipeTutorialSeen, true);
    await s.persist();
    final loaded = TaskStore();
    await loaded.load();
    expect(loaded.settings.swipeTutorialSeen, true);
    await tester.pumpWidget(JideApp(key: const Key('relaunch'), store: loaded));
    await tester.pumpAndSettle();
    expect(find.text('向右滑到底，完成一件事'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  test('彻底删除周期实例不再从该实例生成，恢复快照可撤销删除', () async {
    final s = TaskStore();
    await s.load();
    final task = Task(
      title: '误记',
      repeat: '每天',
      due: DateTime(2026),
      nextOccurrence: DateTime(2026, 1, 2),
    );
    s.saveTask(task);
    final snapshot = task.clone();
    s.deleteTask(task);
    s.tickRecurrences(DateTime(2026, 2));
    expect(s.tasks, isEmpty);
    s.restoreSnapshot(snapshot);
    expect(s.tasks.single.id, snapshot.id);
    await s.persist();
  });
}
