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
  group('快录相对时间', () {
    final now = DateTime(2026, 12, 10, 14, 20, 30);
    for (final entry in {
      '1小时后': 1,
      '3小时后': 3,
      '一个小时后': 1,
      '一小时后': 1,
      '两小时后': 2,
      '两个小时后': 2,
      '2个小时后': 2,
      '十小时后': 10,
      '二十五小时后': 25,
      '一百零二小时后': 102,
    }.entries) {
      test('中文整数${entry.key}', () {
        final parsed = parseQuick('${entry.key} 提醒我 买早餐', now: now);
        expect(parsed.due, now.add(Duration(hours: entry.value)));
        expect(parsed.title, '买早餐');
      });
    }
    for (final entry in {
      '半小时后': 30,
      '半个小时后': 30,
      '一个半小时后': 90,
      '一小时半后': 90,
      '两个半小时后': 150,
      '两小时半后': 150,
      '1个半小时后': 90,
    }.entries) {
      test('半小时表达${entry.key}', () {
        final parsed = parseQuick('${entry.key}提醒我买早餐', now: now);
        expect(parsed.due, now.add(Duration(minutes: entry.value)));
        expect(parsed.title, '买早餐');
      });
    }
    for (final entry in {
      '1.5小时后': 90,
      '0.5小时后': 30,
      '1.25小时后': 75,
      '1.5分钟后': 1.5,
      '零点五小时后': 30,
    }.entries) {
      test('小数表达${entry.key}', () {
        final parsed = parseQuick('${entry.key}提醒我吃药', now: now);
        expect(
          parsed.due,
          now.add(Duration(milliseconds: (entry.value * 60000).round())),
        );
        expect(parsed.title, '吃药');
      });
    }
    for (final entry in {
      '十五分钟后': const Duration(minutes: 15),
      '两分钟后': const Duration(minutes: 2),
      '半分钟后': const Duration(seconds: 30),
      '一天后': const Duration(days: 1),
      '两天后': const Duration(days: 2),
      '3天后': const Duration(days: 3),
      '半天后': const Duration(hours: 12),
      '一天半后': const Duration(hours: 36),
      '1.5天后': const Duration(hours: 36),
      '一个钟头后': const Duration(hours: 1),
      '两钟头后': const Duration(hours: 2),
      '半个钟头后': const Duration(minutes: 30),
      '一个半钟头后': const Duration(minutes: 90),
    }.entries) {
      test('常用单位${entry.key}', () {
        final parsed = parseQuick('${entry.key}帮我通知客户', now: now);
        expect(parsed.due, now.add(entry.value));
        expect(parsed.title, '通知客户');
      });
    }
    for (final entry in {
      '1小时30分钟后': const Duration(minutes: 90),
      '一小时三十分钟后': const Duration(minutes: 90),
      '一个小时零五分钟后': const Duration(minutes: 65),
      '一个小时又十五分钟后': const Duration(minutes: 75),
      '一小时和三十分钟后': const Duration(minutes: 90),
      '一天两小时三十分钟后': const Duration(days: 1, hours: 2, minutes: 30),
      '2天 3小时 15分钟 后': const Duration(days: 2, hours: 3, minutes: 15),
      '半天两个半钟头后': const Duration(hours: 14, minutes: 30),
      '1.5小时15分钟后': const Duration(minutes: 105),
    }.entries) {
      test('组合时间${entry.key}', () {
        final parsed = parseQuick('${entry.key}到时候提醒我买早餐', now: now);
        expect(parsed.due, now.add(entry.value));
        expect(parsed.title, '买早餐');
      });
    }
  });
  group('快录正文与相对时间边界', () {
    final now = DateTime(2026, 12, 10, 14, 20, 30);
    for (final entry in {
      '通知小周1小时后开会': '通知小周开会',
      '和小周1小时后吃饭': '和小周吃饭',
      '通知小日1小时后开会': '通知小日开会',
      '通知小和1小时后开会': '通知小和开会',
      '周日1小时后开会': '开会',
    }.entries) {
      test('正文不阻断相对时间${entry.key}', () {
        final parsed = parseQuick(entry.key, now: now);
        expect(parsed.due, now.add(const Duration(hours: 1)));
        expect(parsed.title, entry.value);
      });
    }
  });
  group('快录未识别时间保留', () {
    final now = DateTime(2026, 12, 10, 14, 20, 30);
    for (final time in [
      '几小时后',
      '一两小时后',
      '两三小时后',
      '十几分钟后',
      '负一小时后',
      '-1小时后',
      '1..5小时后',
      '1.小时后',
      '一亿小时后',
      '零小时后',
      '100001小时后',
      '一周后',
      '一个月后',
      '1个月2小时后',
      '半小时半后',
    ]) {
      test('保留完整未识别片段$time', () {
        final text =
            '${time}买早餐'; // ignore: unnecessary_brace_in_string_interps
        final parsed = parseQuick(text, now: now);
        expect(parsed.due, isNull);
        expect(parsed.title, text);
      });
    }
  });
  group('快录标题清理', () {
    final now = DateTime(2026, 12, 10, 14, 20, 30);
    for (final phrase in ['提醒我', '记得', '帮我', '到时候提醒我', '帮我提醒我']) {
      test('清理开头$phrase并保留任务', () {
        final parsed = parseQuick('1小时后 $phrase 买早餐', now: now);
        expect(parsed.due, now.add(const Duration(hours: 1)));
        expect(parsed.title, '买早餐');
      });
    }
    for (final text in [
      '提醒我一个小时后买早餐',
      '帮我：一个小时后，提醒我，买早餐',
      '买早餐，一个小时后提醒我',
      '买早餐 一个小时后 到时候提醒我',
    ]) {
      test('清理与成功时间相连的提醒语$text', () {
        final parsed = parseQuick(text, now: now);
        expect(parsed.due, now.add(const Duration(hours: 1)));
        expect(parsed.title, '买早餐');
      });
    }
    test('清理句尾提醒语仍保留正文中的提醒我', () {
      final parsed = parseQuick('研究提醒我功能，一个小时后提醒我', now: now);
      expect(parsed.title, '研究提醒我功能');
    });
    for (final text in ['通知客户', '研究提醒我功能', '设计帮我按钮', '学习记得用法']) {
      test('保留核心任务$text', () {
        expect(parseQuick(text, now: now).title, text);
        expect(parseQuick('1小时后$text', now: now).title, text);
      });
    }
  });
  group('快录日期重复回归', () {
    final now = DateTime(2026, 12, 10, 14, 20, 30);
    for (final entry in {
      '明天下午3点提醒我拿快递': DateTime(2026, 12, 11, 15),
      '星期六上午9点帮我拿快递': DateTime(2026, 12, 12, 9),
      '下周一上午9点记得拿快递': DateTime(2026, 12, 14, 9),
      '拿快递，明天下午3点提醒我': DateTime(2026, 12, 11, 15),
      '拿快递，星期六上午9点到时候提醒我': DateTime(2026, 12, 12, 9),
    }.entries) {
      test('日期清理${entry.key}', () {
        final parsed = parseQuick(entry.key, now: now);
        expect(parsed.due, entry.value);
        expect(parsed.title, '拿快递');
      });
    }
    for (final entry in {
      '每天': '每天',
      '每个工作日': '工作日',
      '每周': '每周',
      '每月': '每月',
    }.entries) {
      test('保留重复规则${entry.key}', () {
        final parsed = parseQuick('${entry.key}上午9点提醒我吃药', now: now);
        expect(parsed.repeat, entry.value);
        expect(parsed.due, DateTime(2026, 12, 11, 9));
        expect(parsed.title, '吃药');
      });
    }
  });
  test('清理标题仍保存完整原始输入供后续AI使用', () async {
    final store = TaskStore();
    await store.load();
    const source = '一个小时后 提醒我 买早餐';
    final task = store.addParsed(
      source,
      parseQuick(source, now: DateTime(2026, 12, 10, 14)),
    );
    expect(task.title, '买早餐');
    expect(task.original, source);
    expect(task.due, DateTime(2026, 12, 10, 15));
    await store.persist();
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
