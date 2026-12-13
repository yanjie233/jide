// Opt-in integration check: JIDE_LIVE_PAIR points to a private JSON pairing file.
// The public certificate is verified through the same client used by the App.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jide/cloud_controller.dart';
import 'package:jide/domain.dart';

class _LiveVault implements SecretVault {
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
  test(
    'deployed HTTPS pairing, asynchronous AI, task roundtrip and deletion',
    () async {
      final path = Platform.environment['JIDE_LIVE_PAIR'];
      if (path == null) return;
      final config = jsonDecode(File(path).readAsStringSync()) as Map;
      // Integration harness uses isolated test storage.
      // ignore: invalid_use_of_visible_for_testing_member
      SharedPreferences.setMockInitialValues({});
      final store = TaskStore();
      await store.load();
      store.settings.autoSync = false;
      final cloud = CloudController(store, vault: _LiveVault());
      await cloud.initialize(startTimers: false);
      try {
        await cloud.pair(
          config['server'] as String,
          config['code'] as String,
          config['name'] as String,
        );
        expect(cloud.paired, true);
        final result = await cloud.addQuick('明天9点取快递');
        expect(result.pendingAI, isTrue);
        expect(result.task.title, '取快递');
        for (
          var attempt = 0;
          attempt < 60 && (await store.readAiJobs()).isNotEmpty;
          attempt++
        ) {
          await cloud.pollAiJobs();
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
        expect(await store.readAiJobs(), isEmpty);
        final parsed = store.tasks.where((t) => t.id == result.task.id).single;
        expect(parsed.title, isNotEmpty);
        expect(store.tasks.where((t) => t.id == result.task.id), hasLength(1));
        expect(cloud.notice, isNotNull);
        final expectedTitle = parsed.title;
        final recognized = parsed.events.any(
          (event) => event['type'] == 'AI 识别完成',
        );
        // ignore: avoid_print
        print(
          'Deployed async AI result applied: $recognized; notice: ${cloud.notice}',
        );
        await cloud.sync();
        expect(cloud.status, CloudStatus.synced, reason: cloud.error);
        final id = result.task.id;
        store.tasks = [];
        store.syncMeta = {};
        await store.persist();
        await cloud.sync();
        expect(cloud.status, CloudStatus.synced, reason: cloud.error);
        final restored = store.tasks.where((task) => task.id == id).single;
        expect(restored.title, expectedTitle);
        store.deleteTask(restored);
        await cloud.sync();
        expect(cloud.status, CloudStatus.synced, reason: cloud.error);
        expect(store.tasks.where((task) => task.id == id), isEmpty);
        // ignore: avoid_print
        print(
          'Verified actual App TLS client, pairing, asynchronous AI, upload/download/deletion.',
        );
      } finally {
        await cloud.disconnect();
        cloud.dispose();
      }
    },
    skip: Platform.environment['JIDE_LIVE_PAIR'] == null
        ? 'Requires a private one-time pairing file'
        : false,
  );
}
