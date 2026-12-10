import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'domain.dart';
import 'reminder_planner.dart';

class LocalReminderService {
  LocalReminderService._();
  static final LocalReminderService instance = LocalReminderService._();
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  String? lastError;

  Future<void> initialize() async {
    if (_initialized ||
        kIsWeb ||
        !{
          TargetPlatform.android,
          TargetPlatform.iOS,
        }.contains(defaultTargetPlatform)) {
      return;
    }
    try {
      tzdata.initializeTimeZones();
      try {
        final zone = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(zone.identifier));
      } catch (_) {
        tz.setLocalLocation(tz.local);
      }
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_jide'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      );
      await _plugin.initialize(settings: settings);
      _initialized = true;
      lastError = null;
    } catch (e) {
      lastError = '通知初始化失败：$e';
    }
  }

  Future<bool> requestPermission() async {
    await initialize();
    if (!_initialized) return false;
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final android = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        final enabled = await android?.requestNotificationsPermission();
        return enabled ?? true;
      }
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      return await ios?.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          ) ??
          false;
    } catch (e) {
      lastError = '通知权限请求失败：$e';
      return false;
    }
  }

  Future<void> synchronize(List<Task> tasks, Settings settings) async {
    await initialize();
    if (!_initialized) return;
    try {
      await _plugin.cancelAll();
      if (!settings.notifications) {
        lastError = null;
        return;
      }
      final details = NotificationDetails(
        android: const AndroidNotificationDetails(
          'jide_task_reminders',
          '任务提醒',
          channelDescription: '任务截止和后续催办',
          importance: Importance.high,
          priority: Priority.high,
          icon: 'ic_stat_jide',
          playSound: true,
          enableVibration: true,
          channelShowBadge: true,
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      );
      for (final item in buildReminderPlan(tasks, settings)) {
        await _plugin.zonedSchedule(
          id: item.id,
          title: item.title,
          body: item.body,
          scheduledDate: tz.TZDateTime.from(item.at, tz.local),
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: item.taskId,
        );
      }
      lastError = null;
    } catch (e) {
      lastError = '提醒计划更新失败：$e';
    }
  }

  Future<void> clear() async {
    if (!_initialized) return;
    await _plugin.cancelAll();
  }
}
