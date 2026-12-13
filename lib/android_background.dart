import 'dart:async';
import 'dart:convert';

import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'async_ai_jobs.dart';
import 'cloud_controller.dart';
import 'device_platform.dart';
import 'domain.dart';
import 'local_reminders.dart';

const aiJobPollTask = 'jide.ai.jobs.poll';
const aiJobPollUnique = 'jide-ai-jobs-poll';

@pragma('vm:entry-point')
void jideBackgroundDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    if (taskName != aiJobPollTask) return true;
    return pollPendingAiJobs();
  });
}

Future<void> initializeBackgroundPolling() async {
  if (!isAndroidDevice) return;
  final prefs = await SharedPreferences.getInstance();
  try {
    await Workmanager().initialize(jideBackgroundDispatcher);
    await Workmanager().registerPeriodicTask(
      aiJobPollUnique,
      aiJobPollTask,
      frequency: const Duration(minutes: 15),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
      constraints: Constraints(networkType: NetworkType.connected),
    );
    await prefs.setString('jide.background.status', '已注册，系统通常每 15 分钟或更久检查');
  } catch (_) {
    await prefs.setString('jide.background.status', '后台检查注册失败，请重新打开 App 重试');
  }
}

Future<bool> pollPendingAiJobs() async {
  final store = TaskStore();
  CloudController? cloud;
  try {
    await store.load();
    if (store.storageError != null) return false;
    cloud = CloudController(store)..setForeground(false);
    await cloud.initialize(startTimers: false);
    await cloud.pollAiJobs();
    if (store.settings.autoSync && cloud.paired) await cloud.sync();
    await store.reload();
    await LocalReminderService.instance.synchronize(
      store.tasks,
      store.settings,
    );
    await updateHomeWidget(store);
    final notice = cloud.notice;
    if (notice != null && store.settings.notifications) {
      await LocalReminderService.instance.showAiNotice(notice);
    }
    final now = DateTime.now().toIso8601String();
    store.syncMeta['lastBackgroundPoll'] = now;
    await store.persist();
    if (store.storageError != null) return false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('jide.ai.last.poll', now);
    return true;
  } catch (_) {
    return false;
  } finally {
    cloud?.dispose();
    store.dispose();
  }
}

Future<void> updateHomeWidget(TaskStore store) async {
  if (!isAndroidDevice) return;
  try {
    final payload =
        jsonDecode(widgetTaskPayload(store)) as Map<String, dynamic>;
    await HomeWidget.saveWidgetData('pending_count', payload['pending'] as int);
    await HomeWidget.saveWidgetData(
      'widget_tasks',
      jsonEncode(payload['tasks']),
    );
    await HomeWidget.saveWidgetData('updated_at', payload['updated'] as String);
    await HomeWidget.updateWidget(androidName: 'JideWidgetProvider');
  } catch (_) {
    // The launcher may not have a widget yet; the saved snapshot remains usable.
  }
}
