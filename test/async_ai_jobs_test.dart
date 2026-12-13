import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jide/async_ai_jobs.dart';
import 'package:jide/domain.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('后台 AI 结果只覆盖未被用户改动的占位任务', () async {
    final store = TaskStore();
    await store.load();
    final task = store.addQuick('明天9点去超市买牛奶');
    await store.persist();
    final fingerprint = taskFingerprint(task);
    expect(
      applyAiJobResult(store, task.id, fingerprint, {
        'title': '买牛奶',
        'priority': 1,
        'due': '2027-02-02T10:30:00+08:00',
        'anchor': '超市',
        'note': '全脂',
        'repeat': '不重复',
      }),
      isTrue,
    );
    expect(task.title, '买牛奶');
    expect(task.priority, 1);
    expect(task.anchor, '超市');
    expect(task.note, '全脂');
    expect(task.due!.toUtc(), DateTime.utc(2027, 2, 2, 2, 30));
    expect(task.id, isNotEmpty);
  });

  test('后台 AI 返回迟到时不覆盖用户已编辑的任务', () async {
    final store = TaskStore();
    await store.load();
    final task = store.addQuick('明天9点买牛奶');
    final fingerprint = taskFingerprint(task);
    task.title = '我手动改过的标题';
    task.event('编辑');
    expect(
      applyAiJobResult(store, task.id, fingerprint, {
        'title': 'AI 标题',
        'priority': 1,
        'due': null,
        'anchor': '',
        'note': '',
        'repeat': '不重复',
      }),
      isFalse,
    );
    expect(task.title, '我手动改过的标题');
  });

  test('桌面小组件只输出排序后的待办摘要，不带同步凭据', () {
    final store = TaskStore();
    store.tasks = [
      Task(title: '普通晚任务', priority: 3, due: DateTime(2027, 1, 2)),
      Task(title: '紧急先做', priority: 0, due: DateTime(2027, 1, 1)),
      Task(title: '已完成', status: 'done'),
      Task(title: '紧急第二', priority: 0, due: DateTime(2027, 1, 3)),
      Task(title: '紧急第三', priority: 0, due: DateTime(2027, 1, 4)),
      Task(title: '紧急第四', priority: 0, due: DateTime(2027, 1, 5)),
    ];
    store.syncMeta = {'token': 'must-not-leak'};
    final payload = jsonDecode(widgetTaskPayload(store)) as Map;
    expect((payload['tasks'] as List).length, 3);
    expect((payload['tasks'] as List).first['title'], '紧急先做');
    expect(jsonEncode(payload), isNot(contains('must-not-leak')));
    expect(payload['pending'], 5);
  });
}
