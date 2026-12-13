import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'ai_parser.dart';
import 'async_ai_jobs.dart';
import 'cloud_defaults.dart';
import 'domain.dart';
import 'network_client.dart';
import 'sync_engine.dart';

enum CloudStatus { synced, syncing, failed }

class CloudRequestException extends FormatException {
  final int statusCode;
  const CloudRequestException(this.statusCode, String message) : super(message);
  bool get retryable => statusCode == 429 || statusCode >= 500;
}

abstract class SecretVault {
  Future<String?> read(String key);
  Future<void> write(String key, String? value);
}

class DeviceSecretVault implements SecretVault {
  final FlutterSecureStorage storage = const FlutterSecureStorage();
  @override
  Future<String?> read(String key) => storage.read(key: 'jide.$key');
  @override
  Future<void> write(String key, String? value) => value == null
      ? storage.delete(key: 'jide.$key')
      : storage.write(key: 'jide.$key', value: value);
}

class QuickSaveResult {
  final Task task;
  final String? fallback;
  final bool usedAI;
  final bool pendingAI;
  const QuickSaveResult(
    this.task, {
    this.fallback,
    this.usedAI = false,
    this.pendingAI = false,
  });
}

class CloudController extends ChangeNotifier {
  final TaskStore store;
  final SecretVault vault;
  final http.Client Function() clientFactory;
  late final SyncEngine engine = SyncEngine(store);
  CloudController(
    this.store, {
    SecretVault? vault,
    http.Client Function()? clientFactory,
  }) : vault = vault ?? DeviceSecretVault(),
       clientFactory = clientFactory ?? createNetworkClient;
  CloudStatus status = CloudStatus.failed;
  String? error = '尚未配对云端';
  String? notice;
  String? _token, _aiKey;
  String? deviceName;
  bool _initialized = false,
      _disposed = false,
      _applying = false,
      _busy = false;
  int _epoch = 0;
  bool _pairing = false;
  bool _pollingAi = false;
  bool _foreground = true;
  Timer? _debounce, _poll, _aiPoll;
  String _observed = '';
  bool get paired => _token?.isNotEmpty == true;
  bool get hasAIKey => _aiKey?.isNotEmpty == true;
  String get server => store.settings.server.isEmpty
      ? defaultCloudServer
      : resolveCloudServer(store.settings.server);
  String get label => status == CloudStatus.synced
      ? '已同步'
      : status == CloudStatus.syncing
      ? '同步中'
      : '同步失败';
  String? get lastSync => store.syncMeta['lastSync'] as String?;

  Future<void> initialize({bool startTimers = true}) async {
    if (_initialized) return;
    _initialized = true;
    try {
      final saved = await vault.read('cloud');
      if (saved != null) {
        final data = jsonDecode(saved) as Map;
        if (resolveCloudServer(data['server'] as String? ?? '') == server) {
          _token = data['token'] as String?;
          deviceName = data['name'] as String?;
        }
      }
      _aiKey = await vault.read('ai-key');
      if (paired) error = '等待首次同步';
    } catch (_) {
      error = '设备凭据读取失败，请重新配对';
    }
    store.addListener(_changed);
    _observed = _signature();
    if (startTimers) {
      _poll = Timer.periodic(const Duration(seconds: 30), (_) {
        if (_foreground && store.settings.autoSync && paired && !_busy) {
          unawaited(sync());
        }
      });
      _aiPoll = Timer.periodic(const Duration(seconds: 2), (_) {
        if (_foreground && paired) unawaited(pollAiJobs());
      });
      if (store.settings.autoSync && paired) unawaited(sync());
    }
    if (!_disposed) notifyListeners();
  }

  Future<void> _refreshCredentials() async {
    final saved = await vault.read('cloud');
    final data = saved == null ? null : jsonDecode(saved) as Map;
    final next =
        data != null &&
            resolveCloudServer(data['server'] as String? ?? '') == server
        ? data['token'] as String?
        : null;
    _token = next;
    deviceName = next == null ? null : data!['name'] as String?;
  }

  Future<bool> _credentialsStillMatch(String target, String? token) async {
    if (_disposed || _pairing) return false;
    await store.reload();
    final saved = await vault.read('cloud');
    final data = saved == null ? null : jsonDecode(saved) as Map;
    return !_disposed &&
        !_pairing &&
        server == target &&
        resolveCloudServer(data?['server'] as String? ?? '') == target &&
        data?['token'] == token;
  }

