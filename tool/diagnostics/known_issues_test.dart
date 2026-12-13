// Diagnostic test outside test/: mocks platform storage and prints observed values.
// ignore_for_file: invalid_use_of_visible_for_testing_member, avoid_print

// Explicit diagnostics for the 0.2.5 handoff plus the H002 fix regression.
// H001/H003/H004 still assert observed defects; H002 now asserts corrected behavior.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:jide/cloud_controller.dart';
import 'package:jide/domain.dart';
import 'package:jide/reminder_planner.dart';
import 'package:jide/state_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MemoryRepository extends StateRepository {
  Map<String, dynamic>? data;
  @override
  bool get supported => true;
  @override
  Future<Map<String, dynamic>?> read() async =>
      data == null ? null : decodeState(jsonEncode(data));
  @override
  Future<Map<String, dynamic>> save(
    Map<String, dynamic> base,
    Map<String, dynamic> next,
  ) async {
    data = decodeState(jsonEncode(mergeState(base, next, data ?? {})));
    return decodeState(jsonEncode(data));
  }
}

class DiagnosticVault implements SecretVault {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('JIDE-H001 observe cursor restored after explicit sync reset', () {
    final base = <String, dynamic>{
      'tasks': [],
      'settings': {'server': 'https://old.example'},
      'syncMeta': {
        'cursor': 17,
        'records': {
          'old': {'rev': 17},
        },
        'lastSync': 'before',
      },
    };
    final result = mergeState(base, {
      ...base,
      'settings': {'server': 'https://new.example'},
      'syncMeta': <String, dynamic>{},
    }, base);
    expect(result['syncMeta']['cursor'], 17);
    print(
      jsonEncode({
        'issue': 'JIDE-H001',
        'expected_after_reset': {},
        'observed_after_reset': result['syncMeta'],
      }),
    );
  });

  test(
    'JIDE-H002 fixed empty polling leaves the reminder plan untouched',
    () async {
      final store = TaskStore();
      await store.load();
      store.settings.server = 'https://diagnostic.example';
      store.settings.autoSync = false;
      final vault = DiagnosticVault();
      vault.values['cloud'] = jsonEncode({
        'server': store.settings.server,
        'token': 'synthetic-diagnostic-token-unused-network',
      });
      final cloud = CloudController(store, vault: vault);
      await cloud.initialize(startTimers: false);
      cloud.status = CloudStatus.synced;
      var callbacks = 0;
      cloud.addListener(() {
        if (cloud.status == CloudStatus.synced) callbacks++;
      });
      for (var i = 0; i < 3; i++) {
        await cloud.pollAiJobs();
      }
      expect(callbacks, 0);
      final start = DateTime(2026, 12, 13, 10);
      final task = Task(
        title: 'synthetic overdue',
        due: start.subtract(const Duration(minutes: 1)),
        nextReminder: start.subtract(const Duration(minutes: 1)),
      );
      final settings = Settings()..quiet = false;
      final offsets = [
        for (final seconds in [0, 2, 4])
          buildReminderPlan(
            [task],
            settings,
            now: start.add(Duration(seconds: seconds)),
          ).first.at.difference(start).inSeconds,
      ];
      expect(offsets, [5, 7, 9]);
      print(
        jsonEncode({
          'issue': 'JIDE-H002',
          'empty_polls': 3,
          'synced_callbacks': callbacks,
          'hypothetical_rebuild_offsets_seconds': offsets,
          'fix_verified_empty_poll_does_not_request_rebuild': callbacks == 0,
          'device_notification_observed': false,
        }),
      );
      cloud.dispose();
      await store.flush();
      store.dispose();
    },
  );

  test(
    'JIDE-H003 observe stale task action not applied to current task',
    () async {
      final repository = MemoryRepository();
      final ui = TaskStore(repository: repository);
      await ui.load();
      final captured = ui.addQuick('synthetic before');
      await ui.flush();
      final worker = TaskStore(repository: repository);
      await worker.load();
      worker.tasks.single.title = 'synthetic background edit';
      await worker.persist();
      await ui.reload();
      expect(identical(captured, ui.tasks.single), isFalse);
      ui.settle(captured, 'done');
      await ui.flush();
      expect(captured.status, 'done');
      expect(ui.tasks.single.status, 'pending');
      expect((await repository.read())!['tasks'].single['status'], 'pending');
      print(
        jsonEncode({
          'issue': 'JIDE-H003',
          'stale_object': captured.status,
          'current_object': ui.tasks.single.status,
          'persisted': 'pending',
        }),
      );
      worker.dispose();
      ui.dispose();
    },
  );

  test('JIDE-H004 observe deleted task log reintroduced by merge', () {
    const oldLog = '2026-12-13T10:00:00  已保存 synthetic deleted task';
    final base = <String, dynamic>{
      'tasks': [
        {'id': 'synthetic', 'title': 'synthetic deleted task'},
      ],
      'logs': [oldLog],
    };
    final merged = mergeState(base, {
      'tasks': <Map<String, dynamic>>[],
      'logs': ['2026-12-13T11:00:00  已删除一条任务记录'],
    }, base);
    expect(merged['tasks'], isEmpty);
    expect(merged['logs'], contains(oldLog));
    print(
      jsonEncode({
        'issue': 'JIDE-H004',
        'task_removed': true,
        'old_task_title_remains_in_logs': true,
      }),
    );
  });
}
