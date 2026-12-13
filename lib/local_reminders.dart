import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'domain.dart';
import 'island_service.dart';
import 'reminder_planner.dart';

class LocalReminderService {
  LocalReminderService._();
  static final LocalReminderService instance = LocalReminderService._();
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static const _permissionAskedKey = 'jide.notifications.permission.asked.v1';
  bool _initialized = false;
  Future<void>? _initializing;
  Future<bool>? _startupPermission;
  Future<bool>? _permissionRequest;
  bool? notificationsGranted;
  String? lastError;

  bool get supported =>
      !kIsWeb &&
      {
        TargetPlatform.android,
        TargetPlatform.iOS,
      }.contains(defaultTargetPlatform);

  Future<void> initialize() async {
    if (_initialized || !supported) return;
    final running = _initializing;
    if (running != null) return running;
    final work = _initialize();
    _initializing = work;
    try {
      await work;
    } finally {
      _initializing = null;
    }
  }

  Future<void> _initialize() async {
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

  Future<bool> refreshPermissionStatus() async {
    await initialize();
    if (!_initialized || !supported) {
      notificationsGranted = null;
      return false;
    }
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        notificationsGranted = await _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.areNotificationsEnabled();
      } else {
        final permissions = await _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.checkPermissions();
        notificationsGranted = permissions?.isEnabled;
      }
      lastError = notificationsGranted == null ? '无法读取系统通知权限' : null;
      return notificationsGranted ?? false;
    } catch (e) {
      notificationsGranted = null;
      lastError = '通知权限检查失败：$e';
      return false;
    }
  }

  /// Only the first startup requests permission. Later starts just read status.
  Future<bool> ensureStartupPermission() async {
    final running = _startupPermission;
    if (running != null) return running;
    final work = _ensureStartupPermission();
    _startupPermission = work;
    try {
      return await work;
    } finally {
      _startupPermission = null;
    }
  }

  Future<bool> _ensureStartupPermission() async {
    if (await refreshPermissionStatus()) return true;
    if (!_initialized || !supported || notificationsGranted == null) {
      return false;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_permissionAskedKey) == true) {
        return false;
      }
      return await requestPermission();
    } catch (e) {
      lastError = '通知权限记录读取失败：$e';
      return false;
    }
  }

  Future<bool> requestPermission() async {
    final running = _permissionRequest;
    if (running != null) return running;
    final work = _requestPermission();
    _permissionRequest = work;
    try {
      return await work;
    } finally {
      _permissionRequest = null;
    }
  }

  Future<bool> _requestPermission() async {
    await initialize();
    if (!_initialized || !supported) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setBool(_permissionAskedKey, true)) {
        lastError = '无法保存通知权限申请记录';
        return false;
      }
      bool? granted;
      if (defaultTargetPlatform == TargetPlatform.android) {
        granted = await _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission();
      } else {
        granted = await _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, badge: true, sound: true);
      }
      await refreshPermissionStatus();
      notificationsGranted ??= granted;
      return notificationsGranted ?? false;
    } catch (e) {
      lastError = '通知权限请求失败：$e';
      return false;
    }
  }

  Future<bool> openNotificationSettings() async {
    await initialize();
    if (!_initialized || !supported) return false;
    try {
      final bool? opened;
      if (defaultTargetPlatform == TargetPlatform.android) {
        opened = await _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.openAppNotificationSettings();
      } else {
        opened = await _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.openAppNotificationSettings();
      }
      lastError = opened == true ? null : '无法打开系统通知设置';
      return opened ?? false;
    } catch (e) {
      lastError = '打开通知设置失败：$e';
      return false;
    }
  }

  Future<void> showAiNotice([String body = '云端 AI 识别完成，打开记得查看任务']) async {
    if (!await refreshPermissionStatus()) return;
    try {
      await _plugin.show(
        id: 2147483646,
        title: '记得 · AI 识别完成',
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'jide_ai_results',
            'AI 识别结果',
            channelDescription: '云端 AI 处理完成后提示查看任务',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
            icon: 'ic_stat_jide',
          ),
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
          ),
        ),
      );
      lastError = null;
    } catch (e) {
      lastError = 'AI 完成通知发送失败：$e';
    }
  }

  Future<void> synchronize(List<Task> tasks, Settings settings) async {
    await initialize();
    if (!_initialized) return;
    try {
      // Leave native focus notifications alive while rebuilding reminder alarms.
      await _plugin.cancelAllPendingNotifications();
      for (final active in await _plugin.getActiveNotifications()) {
        if (active.channelId == 'jide_task_reminders' && active.id != null) {
          await _plugin.cancel(id: active.id!, tag: active.tag);
        }
      }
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
    } finally {
      await IslandService.synchronize(tasks, settings);
    }
  }

  Future<void> clear() async {
    if (!_initialized) return;
    await _plugin.cancelAll();
  }
}
