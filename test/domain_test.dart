import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jide/domain.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('中文时间、优先级、锚点和无时间输入', () {
    final now = DateTime(2026, 12, 10, 14);
    final p = parseQuick('明天下午3点去南门拿顺丰快递 紧急 #南门顺丰', now: now);
    expect(p.due, DateTime(2026, 12, 11, 15));
    expect(p.priority, 0);
    expect(p.anchor, '南门顺丰');
    expect(p.title, '去南门拿顺丰快递');
    expect(parseQuick('买牛奶', now: now).due, isNull);
    expect(
      parseQuick('30分钟后吃药', now: now).due,
      now.add(const Duration(minutes: 30)),
    );
    expect(parseQuick('下周一上午9点开会', now: now).due, DateTime(2026, 12, 14, 9));
    expect(
      parseQuick('今晚20:30读书', now: now).due,
      DateTime(2026, 12, 10, 20, 30),
    );
    expect(parseQuick('明天拿快递', now: now).due, DateTime(2026, 12, 11, 9));
  });
  test('顺延保留截止、改期更新提醒、保存后重载不丢任务', () async {
    final s = TaskStore();
    await s.load();
    final task = s.addQuick('明天15点取快递 重要');
    final original = task.due;
    s.snooze(task, DateTime(2026, 12, 20, 18));
    expect(task.due, original);
    s.reschedule(task, DateTime(2026, 12, 21, 9));
    expect(s.tasks.single.due, DateTime(2026, 12, 21, 9));
    expect(s.tasks.single.nextReminder, s.tasks.single.due);
    s.settings.vibrations = [3, 2, 1, 0];
    s.settings.tones = [2, 1, 0, 1];
    await s.persist();
    final loaded = TaskStore();
    await loaded.load();
    expect(loaded.tasks.single.title, task.title);
    expect(loaded.tasks.single.due, DateTime(2026, 12, 21, 9));
    expect(loaded.settings.sounds, [6, 4, 2, 2]);
    expect(loaded.settings.vibrations, [3, 2, 1, 0]);
    expect(loaded.settings.tones, [2, 1, 0, 1]);
  });
  test('排序为置顶、优先级、截止；空时间排在同级最后', () {
    final s = TaskStore();
    s.tasks = [
      Task(title: '无时间', priority: 0),
      Task(title: '紧急', priority: 0, due: DateTime(2026)),
      Task(title: '置顶', priority: 3, pinned: true),
    ];
    expect(s.pending.map((t) => t.title), ['置顶', '紧急', '无时间']);
  });
  test('跨午夜静默区间', () {
    final s = Settings();
    expect(s.isQuiet(DateTime(2026, 12, 10, 23)), true);
    expect(s.isQuiet(DateTime(2026, 12, 11, 7, 29)), true);
    expect(s.isQuiet(DateTime(2026, 12, 11, 7, 30)), false);
  });
  test('工作日和月末重复计算', () {
    expect(
      following(DateTime(2026, 12, 11, 9), '工作日', 1),
      DateTime(2026, 12, 14, 9),
    );
    expect(
      following(DateTime(2027, 1, 31, 9), '每月', 1),
      DateTime(2027, 2, 28, 9),
    );
  });
  test('周期生成不堆积历史且重复执行幂等', () async {
    final s = TaskStore();
    await s.load();
    final old = Task(
      title: '每日任务',
      repeat: '每天',
      due: DateTime(2026, 12, 1, 9),
      nextOccurrence: DateTime(2026, 12, 2, 9),
      generateIfPending: true,
    );
    s.tasks.add(old);
    s.tickRecurrences(DateTime(2026, 12, 10, 12));
    expect(s.tasks.length, 2);
    expect(s.tasks.last.due, DateTime(2026, 12, 10, 9));
    s.tickRecurrences(DateTime(2026, 12, 10, 12));
    expect(s.tasks.length, 2);
    await s.persist();
  });
  test('未完成阻止下期，完成后生成，取消后终止重复', () async {
    final s = TaskStore();
    await s.load();
    final t = Task(
      title: '周期',
      repeat: '每天',
      due: DateTime.now().subtract(const Duration(days: 3)),
      nextOccurrence: DateTime.now().subtract(const Duration(days: 2)),
    );
    s.tasks.add(t);
    s.tickRecurrences(DateTime.now());
    expect(s.tasks.length, 1);
    s.settle(t, 'done');
    expect(s.tasks.length, 2);
    final next = s.tasks.last;
    s.settle(next, 'cancelled');
    s.tickRecurrences(DateTime.now().add(const Duration(days: 30)));
    expect(s.tasks.length, 2);
    expect(next.nextOccurrence, isNull);
    await s.persist();
  });
  test('无效备份不会部分修改现有数据', () async {
    final s = TaskStore();
    await s.load();
    s.addQuick('保留任务');
    expect(() => s.importData('{broken'), throwsFormatException);
    expect(s.tasks.single.title, '保留任务');
    final bad = s.tasks.single.toJson();
    bad['customDays'] = 0;
    expect(
      () => s.importData(
        jsonEncode({
          'schema': 1,
          'tasks': [bad],
        }),
      ),
      throwsFormatException,
    );
    expect(s.tasks.single.title, '保留任务');
    await s.persist();
  });
  test('备份重复导入不生成重复任务', () async {
    final s = TaskStore();
    await s.load();
    s.addQuick('买牛奶');
    final raw = s.exportData();
    s.importData(raw);
    s.importData(raw);
    expect(s.tasks.length, 1);
    await s.persist();
  });
}
