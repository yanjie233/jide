import 'domain.dart';

class ReminderPlanItem {
  final int id;
  final String taskId;
  final DateTime at;
  final String title;
  final String body;
  final int priority;
  const ReminderPlanItem({
    required this.id,
    required this.taskId,
    required this.at,
    required this.title,
    required this.body,
    required this.priority,
  });
}

int notificationId(String taskId, int sequence) {
  var hash = 0x811c9dc5;
  for (final unit in taskId.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
  }
  final base = hash % 1000000;
  return (base * 64 + sequence) & 0x7fffffff;
}

DateTime _quietEnd(DateTime value, Settings settings) {
  final minute = value.hour * 60 + value.minute;
  if (!settings.quiet) return value;
  if (settings.quietStart == settings.quietEnd) {
    return DateTime(
      value.year,
      value.month,
      value.day + 1,
      settings.quietEnd ~/ 60,
      settings.quietEnd % 60,
    );
  }
  final inQuiet = settings.quietStart > settings.quietEnd
      ? minute >= settings.quietStart || minute < settings.quietEnd
      : minute >= settings.quietStart && minute < settings.quietEnd;
  if (!inQuiet) return value;
  final overnight =
      settings.quietStart > settings.quietEnd && minute >= settings.quietStart;
  final day = overnight ? value.day + 1 : value.day;
  return DateTime(
    value.year,
    value.month,
    day,
    settings.quietEnd ~/ 60,
    settings.quietEnd % 60,
  );
}

List<ReminderPlanItem> buildReminderPlan(
  List<Task> tasks,
  Settings settings, {
  DateTime? now,
  int maxPending = 60,
}) {
  now ??= DateTime.now();
  final result = <ReminderPlanItem>[];
  final ordered =
      tasks
          .where(
            (task) =>
                task.pending &&
                !task.fused &&
                task.due != null &&
                task.nextReminder != null,
          )
          .toList()
        ..sort((a, b) => a.nextReminder!.compareTo(b.nextReminder!));
  for (final task in ordered) {
    final interval = task.effectiveInterval(settings);
    final maxReminders = settings.limits[task.priority].clamp(1, 100);
    var at = task.nextReminder!;
    var sequence = 0;
    while (result.length < maxPending && sequence <= maxReminders) {
      at = _quietEnd(at, settings);
      if (!at.isAfter(now)) at = now.add(const Duration(seconds: 5));
      result.add(
        ReminderPlanItem(
          id: notificationId(task.id, sequence),
          taskId: task.id,
          at: at,
          title: task.title,
          body: sequence == 0 ? '任务时间到了' : '还没完成，记得处理',
          priority: task.priority,
        ),
      );
      sequence++;
      at = at.add(Duration(minutes: interval));
      if (settings.isQuiet(at)) at = _quietEnd(at, settings);
    }
    if (result.length >= maxPending) break;
  }
  result.sort((a, b) => a.at.compareTo(b.at));
  return result;
}