  String _signature() => canonicalJson({
    'tasks': store.tasks.map((t) => t.toJson()).toList(),
    'auto': store.settings.autoSync,
  });
  void _changed() {
    if (_disposed || _applying) return;
    final signature = _signature();
    if (signature == _observed) return;
    _observed = signature;
    _debounce?.cancel();
    if (_foreground && paired && store.settings.autoSync) {
      status = CloudStatus.syncing;
      notifyListeners();
      _debounce = Timer(
        const Duration(milliseconds: 700),
        () => unawaited(sync()),
      );
    } else if (paired && (engine.prepare()['changes'] as List).isNotEmpty) {
      status = CloudStatus.failed;
      error = '有本地变更待同步，点击同步图标上传';
      notifyListeners();
    }
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body, {
    String? token,
    String? baseUrl,
    Duration timeout = const Duration(seconds: 20),
    bool get = false,
  }) async {
    final client = clientFactory();
    try {
      final uri = apiEndpoint(baseUrl ?? server, path);
      final headers = {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };
      final response =
          await (get
                  ? client.get(uri, headers: headers)
                  : client.post(uri, headers: headers, body: jsonEncode(body)))
              .timeout(timeout);
      if (response.statusCode != 200 && response.statusCode != 202) {
        if (response.statusCode == 401) {
          throw const CloudRequestException(401, '设备未配对或凭据已失效，请重新配对');
        }
        if (response.statusCode == 409) {
          throw const CloudRequestException(409, '云端版本已重置，请断开后重新配对');
        }
        if (response.statusCode == 429) {
          throw const CloudRequestException(429, '请求过于频繁，请稍后重试');
        }
        throw CloudRequestException(
          response.statusCode,
          '服务器返回 HTTP ${response.statusCode}',
        );
      }
      if (response.bodyBytes.length > 24000000) {
        throw const FormatException('服务器响应过大');
      }
      return Map<String, dynamic>.from(
        jsonDecode(utf8.decode(response.bodyBytes)) as Map,
      );
    } finally {
      client.close();
    }
  }

  Future<void> pair(String baseUrl, String code, String name) async {
    apiEndpoint(baseUrl, '/api/pair');
    if (code.trim().isEmpty || name.trim().isEmpty) {
      throw const FormatException('请填写配对码和设备名称');
    }
    if (_pairing) throw const FormatException('配对正在进行，请稍候');
    _pairing = true;
    final epoch = ++_epoch;
    _debounce?.cancel();
    final previous = server;
    final target = resolveCloudServer(
      baseUrl.trim().replaceFirst(RegExp(r'/+$'), ''),
    );
    try {
      final result = await _post('/api/pair', {
        'code': code.trim(),
        'name': name.trim(),
      }, baseUrl: target);
      final token = result['token'];
      if (token is! String || token.length < 20) {
        throw const FormatException('配对响应无效');
      }
      if (_disposed || epoch != _epoch) return;
      await vault.write(
        'cloud',
        jsonEncode({'server': target, 'token': token, 'name': name.trim()}),
      );
      if (_disposed || epoch != _epoch) return;
      // Commit address and credential together only after pairing succeeds.
      store.settings.server = target;
      _token = token;
      deviceName = name.trim();
      if (previous != target) store.syncMeta = {};
      status = CloudStatus.failed;
      error = '等待首次同步';
      await store.persist();
    } finally {
      _pairing = false;
    }
    if (!_disposed && epoch == _epoch) {
      if (store.settings.autoSync) await sync();
      notifyListeners();
    }
  }

  Future<void> disconnect() async {
    _epoch++;
    _token = null;
    deviceName = null;
    _debounce?.cancel();
    await vault.write('cloud', null);
    store.syncMeta = {};
    await store.persist();
    status = CloudStatus.failed;
    error = '尚未配对云端，本地任务已保留';
    notifyListeners();
  }

  Future<void> saveAIKey(String value) async {
    await vault.write('ai-key', value);
    _aiKey = value;
    notifyListeners();
  }

