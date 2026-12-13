import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:jide_island/jide_island.dart';

import 'domain.dart';

class IslandService {
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static String? lastError;

  static Future<void> synchronize(List<Task> tasks, Settings settings) async {
    if (!supported) return;
    try {
      await JideIsland.call('sync', {
        'snapshot': jsonEncode({
          'enabled': settings.island,
          'notifications': settings.notifications,
          'onlyImportant': settings.islandRule != '所有待办',
          'hours': settings.islandHours,
          'quiet': settings.quiet,
          'quietStart': settings.quietStart,
          'quietEnd': settings.quietEnd,
          'tasks': tasks
              .where((t) => t.pending && t.due != null)
              .map(
                (t) => {
                  'id': t.id,
                  'title': t.title,
                  'priority': t.priority,
                  'due': t.due!.millisecondsSinceEpoch,
                  'pending': t.pending,
                  'fused': t.fused,
                },
              )
              .toList(),
        }),
      });
      lastError = null;
    } catch (e) {
      lastError = '超级岛同步失败：$e';
    }
  }
}
