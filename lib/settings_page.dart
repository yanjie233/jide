import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'async_ai_jobs.dart' show widgetTaskPayload;
import 'domain.dart';
import 'cloud_controller.dart';
import 'connection_page.dart';
import 'local_reminders.dart';
import 'island_page.dart';
import 'task_editor.dart';
import 'design.dart';

class SettingsPage extends StatefulWidget {
  final TaskStore store;
  final CloudController? cloud;
  final double dockInset;
  const SettingsPage({
    super.key,
    required this.store,
    this.cloud,
    this.dockInset = 0,
  });
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage>
    with WidgetsBindingObserver {
  TaskStore get store => widget.store;
  Settings get s => store.settings;
  LocalReminderService get reminders => LocalReminderService.instance;
  bool get android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool _permissionBusy = false;
  bool _widgetBusy = false;
  int? _widgetCount;
  String? _widgetUpdated;
  String? _lastBackgroundPoll;
  String? _backgroundStatus;
  String? _deviceError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(refreshDeviceState());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(refreshDeviceState());
    }
  }

  Future<void> refreshDeviceState() async {
    await reminders.refreshPermissionStatus();
    if (android) {
      try {
        final widgets = await HomeWidget.getInstalledWidgets();
        final updated = await HomeWidget.getWidgetData<String>('updated_at');
        final prefs = await SharedPreferences.getInstance();
        await prefs.reload();
        if (!mounted) return;
        _widgetCount = widgets.length;
        _widgetUpdated = updated;
        _lastBackgroundPoll = prefs.getString('jide.ai.last.poll');
        _backgroundStatus = prefs.getString('jide.background.status');
        _deviceError = null;
      } catch (e) {
        if (!mounted) return;
        _deviceError = '组件状态读取失败：$e';
      }
    }
    if (mounted) setState(() {});
  }

  String get permissionText {
    if (!reminders.supported) return '当前平台暂不支持系统通知';
    return switch (reminders.notificationsGranted) {
      true => '已授权 · 系统允许本机通知',
      false => '未授权 · 截止与催办通知无法显示',
      null => '无法读取授权状态 · 点击重试',
    };
  }

  Future<void> requestNotifications() async {
    if (_permissionBusy) return;
    setState(() => _permissionBusy = true);
    final granted = await reminders.requestPermission();
    if (granted) await reminders.synchronize(store.tasks, s);
    if (!mounted) return;
    setState(() => _permissionBusy = false);
    toast(granted ? '通知已授权' : '通知尚未授权，可在系统通知设置中开启');
  }

  Future<void> openNotificationSettings() async {
    final opened = await reminders.openNotificationSettings();
    if (mounted && !opened) {
      toast(reminders.lastError ?? '无法打开系统通知设置');
    }
  }

  Future<void> setNotifications(bool enabled) async {
    update(() => s.notifications = enabled);
    setState(() {});
    if (enabled && reminders.notificationsGranted != true) {
      await requestNotifications();
    } else {
      await reminders.synchronize(store.tasks, s);
    }
  }

  Future<void> refreshHomeWidget({bool pin = false}) async {
    if (_widgetBusy) return;
    setState(() => _widgetBusy = true);
    try {
      final payload = jsonDecode(widgetTaskPayload(store)) as Map;
      final countSaved = await HomeWidget.saveWidgetData<int>(
        'pending_count',
        payload['pending'] as int,
      );
      final tasksSaved = await HomeWidget.saveWidgetData<String>(
        'widget_tasks',
        jsonEncode(payload['tasks']),
      );
      final timeSaved = await HomeWidget.saveWidgetData<String>(
        'updated_at',
        payload['updated'] as String,
      );
      final updated = await HomeWidget.updateWidget(
        androidName: 'JideWidgetProvider',
      );
      if (countSaved != true ||
          tasksSaved != true ||
          timeSaved != true ||
          updated != true) {
        throw StateError('系统未确认组件数据更新');
      }
      if (pin) {
        final requested = await const MethodChannel('jide/device')
            .invokeMethod<bool>('pinWidget');
        if (mounted) {
          toast(
            requested == true
                ? '已请求添加，请在桌面确认；也可长按桌面空白处 → 小组件 → 记得'
                : '请长按桌面空白处 → 小组件 → 记得，拖动组件到桌面',
          );
        }
      } else if (mounted) {
        toast(_widgetCount == 0 ? '组件数据已更新；添加到桌面后即可显示' : '已请求刷新桌面组件');
      }
      await refreshDeviceState();
    } catch (e) {
      if (mounted) {
        setState(() => _deviceError = '组件操作失败：$e');
        toast(pin ? '请长按桌面空白处 → 小组件 → 记得，手动添加' : '组件刷新失败，请查看诊断信息');
      }
    } finally {
      if (mounted) setState(() => _widgetBusy = false);
    }
  }

  Future<void> openBatterySettings() async {
    try {
      final opened = await const MethodChannel('jide/device')
          .invokeMethod<bool>('openBatterySettings');
      if (mounted && opened != true) toast('请在系统设置 → 应用 → 记得 → 电池中调整');
    } catch (_) {
      if (mounted) toast('请在系统设置 → 应用 → 记得 → 电池中调整');
    }
  }

  String savedTime(String? value) {
    final parsed = DateTime.tryParse(value ?? '');
    if (parsed == null) return '暂无记录';
    final time = parsed.toLocal();
    return '${time.month}月${time.day}日 ${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }

  void update(VoidCallback action) {
    action();
    store.persist();
  }

  void toast(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  String minuteText(int m) =>
      '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
  Future<void> pickTime(
    String title,
    int value,
    void Function(int) change,
  ) async {
    final result = await showTimePicker(
      context: context,
      helpText: title,
      initialTime: TimeOfDay(hour: value ~/ 60, minute: value % 60),
    );
    if (result != null) update(() => change(result.hour * 60 + result.minute));
  }

  Future<int?> number(String title, int current, int min, int max) async {
    final control = TextEditingController(text: '$current');
    final form = GlobalKey<FormState>();
    final value = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Form(
          key: form,
          child: TextFormField(
            controller: control,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(helperText: '$min–$max'),
            validator: (v) {
              final n = int.tryParse(v ?? '');
              return n == null || n < min || n > max
                  ? '请输入 $min–$max 之间的整数'
                  : null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.pop(ctx, int.parse(control.text));
              }
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
    // Dialog routes animate out after their Future resolves; let the field unmount first.
    await Future<void>.delayed(const Duration(milliseconds: 250));
    control.dispose();
    return value;
  }

  Future<void> prioritySettings(int p) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: PriorityPill(p),
                  title: Text(
                    '提醒规则',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: const Text('按截止时间和催办间隔安排本机通知'),
                ),
                ListTile(
                  title: const Text('默认催办间隔'),
                  trailing: Text('${s.intervals[p]} 分钟'),
                  onTap: () async {
                    final n = await number(
                      '催办间隔 / 分钟',
                      s.intervals[p],
                      1,
                      1440,
                    );
                    if (n != null) {
                      update(() => s.intervals[p] = n);
                      refresh(() {});
                    }
                  },
                ),
                ListTile(
                  title: const Text('提示音时长'),
                  subtitle: const Text('保存时长偏好；实际播放由系统通知渠道控制'),
                  trailing: Text('${s.sounds[p]} 秒'),
                  onTap: () async {
                    final n = await number('提示音时长 / 秒', s.sounds[p], 1, 29);
                    if (n != null) {
                      update(() => s.sounds[p] = n);
                      refresh(() {});
                    }
                  },
                ),
                ListTile(
                  title: const Text('提示音风格'),
                  subtitle: const Text('保存风格偏好；实际提示音请在系统通知设置中调整'),
                  trailing: Text(['轻柔', '清脆', '急促'][s.tones[p]]),
                  onTap: () {
                    update(() => s.tones[p] = (s.tones[p] + 1) % 3);
                    refresh(() {});
                  },
                ),
                ListTile(
                  title: const Text('安卓震动强度'),
                  subtitle: const Text('苹果由系统控制；当前仅保存偏好'),
                  trailing: Text(['关闭', '轻', '中', '强'][s.vibrations[p]]),
                  onTap: () {
                    update(() => s.vibrations[p] = (s.vibrations[p] + 1) % 4);
                    refresh(() {});
                  },
                ),
                ListTile(
                  title: const Text('最大连续催办次数'),
                  trailing: Text('${s.limits[p]} 次'),
                  onTap: () async {
                    final n = await number('达到后静默保留', s.limits[p], 1, 100);
                    if (n != null) {
                      update(() => s.limits[p] = n);
                      refresh(() {});
                    }
                  },
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 24),
                  child: Text(
                    '主动稍后提醒后，连续次数重新计算；累计次数保留在操作记录。',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> connection() async {
    final cloud = widget.cloud;
    if (cloud == null) {
      toast('云端服务尚未初始化');
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ConnectionPage(store: store, cloud: cloud),
      ),
    );
  }

  Future<void> backup(bool importing) async {
    final ctrl = TextEditingController(
      text: importing ? '' : store.exportData(),
    );
    final form = GlobalKey<FormState>();
    String? error;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, change) => AlertDialog(
          scrollable: true,
          title: Text(importing ? '导入备份' : '导出备份'),
          content: SizedBox(
            width: 560,
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    importing
                        ? '粘贴记得 JSON 备份。按任务 ID 合并，保留更新时间较新的记录。不会导入设置。'
                        : '备份包含任务、备注和设置，请自行妥善保存。',
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: ctrl,
                    readOnly: !importing,
                    minLines: 4,
                    maxLines: 8,
                    decoration: InputDecoration(
                      labelText: 'JSON',
                      errorText: error,
                    ),
                    validator: (v) =>
                        v == null || v.trim().isEmpty ? '请粘贴备份内容' : null,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('关闭'),
            ),
            if (importing)
              FilledButton(
                onPressed: () {
                  if (!form.currentState!.validate()) return;
                  try {
                    store.importData(ctrl.text);
                    Navigator.pop(ctx);
                    toast('已合并导入备份');
                  } catch (e) {
                    change(() => error = '无法导入：${e.toString()}');
                  }
                },
                child: const Text('合并导入'),
              )
            else
              FilledButton(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: ctrl.text));
                  if (mounted) toast('备份已复制');
                },
                child: const Text('复制备份'),
              ),
          ],
        ),
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 250));
    ctrl.dispose();
  }

  Future<void> diagnostics() async {
    await refreshDeviceState();
    if (!mounted) return;
    final text =
        '记得 0.2.9-beta.1+11\n任务 ${store.tasks.length} 条 / 待办 ${store.pending.length} 条\n本地保存：${store.storageError ?? '正常'}\n任务提醒：${s.notifications ? '开启' : '关闭'}\n系统通知：$permissionText\n通知诊断：${reminders.lastError ?? '正常'}\n通知调度：允许省电延迟的非精确提醒\n云端同步：${widget.cloud?.label ?? '未初始化'}\n同步详情：${widget.cloud?.error ?? '正常'}\nAI：${s.aiMode} / 超时 ${s.aiTimeoutSeconds} 秒\n后台 AI 检查：${_backgroundStatus ?? '尚未注册或首次启动中'}\n最近后台检查：${savedTime(_lastBackgroundPoll)}\n桌面组件：${android ? '${_widgetCount ?? '未知'} 个已添加' : '仅支持 Android'}\n组件数据更新：${savedTime(_widgetUpdated)}\n组件诊断：${_deviceError ?? '正常'}\n远程推送（APNs / 小米）：未配置；任务提醒使用本机通知\n\n${store.logs.join('\n')}';
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('诊断与操作日志'),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: SelectableText(text, style: const TextStyle(fontSize: 12)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('关闭'),
          ),
          FilledButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: text));
              if (mounted) toast('诊断已复制');
            },
            child: const Text('复制日志'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListView(
    key: const PageStorageKey('settings'),
    padding: EdgeInsets.fromLTRB(16, 6, 16, 28 + widget.dockInset),
    children: [
      Panel(
        padding: const EdgeInsets.all(0),
        children: [
          ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 5,
            ),
            leading: ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: Image.asset(
                'assets/branding/jide-mark.png',
                width: 46,
                height: 46,
              ),
            ),
            title: const Text('云端同步与 AI'),
            subtitle: Text(
              widget.cloud?.paired == true
                  ? '${widget.cloud!.label} · ${s.aiMode == 'off' ? '本地解析' : 'AI 录入'}'
                  : '云端未配对，任务保存在本机',
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: connection,
          ),
        ],
      ),
      const SectionHeading('提醒策略'),
      Panel(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        divided: true,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('启用任务提醒'),
            subtitle: const Text('截止时提醒，省电模式下可能延迟'),
            value: s.notifications,
            onChanged: setNotifications,
          ),
          ListTile(
            key: const Key('notificationPermission'),
            contentPadding: EdgeInsets.zero,
            leading: IconTile(
              reminders.notificationsGranted == true
                  ? Icons.notifications_active_outlined
                  : Icons.notifications_off_outlined,
            ),
            title: const Text('系统通知权限'),
            subtitle: Text(permissionText),
            trailing: _permissionBusy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.chevron_right),
            onTap: !reminders.supported || _permissionBusy
                ? null
                : reminders.notificationsGranted == true
                ? openNotificationSettings
                : requestNotifications,
          ),
        ],
      ),
      const SectionHeading('按优先级催办'),
      Panel(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        divided: true,
        children: [
          for (var p = 0; p < 4; p++)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: PriorityPill(p),
              title: Text('每 ${s.intervals[p]} 分钟 · 铃声 ${s.sounds[p]} 秒'),
              subtitle: Text('${s.limits[p]} 次未处理后静默'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => prioritySettings(p),
            ),
        ],
      ),
      const SectionHeading('免打扰与结算'),
      Panel(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        divided: true,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('夜间静默'),
            subtitle: const Text('静默结束后汇总一次，不补发整夜催办'),
            value: s.quiet,
            onChanged: (v) => update(() => s.quiet = v),
          ),
          if (s.quiet)
            Row(
              children: [
                Expanded(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('开始'),
                    subtitle: Text(minuteText(s.quietStart)),
                    onTap: () =>
                        pickTime('静默开始', s.quietStart, (v) => s.quietStart = v),
                  ),
                ),
                Expanded(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('结束'),
                    subtitle: Text(minuteText(s.quietEnd)),
                    onTap: () =>
                        pickTime('静默结束', s.quietEnd, (v) => s.quietEnd = v),
                  ),
                ),
              ],
            ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('每日结算提醒'),
            subtitle: Text('每天 ${minuteText(s.reviewAt)} · 仅保存偏好，暂不单独通知'),
            value: s.dailyReview,
            onChanged: (v) => update(() => s.dailyReview = v),
          ),
          if (s.dailyReview)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('结算时间'),
              trailing: Text(minuteText(s.reviewAt)),
              onTap: () =>
                  pickTime('每日结算时间', s.reviewAt, (v) => s.reviewAt = v),
            ),
        ],
      ),
      if (android) ...[
        const SectionHeading('桌面组件与后台'),
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          divided: true,
          children: [
            ListTile(
              key: const Key('openXiaomiIsland'),
              contentPadding: EdgeInsets.zero,
              leading: const IconTile(Icons.sensors_outlined),
              title: const Text('小米超级岛与 Root 测试'),
              subtitle: const Text('展示规则、测试通知和诊断日志'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => IslandPage(store: store),
                ),
              ),
            ),
            ListTile(
              key: const Key('addHomeWidget'),
              contentPadding: EdgeInsets.zero,
              leading: const IconTile(Icons.widgets_outlined),
              title: const Text('添加桌面组件'),
              subtitle: Text(
                '${_widgetCount == null ? '待办数与前三条优先任务' : '已添加 $_widgetCount 个 · 待办数与前三条优先任务'}\n长按桌面空白处 → 小组件 → 记得，也可点击此处添加',
              ),

              trailing: const Icon(Icons.add),
              onTap: _widgetBusy ? null : () => refreshHomeWidget(pin: true),
            ),
            ListTile(
              key: const Key('refreshHomeWidget'),
              contentPadding: EdgeInsets.zero,
              leading: const IconTile(Icons.refresh),
              title: const Text('刷新桌面组件'),
              subtitle: Text('最近更新 ${savedTime(_widgetUpdated)}'),
              onTap: _widgetBusy ? null : refreshHomeWidget,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const IconTile(Icons.battery_saver_outlined),
              title: const Text('系统电池设置（可选）'),
              subtitle: const Text('后台检查经常延迟时，可自行调整记得的后台运行限制'),
              onTap: openBatterySettings,
            ),
          ],
        ),

        const SizedBox(height: 10),
        const HintLine(
          '后台 AI 检查最短间隔 15 分钟，省电或休眠时可能推迟。打开应用会继续检查。',
          icon: Icons.info_outline_rounded,
        ),
        if (_backgroundStatus != null)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 23),
            child: HintLine('调度状态：$_backgroundStatus'),
          ),
      ],
      if (reminders.supported) ...[
        const SectionHeading('系统通知'),
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          divided: true,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const IconTile(Icons.settings_outlined),
              title: const Text('打开系统通知设置'),
              subtitle: const Text('调整通知渠道、声音和振动；返回后自动刷新授权状态'),
              onTap: openNotificationSettings,
            ),
          ],
        ),
      ],
      const SectionHeading('数据'),
      Panel(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        divided: true,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const IconTile(Icons.ios_share),
            title: const Text('导出备份'),
            onTap: () => backup(false),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const IconTile(Icons.download_outlined),
            title: const Text('导入备份'),
            onTap: () => backup(true),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const IconTile(Icons.troubleshoot),
            title: const Text('诊断与操作日志'),
            onTap: diagnostics,
          ),
        ],
      ),
      const SectionHeading('外观与交互'),
      Panel(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
        divided: false,
        children: [
          DropdownButtonFormField<String>(
            initialValue: s.theme,
            isExpanded: true,
            decoration: const InputDecoration(labelText: '主题'),
            items: [
              '跟随系统',
              '浅色',
              '深色',
            ].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
            onChanged: (v) => update(() => s.theme = v!),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('完成时触觉反馈'),
            value: s.haptics,
            onChanged: (v) => update(() => s.haptics = v),
          ),
        ],
      ),

      const SizedBox(height: 26),
      Text(
        '记得 0.2.9-beta.1+11\n@ Yanjie233',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ],
  );
}

