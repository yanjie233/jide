import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'device_platform.dart';
import 'domain.dart' show uid;

// One transactional store is shared by the UI engine and WorkManager engine.
class StateRepository {
  final DatabaseFactory? factory;
  final String? path;
  StateRepository({this.factory, this.path});
  Database? _database;
  bool get supported => factory != null || isAndroidDevice;

  Future<Database> _db() async {
    if (_database != null) return _database!;
    final provider = factory ?? databaseFactory;
    return _database = await provider.openDatabase(
      path ?? '${await provider.getDatabasesPath()}/jide-state.db',
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE state(id INTEGER PRIMARY KEY, value TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE ai_jobs(job_id TEXT PRIMARY KEY, value TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE leases(name TEXT PRIMARY KEY, owner TEXT NOT NULL, expires INTEGER NOT NULL)',
          );
        },
        onOpen: (db) => db.execute(
          'CREATE TABLE IF NOT EXISTS leases(name TEXT PRIMARY KEY, owner TEXT NOT NULL, expires INTEGER NOT NULL)',
        ),
        onUpgrade: (db, old, _) async {
          if (old < 2) {
            await db.execute(
              'CREATE TABLE IF NOT EXISTS ai_jobs(job_id TEXT PRIMARY KEY, value TEXT NOT NULL)',
            );
          }
        },
      ),
    );
  }

  Future<Map<String, dynamic>?> read() async {
    final rows = await (await _db()).query('state', where: 'id=1');
    return rows.isEmpty ? null : decodeState(rows.single['value'] as String);
  }

  Future<Map<String, dynamic>> save(
    Map<String, dynamic> base,
    Map<String, dynamic> next,
  ) async => (await _db()).transaction((tx) async {
    final rows = await tx.query('state', where: 'id=1');
    final current = rows.isEmpty
        ? <String, dynamic>{}
        : decodeState(rows.single['value'] as String);
    final merged = mergeState(base, next, current);
    await tx.insert('state', {
      'id': 1,
      'value': jsonEncode(merged),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return merged;
  });

  Future<List<Map<String, dynamic>>> readAiJobs() async {
    final rows = await (await _db()).query('ai_jobs');
    return rows.map((row) => decodeState(row['value'] as String)).toList();
  }

  Future<void> putAiJob(Map<String, dynamic> job) async {
    await (await _db()).insert('ai_jobs', {
      'job_id': job['job_id'],
      'value': jsonEncode(job),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> removeAiJob(String id) async {
    await (await _db()).delete('ai_jobs', where: 'job_id=?', whereArgs: [id]);
  }

  // A bounded lease serializes cloud requests across Flutter engines; user edits
  // never wait for network. A killed worker's lease expires automatically.
  Future<bool> acquireLease(String name, String owner) async =>
      (await _db()).transaction((tx) async {
        final now = DateTime.now().millisecondsSinceEpoch;
        final rows = await tx.query(
          'leases',
          where: 'name=? AND expires>?',
          whereArgs: [name, now],
        );
        if (rows.isNotEmpty) return false;
        await tx.insert('leases', {
          'name': name,
          'owner': owner,
          'expires': now + 240000,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        return true;
      });

  Future<void> releaseLease(String name, String owner) async {
    await (await _db()).delete(
      'leases',
      where: 'name=? AND owner=?',
      whereArgs: [name, owner],
    );
  }
}

Map<String, dynamic> decodeState(String raw) =>
    Map<String, dynamic>.from(jsonDecode(raw) as Map);
bool sameState(Object? a, Object? b) => jsonEncode(a) == jsonEncode(b);
Map<String, dynamic> _map(Object? value) =>
    Map<String, dynamic>.from(value as Map? ?? {});

Map<String, dynamic> _mergeMap(
  Map<String, dynamic> base,
  Map<String, dynamic> next,
  Map<String, dynamic> current,
) {
  final result = {...current};
  for (final key in {...base.keys, ...next.keys}) {
    if (sameState(base[key], next[key])) continue;
    if (!next.containsKey(key)) {
      result.remove(key);
    } else if (base[key] is Map && next[key] is Map) {
      result[key] = _mergeMap(
        _map(base[key]),
        _map(next[key]),
        _map(current[key]),
      );
    } else {
      result[key] = next[key];
    }
  }
  return result;
}

Map<String, dynamic> mergeState(
  Map<String, dynamic> base,
  Map<String, dynamic> next,
  Map<String, dynamic> current,
) {
  final merged = _mergeMap(base, next, current);
  Map<String, dynamic> byId(Object? tasks) => {
    for (final task in tasks as List? ?? [])
      (task as Map)['id'] as String: task,
  };
  final before = byId(base['tasks']),
      after = byId(next['tasks']),
      latest = byId(current['tasks']);
  for (final id in {...before.keys, ...after.keys}) {
    if (sameState(before[id], after[id])) continue;
    final events = (after[id] as Map?)?['events'] as List? ?? [];
    final isAiUpdate =
        events.isNotEmpty && (events.last as Map)['type'] == 'AI 识别完成';
    final concurrentlyChanged =
        before.containsKey(id) &&
        !sameState(before[id], latest[id]) &&
        !sameState(after[id], latest[id]);
    if (concurrentlyChanged && (isAiUpdate || !latest.containsKey(id))) {
      continue;
    }
    if (concurrentlyChanged && latest[id] != null) {
      // Retain the competing edit instead of discarding it across engines.
      final copyId = uid();
      latest[copyId] = {
        ..._map(latest[id]),
        'id': copyId,
        'seriesId': copyId,
        'title': '${(latest[id] as Map)['title']}（冲突副本）',
        'repeat': '不重复',
        'nextOccurrence': null,
      };
    }
    if (after.containsKey(id)) {
      latest[id] = after[id];
    } else {
      latest.remove(id);
    }
  }
  merged['tasks'] = latest.values.toList();
  final meta = _map(merged['syncMeta']);
  final remoteMeta = _map(current['syncMeta']);
  final remoteCursor = (remoteMeta['cursor'] as num?)?.toInt() ?? 0;
  if (remoteCursor > (meta['cursor'] as num? ?? 0)) {
    // Revisions and cursor belong to the same acknowledged response.
    meta['cursor'] = remoteCursor;
    meta['records'] = remoteMeta['records'];
    meta['lastSync'] = remoteMeta['lastSync'];
  }
  merged['syncMeta'] = meta;
  final oldLogs = (base['logs'] as List? ?? []).cast<String>();
  final newLogs = (next['logs'] as List? ?? []).cast<String>();
  merged['logs'] = [
    ...newLogs.where((e) => !oldLogs.contains(e)),
    ...(current['logs'] as List? ?? []),
  ].take(150).toList();
  return merged;
}
