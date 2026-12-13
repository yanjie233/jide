import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jide/cloud_controller.dart';
import 'package:jide/domain.dart';
import 'package:jide/cloud_defaults.dart';
import 'package:jide/state_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class Vault extends SecretVault {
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

class FailingRepository extends StateRepository {
  Map<String, dynamic>? data;
  bool fail = false;
  @override
  bool get supported => true;
  @override
  Future<Map<String, dynamic>?> read() async => data;
  @override
  Future<Map<String, dynamic>> save(
    Map<String, dynamic> base,
    Map<String, dynamic> next,
  ) async {
    if (fail) throw const FileSystemException('injected disk failure');
    return data = decodeState(jsonEncode(mergeState(base, next, data ?? {})));
  }
}

void main() {
  setUpAll(sqfliteFfiInit);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final status in [429, 503]) {
    test(
      'HTTP $status preserves the durable AI job for a later successful retry',
      () async {
        final store = TaskStore();
        await store.load();
        store.settings.server = 'https://cloud.example';
        store.settings.autoSync = false;
        final vault = Vault();
        vault.values['cloud'] = jsonEncode({
          'server': store.settings.server,
          'token': 'device-token-for-tests-12345',
        });
        var failing = true;
        String? id;
        final cloud = CloudController(
          store,
          vault: vault,
          clientFactory: () => MockClient((request) async {
            if (failing) return http.Response('{}', status);
            if (request.method == 'POST') {
              id = (jsonDecode(request.body) as Map)['request_id'] as String;
              return http.Response(
                jsonEncode({'job_id': id, 'status': 'queued'}),
                202,
              );
            }
            return http.Response(
              jsonEncode({
                'job_id': id,
                'status': 'completed',
                'result': {
                  'title': 'retried result',
                  'priority': 1,
                  'due': null,
                  'anchor': '',
                  'note': '',
                  'repeat': '不重复',
                },
              }),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
        );
        await cloud.initialize(startTimers: false);
        await cloud.addQuick('original task');
        await cloud.pollAiJobs();
        expect(await store.readAiJobs(), hasLength(1));
        expect(store.tasks.single.title, 'original task');
        failing = false;
        await cloud.pollAiJobs();
        expect(store.tasks.single.title, 'retried result');
        expect(await store.readAiJobs(), isEmpty);
        cloud.dispose();
      },
    );
  }

  test(
    'another engine pairing a new server never reuses a cached old token',
    () async {
      final dir = await Directory.systemTemp.createTemp('jide-credential-');
      final path = '${dir.path}/state.db';
      addTearDown(() async {
        await databaseFactoryFfi.deleteDatabase(path);
        await dir.delete(recursive: true);
      });
      TaskStore makeStore() => TaskStore(
        repository: StateRepository(factory: databaseFactoryFfi, path: path),
      );
      final ui = makeStore();
      await ui.load();
      ui.settings.server = 'https://old.example';
      ui.settings.autoSync = false;
      await ui.persist();
      final vault = Vault();
      vault.values['cloud'] = jsonEncode({
        'server': ui.settings.server,
        'token': 'old-device-token-test-12345',
      });
      final sent = <http.Request>[];
      final worker = makeStore();
      await worker.load();
      final cloud = CloudController(
        worker,
        vault: vault,
        clientFactory: () => MockClient((request) async {
          sent.add(request);
          return http.Response('{"cursor":0,"items":[],"conflicts":[]}', 200);
        }),
      );
      await cloud.initialize(startTimers: false);
      ui.settings.server = 'https://new.example';
      await ui.persist();
      vault.values['cloud'] = jsonEncode({
        'server': ui.settings.server,
        'token': 'new-device-token-test-12345',
      });
      await cloud.pollAiJobs();
      await cloud.sync();
      expect(sent, isNotEmpty);
      for (final request in sent) {
        expect(request.url.host, 'new.example');
        expect(
          request.headers['Authorization'],
          'Bearer new-device-token-test-12345',
        );
      }
      cloud.dispose();
    },
  );

  test(
    'saving again after disk failure retains the previously unsaved task',
    () async {
      final repository = FailingRepository();
      final store = TaskStore(repository: repository);
      await store.load();
      await store.persist();
      repository.fail = true;
      store.addQuick('must survive failed save');
      await store.flush();
      expect(store.storageError, isNotNull);
      repository.fail = false;
      repository.data = decodeState(jsonEncode(repository.data))
        ..['syncMeta'] = {'lastBackgroundPoll': 'other-engine-write'};
      await store.reload();
      expect(store.tasks.single.title, 'must survive failed save');
      expect(store.syncMeta['lastBackgroundPoll'], 'other-engine-write');
      await store.persist();
      expect(store.storageError, isNull);
      expect(
        (repository.data!['tasks'] as List).single['title'],
        'must survive failed save',
      );
      expect(store.tasks.single.title, 'must survive failed save');
    },
  );

  test(
    'jobs from a previous server do not block AI results on the current server',
    () async {
      final store = TaskStore();
      await store.load();
      store.settings.server = 'https://old.example';
      store.settings.autoSync = false;
      final vault = Vault();
      vault.values['cloud'] = jsonEncode({
        'server': store.settings.server,
        'token': 'old-device-token-for-tests-12345',
      });
      final requests = <http.Request>[];
      String? submittedId;
      final cloud = CloudController(
        store,
        vault: vault,
        clientFactory: () => MockClient((request) async {
          requests.add(request);
          if (request.method == 'POST') {
            submittedId =
                (jsonDecode(request.body) as Map)['request_id'] as String;
            return http.Response(
              jsonEncode({'job_id': submittedId, 'status': 'queued'}),
              202,
            );
          }
          return http.Response(
            jsonEncode({
              'job_id': submittedId,
              'status': 'completed',
              'result': {
                'title': 'current server result',
                'priority': 1,
                'due': null,
                'anchor': '',
                'note': '',
                'repeat': '不重复',
              },
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      addTearDown(cloud.dispose);
      await cloud.initialize(startTimers: false);
      for (var i = 0; i < 6; i++) {
        await cloud.addQuick('old server task $i');
      }
      store.settings.server = 'https://new.example';
      await store.persist();
      vault.values['cloud'] = jsonEncode({
        'server': store.settings.server,
        'token': 'new-device-token-for-tests-12345',
      });
      final current = await cloud.addQuick('current server task');
      await cloud.pollAiJobs();
      expect(
        store.tasks.singleWhere((task) => task.id == current.task.id).title,
        'current server result',
      );
      expect(await store.readAiJobs(), hasLength(6));
      expect(requests, hasLength(2));
      for (final request in requests) {
        expect(request.url.host, 'new.example');
        expect(
          request.headers['Authorization'],
          'Bearer new-device-token-for-tests-12345',
        );
      }
    },
  );

  test('existing bootstrap pairing survives the observed IPv6 move', () async {
    final store = TaskStore();
    await store.load();
    store.settings.server = previousCloudServer;
    store.settings.autoSync = false;
    final vault = Vault();
    vault.values['cloud'] = jsonEncode({
      'server': previousCloudServer,
      'token': 'original-device-token-12345',
    });
    final requests = <http.Request>[];
    final cloud = CloudController(
      store,
      vault: vault,
      clientFactory: () => MockClient((request) async {
        requests.add(request);
        return http.Response('{"cursor":0,"items":[],"conflicts":[]}', 200);
      }),
    );
    await cloud.initialize(startTimers: false);
    expect(cloud.paired, isTrue);
    await cloud.sync();
    expect(cloud.status, CloudStatus.synced);
    expect(requests.single.url.host, Uri.parse(defaultCloudServer).host);
    expect(
      requests.single.headers['Authorization'],
      'Bearer original-device-token-12345',
    );
    cloud.dispose();
  });

  test('reload of metadata preserves unchanged task references used by open actions', () async {
    final dir = await Directory.systemTemp.createTemp('jide-reference-');
    final path = '${dir.path}/state.db';
    addTearDown(() async {
      await databaseFactoryFfi.deleteDatabase(path);
      await dir.delete(recursive: true);
    });
    TaskStore makeStore() => TaskStore(
      repository: StateRepository(factory: databaseFactoryFfi, path: path),
    );
    final ui = makeStore();
    await ui.load();
    final original = ui.addQuick('open action task');
    await ui.flush();
    final worker = makeStore();
    await worker.load();
    worker.syncMeta['lastAiPoll'] = 'metadata-only-change';
    await worker.persist();
    await ui.reload();
    expect(identical(ui.tasks.single, original), isTrue);
    ui.settle(original, 'done');
    await ui.flush();
    final restored = makeStore();
    await restored.load();
    expect(restored.tasks.single.status, 'done');
  });
}
