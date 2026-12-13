import 'package:flutter_test/flutter_test.dart';
import 'package:jide/state_repository.dart';

void main() {
  test('independent foreground and background task edits merge without dropping either', () {
    final base = {
      'tasks': [
        {'id': 'local', 'title': 'before'},
        {'id': 'remote', 'title': 'remote before'},
      ],
      'settings': {'theme': 'dark'},
      'syncMeta': {'cursor': 2},
    };
    final foreground = {
      'tasks': [
        {'id': 'local', 'title': 'user edit'},
        {'id': 'remote', 'title': 'remote before'},
      ],
      'settings': {'theme': 'dark'},
      'syncMeta': {'cursor': 2},
    };
    final background = {
      'tasks': [
        {'id': 'local', 'title': 'before'},
        {'id': 'remote', 'title': 'remote AI result'},
      ],
      'settings': {'theme': 'dark'},
      'syncMeta': {'cursor': 3},
    };
    final result = mergeState(base, foreground, background);
    final tasks = (result['tasks'] as List).cast<Map>();
    expect(tasks.singleWhere((t) => t['id'] == 'local')['title'], 'user edit');
    expect(
      tasks.singleWhere((t) => t['id'] == 'remote')['title'],
      'remote AI result',
    );
    expect((result['syncMeta'] as Map)['cursor'], 3);
  });

  test('stale background AI result cannot resurrect a foreground deletion', () {
    final base = {
      'tasks': [
        {'id': '1', 'title': 'pending'},
      ],
    };
    final deleted = {'tasks': <Map>[]};
    final stale = {
      'tasks': [
        {
          'id': '1',
          'title': 'AI result',
          'events': [
            {'type': 'AI 识别完成'},
          ],
        },
      ],
    };
    expect(mergeState(base, stale, deleted)['tasks'], isEmpty);
  });

  test(
    'stale sync response preserves a concurrent user edit and a remote copy',
    () {
      final base = {
        'tasks': [
          {'id': '1', 'title': 'before'},
        ],
      };
      final edited = {
        'tasks': [
          {'id': '1', 'title': 'user edited'},
        ],
      };
      final remote = {
        'tasks': [
          {'id': '1', 'title': 'server edited'},
        ],
      };
      final tasks = (mergeState(base, remote, edited)['tasks'] as List)
          .cast<Map>();
      expect(
        tasks.singleWhere((t) => t['id'] != '1')['title'],
        'user edited（冲突副本）',
      );
      expect(
        tasks.singleWhere((t) => t['id'] == '1')['title'],
        'server edited',
      );
    },
  );
}
