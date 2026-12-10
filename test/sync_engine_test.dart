import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jide/domain.dart';
import 'package:jide/sync_engine.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('同步后不重复上传，完成、删除、撤销都会成为后续变更', () async {
    final s = TaskStore();
    await s.load();
    final task = s.addQuick('取快递');
    final engine = SyncEngine(s);
    final sent = engine.prepare();
    expect((sent['changes'] as List).length, 1);
    await engine.accept({
      'cursor': 1,
      'conflicts': [],
      'items': [
        {'id': task.id, 'rev': 1, 'deleted': false, 'data': task.toJson()},
      ],
    }, sent);
    expect(engine.prepare()['changes'], isEmpty);
    s.settle(task, 'done');
    expect(
      ((engine.prepare()['changes'] as List).single as Map)['base_rev'],
      1,
    );
    final done = engine.prepare();
    await engine.accept({
      'cursor': 2,
      'conflicts': [],
      'items': [
        {'id': task.id, 'rev': 2, 'deleted': false, 'data': task.toJson()},
      ],
    }, done);
    final snapshot = s.tasks.single.clone();
    s.deleteTask(s.tasks.single);
    final deletion = engine.prepare();
    expect(((deletion['changes'] as List).single as Map)['deleted'], true);
    await engine.accept({
      'cursor': 3,
      'conflicts': [],
      'items': [
        {'id': task.id, 'rev': 3, 'deleted': true, 'data': null},
      ],
    }, deletion);
    expect(engine.prepare()['changes'], isEmpty);
    s.restoreSnapshot(snapshot);
    final restored = (engine.prepare()['changes'] as List).single as Map;
    expect(restored['base_rev'], 3);
    expect(restored['deleted'], false);
    await s.persist();
    final loaded = TaskStore();
    await loaded.load();
    expect(loaded.syncMeta['cursor'], 3);
  });

  test('网络请求期间的本地编辑保留，并在下一轮上传', () async {
    final s = TaskStore();
    await s.load();
    final task = s.addQuick('原始任务');
    final engine = SyncEngine(s);
    final sent = engine.prepare();
    final serverCopy = task.toJson();
    task.title = '请求时再次编辑';
    task.event('编辑');
    await engine.accept({
      'cursor': 1,
      'conflicts': [],
      'items': [
        {'id': task.id, 'rev': 1, 'deleted': false, 'data': serverCopy},
      ],
    }, sent);
    expect(s.tasks.single.title, '请求时再次编辑');
    expect((engine.prepare()['changes'] as List).length, 1);
  });

  test('同步冲突期间继续编辑也保留云端与本地两个版本', () async {
    final s = TaskStore();
    await s.load();
    final task = s.addQuick('最初本地编辑');
    final engine = SyncEngine(s);
    final sent = engine.prepare();
    final remote = task.toJson()..['title'] = '另一台设备版本';
    task.title = '请求期间继续编辑';
    task.event('编辑');
    await engine.accept({
      'cursor': 2,
      'conflicts': [task.id],
      'items': [
        {'id': task.id, 'rev': 2, 'deleted': false, 'data': remote},
      ],
    }, sent);
    expect(s.tasks.any((t) => t.title == '另一台设备版本'), true);
    expect(
      s.tasks.any((t) => t.title.contains('请求期间继续编辑') && t.id != task.id),
      true,
    );
    final upload = (engine.prepare()['changes'] as List).cast<Map>();
    expect(upload.any((c) => c['id'] == task.id), false);
  });

  test('云端冲突保留服务器版本并生成本地副本，无效响应不部分写入', () async {
    final s = TaskStore();
    await s.load();
    final task = s.addQuick('本地编辑');
    final engine = SyncEngine(s);
    final sent = engine.prepare();
    final remote = task.toJson()..['title'] = '另一台手机编辑';
    final conflicts = await engine.accept({
      'cursor': 2,
      'conflicts': [task.id],
      'items': [
        {'id': task.id, 'rev': 2, 'deleted': false, 'data': remote},
      ],
    }, sent);
    expect(conflicts, 1);
    expect(s.tasks.any((t) => t.title == '另一台手机编辑'), true);
    expect(
      s.tasks.any((t) => t.title.contains('本地编辑') && t.id != task.id),
      true,
    );
    final before = s.tasks.map((t) => t.toJson()).toList();
    expect(
      () => engine.accept({
        'cursor': 3,
        'conflicts': [],
        'items': [
          {
            'id': task.id,
            'rev': 3,
            'deleted': false,
            'data': {'id': task.id, 'title': ''},
          },
        ],
      }, engine.prepare()),
      throwsFormatException,
    );
    expect(s.tasks.map((t) => t.toJson()).toList(), before);
  });
}