  Future<void> sync() async {
    if (_busy || _pairing || _disposed) return;
    if (!paired) {
      status = CloudStatus.failed;
      error = '尚未配对云端，请在设置中填写配对码';
      notifyListeners();
      return;
    }
    _busy = true;
    final lease = uid();
    var locked = false;
    final epoch = _epoch;
    var syncServer = server;
    String? syncToken;
    status = CloudStatus.syncing;
    error = null;
    notifyListeners();
    try {
      if (store.repository.supported) {
        locked = await store.repository.acquireLease('sync', lease);
        if (!locked) return;
        await store.reload();
      }
      await _refreshCredentials();
      if (_disposed || _pairing || epoch != _epoch || !paired) return;
      syncServer = server;
      syncToken = _token;
      await store.persist();
      if (store.storageError != null) {
        throw const FormatException('本地保存失败，已暂停上传，请先导出备份');
      }
      if (_disposed || epoch != _epoch) return;
      final sent = engine.prepare();
      final body = Map<String, dynamic>.from(sent)..remove('_local');
      final response = await _post(
        '/api/sync',
        body,
        token: syncToken,
        baseUrl: syncServer,
      );
      if (_disposed ||
          epoch != _epoch ||
          !await _credentialsStillMatch(syncServer, syncToken)) {
        return;
      }
      _applying = true;
      final copies = await engine.accept(response, sent);
      if (copies > 0) notice = '同步遇到冲突，已保留 $copies 个本地副本';
      if (store.storageError != null) {
        throw const FormatException('云端响应已收到，但本地保存失败');
      }
      _observed = _signature();
      final pending = (engine.prepare()['changes'] as List).isNotEmpty;
      status = pending ? CloudStatus.syncing : CloudStatus.synced;
      error = null;
      if (pending && store.settings.autoSync) {
        _debounce?.cancel();
        _debounce = Timer(
          const Duration(milliseconds: 700),
          () => unawaited(sync()),
        );
      } else if (pending) {
        status = CloudStatus.failed;
        error = '有本地变更待同步';
      }
    } catch (e) {
      if (epoch == _epoch) {
        status = CloudStatus.failed;
        error = e is TimeoutException
            ? '同步超时，本地任务已保留，稍后自动重试'
            : e is FormatException
            ? e.message.toString()
            : '网络连接失败，本地任务已保留，稍后自动重试';
        store.log('云端同步失败：$error');
      }
    } finally {
      if (locked) await store.repository.releaseLease('sync', lease);
      _busy = false;
      _applying = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<QuickSaveResult> addQuick(
    String text, {
    Duration? timeoutOverride,
  }) async {
    final s = store.settings;
    final mode = s.aiMode;
    if (mode == 'off' || (mode == 'server' && !paired)) {
      final task = store.addQuick(text);
      await store.persist();
      return QuickSaveResult(
        task,
        fallback: mode == 'server' ? '云端尚未配对，已回退本地解析' : null,
      );
    }
    if (mode == 'server') {
      final task = store.addQuick(text);
      final jobId = 'ai-${uid()}';
      final body = {
        'request_id': jobId,
        'text': text,
        'now': localTimeIso(DateTime.now()),
        // Server jobs run after the input is saved and need no foreground wait.
        'timeout_seconds': s.aiTimeoutSeconds.clamp(60, 120),
      };
      await store.persist();
      if (store.storageError != null) throw StateError('本地保存失败');
      await store.putAiJob({
        'job_id': jobId,
        'task_id': task.id,
        'fingerprint': taskFingerprint(task),
        'server': server,
        'created': DateTime.now().toIso8601String(),
        'submitted': false,
        'body': body,
      });
      return QuickSaveResult(task, pendingAI: true);
    }
    final now = DateTime.now();
    final client = clientFactory();
    AIResult? result;
    String? fallback;
    try {
      final timeout = timeoutOverride ?? Duration(seconds: s.aiTimeoutSeconds);
      final parser = AIParser(client);
      if (mode == 'local') {
        result = await parser
            .parseLocal(
              text: text,
              now: now,
              baseUrl: s.aiBaseUrl,
              apiKey: _aiKey ?? '',
              model: s.model,
              timeout: timeout,
            )
            .timeout(timeout);
      } else {
        result = await parser
            .parseServer(
              text: text,
              now: now,
              baseUrl: server,
              token: _token!,
              timeout: timeout,
            )
            .timeout(timeout);
      }
    } catch (e) {
      fallback = e is TimeoutException
          ? 'AI 超时，已回退本地解析'
          : e is FormatException
          ? 'AI 不可用（${e.message}），已回退本地解析'
          : 'AI 请求失败或格式无效，已回退本地解析';
      store.log(fallback);
    } finally {
      client.close();
    }
    final task = result == null
        ? store.addParsed(text, parseQuick(text, now: now))
        : store.addParsed(
            text,
            result.task,
            note: result.note,
            source: mode == 'server' ? '服务器 AI' : '本机 AI 接口',
          );
    await store.persist();
    return QuickSaveResult(task, fallback: fallback, usedAI: result != null);
  }

  void setForeground(bool value) {
    _foreground = value;
    if (!value) _debounce?.cancel();
  }

  Future<void> pollAiJobs() async {
    if (_pollingAi || _pairing || _disposed || !paired) return;
    _pollingAi = true;
    final epoch = _epoch, lease = uid();
    var target = server;
    String? token;
    var locked = false;
    var applied = 0;
    var feedbackChanged = false;
    try {
      if (store.repository.supported) {
        locked = await store.repository.acquireLease('ai-poll', lease);
        if (!locked) return;
      }
      await store.reload();
      await _refreshCredentials();
      if (_disposed || _pairing || epoch != _epoch || !paired) return;
      target = server;
      token = _token;
      final jobs = (await store.readAiJobs())
          .where(
            (job) =>
                resolveCloudServer(job['server'] as String? ?? '') == target,
          )
          .take(6)
          .toList();
      if (jobs.isEmpty) return;
      for (var job in jobs) {
        if (_disposed ||
            _pairing ||
            epoch != _epoch ||
            !await _credentialsStillMatch(target, token)) {
          return;
        }
        if (resolveCloudServer(job['server'] as String? ?? '') != target) {
          continue;
        }
        final id = job['job_id'] as String;
        final index = store.tasks.indexWhere((t) => t.id == job['task_id']);
        if (index < 0 ||
            taskFingerprint(store.tasks[index]) != job['fingerprint']) {
          await store.removeAiJob(id);
          continue;
        }
        final created = DateTime.tryParse(job['created'] as String? ?? '');
        if (created == null || DateTime.now().difference(created).inDays >= 7) {
          await _finishJob(job, 'AI 结果已过期，保留本地解析');
          feedbackChanged = true;
          continue;
        }
        try {
          if (job['submitted'] != true) {
            final submitted = await _post(
              '/api/ai/jobs',
              Map<String, dynamic>.from(job['body'] as Map),
              baseUrl: target,
              token: token,
              timeout: const Duration(seconds: 12),
            );
            if (_disposed ||
                epoch != _epoch ||
                !await _credentialsStillMatch(target, token)) {
              return;
            }
            if (submitted['job_id'] != id) {
              throw const FormatException('AI 作业标识无效');
            }
            job = {...job, 'submitted': true};
            await store.putAiJob(job);
          }
          final response = await _post(
            '/api/ai/jobs/${Uri.encodeComponent(id)}',
            {},
            get: true,
            baseUrl: target,
            token: token,
            timeout: const Duration(seconds: 12),
          );
          if (_disposed ||
              epoch != _epoch ||
              !await _credentialsStillMatch(target, token)) {
            return;
          }
          if (response['job_id'] != id) {
            throw const FormatException('AI 作业标识无效');
          }
          await store.reload();
          if (response['status'] == 'completed') {
            final updated = applyAiJobResult(
              store,
              job['task_id'] as String,
              job['fingerprint'] as String,
              Map<String, dynamic>.from(response['result'] as Map),
            );
            if (updated) {
              await store.persist();
              if (store.storageError != null) throw StateError('AI 结果本地保存失败');
              applied++;
            }
            await store.removeAiJob(id);
          } else if (response['status'] == 'failed') {
            final raw = response['error'];
            final detail = raw is String
                ? raw.substring(0, raw.length.clamp(0, 240))
                : '服务器请求失败';
            await _finishJob(job, 'AI 不可用（$detail），已保留本地解析');
            feedbackChanged = true;
          } else if (response['status'] != 'running' &&
              response['status'] != 'queued') {
            throw const FormatException('AI 作业状态无效');
          }
        } on FormatException catch (e) {
          if (epoch != _epoch ||
              _disposed ||
              !await _credentialsStillMatch(target, token)) {
            return;
          }
          if (e is CloudRequestException && e.retryable) continue;
          await _finishJob(job, 'AI 不可用（${e.message}），已保留本地解析');
          feedbackChanged = true;
        } catch (_) {
          // Offline/network failures leave the durable job ready for retry.
        }
      }
      store.syncMeta['lastAiPoll'] = DateTime.now().toIso8601String();
      await store.persist();
      if (applied > 0) notice = 'AI 已识别并更新 $applied 条任务';
      if (applied > 0 && store.settings.autoSync) await sync();
    } finally {
      if (locked) await store.repository.releaseLease('ai-poll', lease);
      _pollingAi = false;
      if (!_disposed && (applied > 0 || feedbackChanged)) notifyListeners();
    }
  }

  Future<void> _finishJob(Map<String, dynamic> job, String reason) async {
    store.log(reason);
    await store.persist();
    if (store.storageError != null) return;
    await store.removeAiJob(job['job_id'] as String);
    notice = reason;
  }

  @override
  void dispose() {
    _disposed = true;
    _epoch++;
    store.removeListener(_changed);
    _debounce?.cancel();
    _poll?.cancel();
    _aiPoll?.cancel();
    super.dispose();
  }
}
