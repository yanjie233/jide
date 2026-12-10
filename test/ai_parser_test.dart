import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jide/ai_parser.dart';

void main() {
  final now = DateTime.parse('2026-12-10T20:00:00+08:00');
  test('OpenAI兼容接口返回严格任务格式并转换时区', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/v1/chat/completions');
      expect(request.headers['Authorization'], 'Bearer test-key');
      final body = jsonDecode(request.body) as Map;
      expect(body['stream'], false);
      expect(body['model'], 'custom-model');
      return http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {
                'content': jsonEncode({
                  'title': '取快递',
                  'priority': 1,
                  'due': '2026-12-11T15:00:00+08:00',
                  'anchor': '南门',
                  'note': '取件码123',
                  'repeat': '不重复',
                }),
              },
            },
          ],
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    final parser = AIParser(client);
    final result = await parser.parseLocal(
      text: '明天下午3点取快递',
      now: now,
      baseUrl: 'https://ai.example/v1',
      apiKey: 'test-key',
      model: 'custom-model',
      timeout: const Duration(seconds: 3),
    );
    expect(result.task.title, '取快递');
    expect(result.task.due!.toUtc(), DateTime.utc(2026, 12, 11, 7));
    expect(result.note, '取件码123');
  });

  test('不存在的AI日期和越界时间必须拒绝，闰日正常解析', () {
    Map<String, dynamic> task(String due) => {
      'title': '取快递',
      'priority': 3,
      'due': due,
      'anchor': '',
      'note': '',
      'repeat': '不重复',
    };
    for (final due in [
      '2026-02-31T07:00:00Z',
      '2026-13-01T07:00:00Z',
      '2026-01-01T24:00:00Z',
      '2026-01-01T07:60:00Z',
      '2026-01-01T07:00:60Z',
      '2026-01-01T07:00:00+24:00',
      '2026-01-01T07:00:00+08:60',
      '2026-01-01T07:00:00',
    ]) {
      expect(
        () => AIResult.fromJson(task(due)),
        throwsFormatException,
        reason: due,
      );
    }
    expect(
      AIResult.fromJson(task('2028-02-29T15:00:00+08:00')).task.due!.toUtc(),
      DateTime.utc(2028, 2, 29, 7),
    );
  });

  test('AI格式错误、HTTP失败、超时均返回错误供本地回退', () async {
    for (final response in [
      http.Response('oops', 200),
      http.Response('{}', 429),
      http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {'content': '{"title":"x","priority":9,"due":null}'},
            },
          ],
        }),
        200,
      ),
    ]) {
      final parser = AIParser(MockClient((_) async => response));
      await expectLater(
        parser.parseLocal(
          text: 'x',
          now: now,
          baseUrl: 'https://ai.example/v1',
          apiKey: '',
          model: 'm',
          timeout: const Duration(seconds: 1),
        ),
        throwsA(isA<Exception>()),
      );
    }
    final completion = Completer<http.Response>();
    final parser = AIParser(MockClient((_) => completion.future));
    final watch = Stopwatch()..start();
    await expectLater(
      parser.parseLocal(
        text: 'x',
        now: now,
        baseUrl: 'https://ai.example/v1',
        apiKey: '',
        model: 'm',
        timeout: const Duration(milliseconds: 25),
      ),
      throwsA(isA<TimeoutException>()),
    );
    expect(watch.elapsedMilliseconds, lessThan(500));
    completion.complete(http.Response('{}', 200));
  });
}