class WidgetPreview extends StatelessWidget {
  final TaskStore store;
  const WidgetPreview({super.key, required this.store});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: const Text('组件预览')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('这是 App 内预览，尚未安装到系统桌面。预览里的完成按钮会操作真实任务。'),
          const SizedBox(height: 20),
          for (final spec in <(String, int)>[
            ('小号 · 当前第一件事', 1),
            ('中号 · 优先处理', 3),
            ('大号 · 今日清单', 8),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: Card(
                elevation: 0,
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.done_all_rounded,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              spec.$1,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          if (spec.$2 > 1)
                            IconButton(
                              tooltip: '快捷录入',
                              icon: const Icon(Icons.add_circle_outline),
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => TaskEditor(store: store),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (items(spec.$2).isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(12),
                          child: Text('没有待办，今天轻松一点'),
                        ),
                      for (final task in items(spec.$2))
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: PriorityPill(task.priority),
                          title: Text(
                            task.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(dateText(task.due)),
                          trailing: IconButton(
                            tooltip: '完成任务',
                            icon: const Icon(
                              Icons.check_circle_outline,
                              color: blue,
                            ),
                            onPressed: () {
                              final snapshot = task.clone();
                              store.settle(task, 'done');
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  duration: const Duration(seconds: 3),
                                  content: const Text('已完成'),
                                  action: SnackBarAction(
                                    label: '撤销',
                                    onPressed: () =>
                                        store.restoreSnapshot(snapshot),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
  List<Task> items(int size) {
    final all = store.pending;
    return (size == 8
            ? all
                  .where(
                    (t) =>
                        t.due != null &&
                        !dayOf(t.due!).isAfter(dayOf(DateTime.now())),
                  )
                  .toList()
            : all)
        .take(size)
        .toList();
  }
}
