import 'dart:convert';

import 'domain.dart';

String canonicalJson(Object? value) {
  Object? sorted(Object? item) {
    if (item is Map) {
      final keys = item.keys.cast<String>().toList()..sort();
      return {for (final key in keys) key: sorted(item[key])};
    }
    if (item is List) return item.map(sorted).toList();
    return item;
  }

  return jsonEncode(sorted(value));
}

class SyncEngine {
  final TaskStore store;
  SyncEngine(this.store);
  Map<String, dynamic> get records =>
      Map<String, dynamic>.from(store.syncMeta['records'] as Map? ?? {});

  Map<String, dynamic> prepare() {
    final known = records;
    final local = {
      for (final t in store.tasks) t.id: canonicalJson(t.toJson()),
    };
    final changes = <Map<String, dynamic>>[];
    for (final task in store.tasks) {
      final previous = known[task.id] as Map?;
      if (previous == null ||
          previous['fingerprint'] != local[task.id] ||
          previous['deleted'] == true) {
        changes.add({
          'id': task.id,
          'base_rev': previous?['rev'] ?? 0,
          'deleted': false,
          'data': task.toJson(),
        });
      }
    }
    for (final entry in known.entries) {
      if (!local.containsKey(entry.key) &&
          (entry.value as Map)['deleted'] != true) {
        changes.add({
          'id': entry.key,
          'base_rev': (entry.value as Map)['rev'],
          'deleted': true,
          'data': null,
        });
      }
    }
    return {
      'cursor': store.syncMeta['cursor'] ?? 0,
      'changes': changes,
      '_local': local,
    };
  }

  Future<int> accept(Map<String, dynamic> response, Map<String, dynamic> sent) {
    final cursor = response['cursor'];
    if (cursor is! int ||
        cursor < (sent['cursor'] as int) ||
        response['items'] is! List ||
        response['conflicts'] is! List) {
      throw const FormatException('云端同步响应格式无效');
    }
    final parsed = <Map<String, dynamic>>[];
    final ids = <String>{};
    try {
      for (final raw in response['items'] as List) {
        final row = Map<String, dynamic>.from(raw as Map);
        if (row['id'] is! String ||
            row['rev'] is! int ||
            row['rev'] < 1 ||
            row['rev'] > cursor ||
            row['deleted'] is! bool ||
            !ids.add(row['id'])) {
          throw const FormatException('云端任务版本无效');
        }
        Task? task;
        if (row['deleted'] != true) {
          task = Task.fromJson(Map<String, dynamic>.from(row['data'] as Map));
          if (task.id != row['id'] ||
              task.title.trim().isEmpty ||
              !const ['pending', 'done', 'cancelled'].contains(task.status)) {
            throw const FormatException('云端任务内容无效');
          }
        }
        parsed.add({...row, '_task': task});
      }
    } catch (_) {
      throw const FormatException('云端任务格式无效，已保留本地数据');
    }
    final known = records;
    final local = {for (final t in store.tasks) t.id: t};
    final atSend = Map<String, dynamic>.from(sent['_local'] as Map);
    final dirty = {
      for (final c in sent['changes'] as List) (c as Map)['id'] as String,
    };
    final conflictIds = (response['conflicts'] as List).cast<String>().toSet();
    var copies = 0;
    for (final row in parsed) {
      final id = row['id'] as String;
      final remote = row['_task'] as Task?;
      final current = local[id];
      final currentPrint = current == null
          ? null
          : canonicalJson(current.toJson());
      final remotePrint = remote == null
          ? null
          : canonicalJson(remote.toJson());
      final changedWhileWaiting = currentPrint != atSend[id];
      // A clean poll has no uploaded change for the server to reject. Detect
      // both branches changing locally so a newer remote revision is not
      // silently acknowledged as the base for overwriting it next time.
      final concurrentPollEdit =
          changedWhileWaiting &&
          !dirty.contains(id) &&
          remotePrint != atSend[id];
      final conflict = conflictIds.contains(id) || concurrentPollEdit;
      if (conflict && current != null && currentPrint != remotePrint) {
        final copy = Task.fromJson({
          ...current.toJson(),
          'id': uid(),
          'seriesId': uid(),
          'title': '${current.title}（冲突副本）',
          'repeat': '不重复',
          'nextOccurrence': null,
        });
        copy.event('同步冲突', detail: '保留本机内容；原任务采用云端版本');
        local[copy.id] = copy;
        copies++;
      }
      if (conflict || !changedWhileWaiting) {
        if (remote == null) {
          local.remove(id);
        } else {
          local[id] = currentPrint == remotePrint && current != null
              ? current
              : remote;
        }
      }
      known[id] = {
        'rev': row['rev'],
        'deleted': row['deleted'],
        'fingerprint': remotePrint,
      };
    }
    store.tasks = local.values.toList();
    store.syncMeta = {
      ...store.syncMeta,
      'cursor': cursor,
      'records': known,
      'lastSync': DateTime.now().toIso8601String(),
    };
    if (copies > 0) store.log('同步合并：已保留 $copies 个冲突副本');
    return store.persist().then((_) => copies);
  }
}
