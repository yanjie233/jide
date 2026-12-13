import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jide/cloud_controller.dart';
import 'package:jide/domain.dart';

class MemoryVault implements SecretVault {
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
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('配对新服务器期间不会把旧设备令牌发给新地址', () async {
    final s = TaskStore();
    await s.load();
    s.settings.server = 'https://old.example';
    s.settings.autoSync = false;
    final vault = MemoryVault();
    vault.values['cloud'] = jsonEncode({
      'server': s.settings.server,
      'token': 'old-device-token-private',
    });
    final pairResult = Completer<http.Response>();
    final syncHosts = <String>[];
    final cloud = CloudController(
      s,
      vault: vault,
      clientFactory: () => MockClient((request) async {
        if (request.url.path == '/api/pair') return pairResult.future;
        if (request.headers['Authorization'] ==
            'Bearer old-device-token-private') {
          syncHosts.add(request.url.host);
        }
        return http.Response('{"cursor":0,"items":[],"conflicts":[]}', 200);
      }),
    );
    await cloud.initialize();
    final pairing = cloud.pair('https://new.example', 'ABCDEF12', 'phone');
    await Future<void>.delayed(Duration.zero);
    await cloud.sync();
    pairResult.complete(
      http.Response('{"token":"new-device-token-private"}', 200),
    );
    await pairing;
    expect(syncHosts, isNot(contains('new.example')));
    cloud.dispose();
  });

  test('异步服务器AI不被旧版20秒前台等待限制', () async {
    final store = TaskStore();
    await store.load();
    store.settings.server = 'https://cloud.example';
    store.settings.aiMode = 'server';
    store.settings.aiTimeoutSeconds = 20;
    store.settings.autoSync = false;
    final vault = MemoryVault();
    vault.values['cloud'] = jsonEncode({
      'server': store.settings.server,
      'token': 'device-secret-1234567890',
    });
    final cloud = CloudController(store, vault: vault);
    await cloud.initialize(startTimers: false);
    final result = await cloud.addQuick('一个小时后提醒我买早餐');
    final jobs = await store.readAiJobs();
    expect(result.pendingAI, isTrue);
    expect((jobs.single['body'] as Map)['timeout_seconds'], 60);
    expect(store.tasks.single.id, result.task.id);
    cloud.dispose();
  });

  test('空AI轮询不触发主页提醒重建', () async {
    final store = TaskStore();
    await store.load();
    store.settings.server = 'https://cloud.example';
    store.settings.autoSync = false;
    final vault = MemoryVault();
    vault.values['cloud'] = jsonEncode({
      'server': store.settings.server,
      'token': 'device-secret-1234567890',
    });
    final cloud = CloudController(store, vault: vault);
    await cloud.initialize(startTimers: false);
    cloud.status = CloudStatus.synced;
    var callbacks = 0;
    cloud.addListener(() => callbacks++);
    for (var i = 0; i < 3; i++) {
      await cloud.pollAiJobs();
    }
    expect(callbacks, 0);
    cloud.dispose();
  });

  test('服务器 AI 未配对时提示回退并保存本地', () async {
    final s = TaskStore();
    await s.load();
    final cloud = CloudController(s, vault: MemoryVault());
    final result = await cloud.addQuick('明天9点取快递');
    expect(result.fallback, contains('尚未配对'));
    expect(result.fallback, contains('本地解析'));
    expect(s.tasks.single.title, '取快递');
    cloud.dispose();
  });
  test('AI失败/超时各保存一条本地任务，迟到响应不重复创建', () async {
    final s = TaskStore();
    await s.load();
    s.settings.aiMode = 'local';
    s.settings.aiBaseUrl = 'https://ai.example/v1';
    s.settings.model = 'm';
    final lateResponse = Completer<http.Response>();
    final cloud = CloudController(
      s,
      vault: MemoryVault(),
      clientFactory: () => MockClient((_) => lateResponse.future),
    );
    final result = await cloud.addQuick(
      '明天9点取快递',
      timeoutOverride: const Duration(milliseconds: 20),
    );
    expect(result.fallback, contains('AI 超时'));
    expect(s.tasks.length, 1);
    expect(s.tasks.single.title, '取快递');
    lateResponse.complete(http.Response('{"choices":[]}', 200));
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(s.tasks.length, 1);
    final loaded = TaskStore();
    await loaded.load();
    expect(loaded.tasks.length, 1);
    cloud.dispose();
  });

