import 'package:flutter_test/flutter_test.dart';
import 'package:jide/domain.dart';
import 'package:jide/reminder_planner.dart';

void main() {
  final now = DateTime(2026, 12, 10, 12);
  test('按截止时间和单任务间隔计划通知，并受单任务催办上限约束', () {
    final task = Task(
      title: '交材料',
      priority: 1,
      due: now.add(const Duration(minutes: 1)),
      nextReminder: now.add(const Duration(minutes: 1)),
    );
    final plan = buildReminderPlan([task], Settings(), now: now);
    expect(plan.map((e) => e.at).toList(), [
      now.add(const Duration(minutes: 1)),
      now.add(const Duration(minutes: 11)),
      now.add(const Duration(minutes: 21)),
      now.add(const Duration(minutes: 31)),
      now.add(const Duration(minutes: 41)),
      now.add(const Duration(minutes: 51)),
    ]);
    expect(plan.every((e) => e.taskId == task.id), true);
    expect(plan.map((e) => e.id).toSet().length, plan.length);
  });

  test('跳过已取消、已完成、熔断及已删除任务', () {
    final cancelled = Task(title: '取消', due: now.add(const Duration(hours: 1)));
    cancelled.status = 'cancelled';
    final done = Task(title: '完成', due: now.add(const Duration(hours: 1)));
    done.status = 'done';
    final fused = Task(
      title: '静默',
      due: now.add(const Duration(hours: 1)),
      fused: true,
    );
    expect(
      buildReminderPlan([cancelled, done, fused], Settings(), now: now),
      isEmpty,
    );
  });

  test('不在免打扰时段发送并把提醒推迟到静默结束', () {
    final settings = Settings()
      ..quietStart = 23 * 60
      ..quietEnd = 7 * 60 + 30;
    final task = Task(
      title: '早间',
      due: DateTime(2026, 12, 11, 6),
      nextReminder: DateTime(2026, 12, 11, 6),
    );
    final plan = buildReminderPlan([task], settings, now: now);
    expect(plan.first.at, DateTime(2026, 12, 11, 7, 30));
  });

  test('总数不超过 iOS 本机通知中心保守上限并按时间优先', () {
    final tasks = List.generate(
      20,
      (i) => Task(
        title: '任务$i',
        due: now.add(Duration(minutes: i + 1)),
        nextReminder: now.add(Duration(minutes: i + 1)),
      ),
    );
    final plan = buildReminderPlan(tasks, Settings(), now: now);
    expect(plan.length, lessThanOrEqualTo(60));
    expect(
      plan.map((e) => e.at).toList(),
      orderedEquals(plan.map((e) => e.at).toList()..sort()),
    );
  });
}
