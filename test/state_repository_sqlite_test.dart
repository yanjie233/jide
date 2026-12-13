import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jide/async_ai_jobs.dart';
import 'package:jide/domain.dart';
import 'package:jide/state_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late String path;
  late Directory directory;
  setUpAll(sqfliteFfiInit);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    directory = await Directory.systemTemp.createTemp('jide-store-test-');
    path = '${directory.path}/state.db';
  });
  tearDown(() async {
    await databaseFactoryFfi.deleteDatabase(path);
    await directory.delete(recursive: true);
  });
  TaskStore store() => TaskStore(
    repository: StateRepository(factory: databaseFactoryFfi, path: path),
  );

  test(
    'two engines save independent edits and durable jobs without dropping data',
    () async {
      final ui = store();
      await ui.load();
      final first = ui.addQuick('local task');
      final second = ui.addQuick('remote task');
      await ui.flush();
      final worker = store();
      await worker.load();
      ui.tasks.singleWhere((t) => t.id == first.id).title = 'user edited';
      await ui.persist();
      worker.tasks.singleWhere((t) => t.id == second.id).title =
          'background edit';
      await worker.persist();
      await worker.putAiJob({'job_id': 'job1', 'task_id': first.id});
      await ui.putAiJob({'job_id': 'job2', 'task_id': second.id});
      await ui.reload();
      expect(
        ui.tasks.map((t) => t.title),
        containsAll(['user edited', 'background edit']),
      );
      expect(await ui.readAiJobs(), hasLength(2));
      await worker.removeAiJob('job1');
      expect((await ui.readAiJobs()).single['job_id'], 'job2');
      expect(ui.storageError, isNull);
    },
  );

  test('transaction rejects AI result when user deleted original in another engine', () async {
    final ui = store();
    await ui.load();
    final task = ui.addQuick('before');
    await ui.flush();
    final worker = store();
    await worker.load();
    final fingerprint = taskFingerprint(worker.tasks.single);
    ui.deleteTask(ui.tasks.single);
    await ui.flush();
    expect(
      applyAiJobResult(worker, task.id, fingerprint, {
        'title': 'after',
        'priority': 1,
        'due': null,
        'anchor': '',
        'note': '',
        'repeat': '不重复',
      }),
      isTrue,
    );
    await worker.persist();
    await ui.reload();
    expect(worker.tasks, isEmpty);
    expect(ui.tasks, isEmpty);
    final fresh = store();
    await fresh.load();
    expect(fresh.tasks, isEmpty);
  });

  test(
    'rapid UI writes retain the latest task state through transaction merging',
    () async {
      final ui = store();
      await ui.load();
      final task = ui.addQuick('before');
      for (var i = 0; i < 10; i++) {
        task.title = 'edit $i';
        ui.persist();
      }
      await ui.flush();
      final fresh = store();
      await fresh.load();
      expect(fresh.tasks.single.title, 'edit 9');
      expect(ui.tasks.single.title, 'edit 9');
      expect(ui.storageError, isNull);
    },
  );

  test(
    'network lease is exclusive across engines and released only by owner',
    () async {
      final first = store().repository;
      final second = store().repository;
      expect(await first.acquireLease('sync', 'owner1'), isTrue);
      expect(await second.acquireLease('sync', 'owner2'), isFalse);
      await second.releaseLease('sync', 'owner2');
      expect(await second.acquireLease('sync', 'owner2'), isFalse);
      await first.releaseLease('sync', 'owner1');
      expect(await second.acquireLease('sync', 'owner2'), isTrue);
    },
  );
}