  test('服务器 AI 异步返回立即保存，重启后拉取同一任务且不重复创建', () async {
    final store = TaskStore();
    await store.load();
    store.settings.server = 'https://cloud.example';
    store.settings.autoSync = false;
    final vault = MemoryVault();
    vault.values['cloud'] = jsonEncode({
      'server': store.settings.server,
      'token': 'device-secret-1234567890',
    });
    var completed = false;
    var submits = 0;
    String? jobId;
    http.Client client() => MockClient((r) async {
      if (r.method == 'POST' && r.url.path == '/api/ai/jobs') {
        submits++;
        jobId = (jsonDecode(r.body) as Map)['request_id'] as String;
        return http.Response(
          jsonEncode({'job_id': jobId, 'status': 'queued'}),
          202,
        );
      }
      return http.Response(
        jsonEncode({
          'job_id': jobId,
          'status': completed ? 'completed' : 'running',
          'result': completed
              ? {
                  'title': '识别后的任务',
                  'priority': 1,
                  'due': null,
                  'anchor': '超市',
                  'note': '',
                  'repeat': '不重复',
                }
              : null,
          'error': null,
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    final cloud = CloudController(store, vault: vault, clientFactory: client);
    await cloud.initialize();
    final result = await cloud.addQuick('去超市买牛奶');
    expect(result.pendingAI, true);
    expect(store.tasks, hasLength(1));
    final id = result.task.id;
    await cloud.pollAiJobs();
    cloud.dispose();
    final restored = TaskStore();
    await restored.load();
    final restarted = CloudController(
      restored,
      vault: vault,
      clientFactory: client,
    );
    completed = true;
    await restarted.initialize(startTimers: false);
    await restarted.pollAiJobs();
    await restarted.pollAiJobs();
    expect(restored.tasks, hasLength(1));
    expect(restored.tasks.single.id, id);
    expect(restored.tasks.single.title, '识别后的任务');
    expect(await restored.readAiJobs(), isEmpty);
    expect(submits, 1);
    restarted.dispose();
  });

  test('配对凭据写入安全存储，AI先本地落盘再同步，失败后手动重试', () async {
    final s = TaskStore();
    await s.load();
    s.settings.server = 'https://cloud.example';
    s.settings.autoSync = false;
    final vault = MemoryVault();
    var fail = false;
    String? jobId;
    var syncCalls = 0;
    final cloud = CloudController(
      s,
      vault: vault,
      clientFactory: () => MockClient((r) async {
        if (r.url.path == '/api/pair') {
          return http.Response(
            jsonEncode({'token': 'device-secret-1234567890'}),
            200,
          );
        }
        if (r.url.path == '/api/ai/jobs') {
          jobId = (jsonDecode(r.body) as Map)['request_id'] as String;
          return http.Response(
            jsonEncode({'job_id': jobId, 'status': 'queued'}),
            202,
          );
        }
        if (r.url.path.startsWith('/api/ai/jobs/')) {
          return http.Response(
            jsonEncode({
              'job_id': jobId,
              'status': 'completed',
              'error': null,
              'result': {
                'title': 'AI task',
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
        }
        expect(r.url.path, '/api/sync');
        syncCalls++;
        if (fail) return http.Response('{}', 503);
        final loaded = TaskStore();
        await loaded.load();
        expect(loaded.tasks.single.title, 'AI task');
        final input = jsonDecode(r.body) as Map;
        final item = (input['changes'] as List).single as Map;
        return http.Response(
          jsonEncode({
            'cursor': 1,
            'conflicts': [],
            'items': [
              {
                'id': item['id'],
                'rev': 1,
                'deleted': false,
                'data': item['data'],
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    await cloud.initialize();
    await cloud.pair('https://cloud.example', 'ABCDEF12', 'test phone');
    expect(vault.values['cloud'], contains('device-secret'));
    expect(s.exportData(), isNot(contains('device-secret')));
    final result = await cloud.addQuick('some task');
    expect(result.pendingAI, true);
    expect(s.tasks.single.title, 'some task');
    await cloud.pollAiJobs();
    expect(s.tasks.single.title, 'AI task');
    expect(syncCalls, 0);
    fail = true;
    await cloud.sync();
    expect(cloud.status, CloudStatus.failed);
    expect(s.tasks.single.title, 'AI task');
    fail = false;
    await cloud.sync();
    expect(cloud.status, CloudStatus.synced);
    cloud.dispose();
  });
}
