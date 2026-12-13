import 'dart:convert';

import 'ai_parser.dart';
import 'domain.dart';
import 'sync_engine.dart';

String taskFingerprint(Task task) => canonicalJson(task.toJson());

bool applyAiJobResult(
  TaskStore store,
  String taskId,
  String expected,
  Map<String, dynamic> data,
) {
  final parsed = AIResult.fromJson(data);
  final index = store.tasks.indexWhere((t) => t.id == taskId);
  if (index < 0) return false;
  final task = store.tasks[index];
  if (!task.pending || taskFingerprint(task) != expected) return false;
  task
    ..title = parsed.task.title
    ..priority = parsed.task.priority
    ..due = parsed.task.due
    ..nextReminder = parsed.task.due
    ..anchor = parsed.task.anchor
    ..note = parsed.note
    ..repeat = parsed.task.repeat
    ..fused = false;
  task.nextOccurrence = task.repeat != '不重复' && task.due != null
      ? following(task.due!, task.repeat, task.customDays)
      : null;
  task.event('AI 识别完成', detail: '云端异步识别');
  store.log('AI 已更新 ${task.title}');
  return true;
}

String widgetTaskPayload(TaskStore store) => jsonEncode({
  'pending': store.pending.length,
  'tasks': store.pending
      .take(3)
      .map(
        (task) => {
          'id': task.id,
          'title': task.title,
          'priority': task.priority,
          'due': dateText(task.due),
        },
      )
      .toList(),
  'updated': DateTime.now().toIso8601String(),
});

String localTimeIso(DateTime now) {
  if (now.isUtc) return now.toIso8601String();
  final minutes = now.timeZoneOffset.inMinutes.abs();
  return '${now.toIso8601String()}${now.timeZoneOffset.isNegative ? '-' : '+'}${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';
}
