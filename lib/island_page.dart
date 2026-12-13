import 'package:flutter/services.dart';
import 'package:jide_island/jide_island.dart';
import 'package:material_ui/material_ui.dart';

import 'domain.dart';
import 'island_service.dart';
import 'local_reminders.dart';

class IslandPage extends StatefulWidget {
  final TaskStore store;
  const IslandPage({super.key, required this.store});
  @override
  State<IslandPage> createState() => _IslandPageState();
}

class _IslandPageState extends State<IslandPage> with WidgetsBindingObserver {
  Map<String, dynamic> data = {};
  bool busy = false;
  String? error;
  Settings get settings => widget.store.settings;
  bool get testSupported => ((data['sdk'] as num?)?.toInt() ?? 0) >= 26;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !busy) refresh();
  }

  Future<void> refresh() async {
    try {
      final result = await JideIsland.call('diagnostics');
      if (mounted) {
        setState(() {
          data = result;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = '读取失败：$e');
    }
  }

  Future<void> action(String method) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final result = await JideIsland.call(method);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(result['message']?.toString() ?? '操作完成')),
        );
      }
      await refresh();
    } catch (e) {
      if (mounted) setState(() => error = '调用失败：$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save(void Function() change) async {
    setState(change);
    await widget.store.persist();
    await widget.store.flush();
    await IslandService.synchronize(widget.store.tasks, settings);
    await refresh();
  }

  String state(dynamic value) => value == true
      ? '允许'
      : value == false
      ? '未允许'
      : '未知 / 接口不可用';
  String get report =>
      '''记得 0.2.5+7 · 小米超级岛诊断
设备：${data['manufacturer']} ${data['model']}
Android：${data['android']} (SDK ${data['sdk']})
HyperOS：${data['hyperOS']} / MIUI：${data['miui']}
岛功能属性：${data['islandFeature']}
焦点协议：${data['focusProtocol']}
系统通知：${state(data['notificationsAllowed'])}
焦点权限 canShowFocus：${state(data['focusAllowed'])}
焦点查询详情：${data['focusError'] ?? '正常'}
超级岛渠道 importance：${data['channelImportance'] ?? '尚未创建'}
Android 实时更新权限：${state(data['promotedAllowed'])}
Root：${data['rootStatus'] ?? '尚未检测'}
Root 返回：${data['rootOutput'] ?? ''}
活动岛通知：${data['activeNotifications'] ?? 0}
携带焦点参数：${data['activeHasFocusPayload']}
自动更新：${data['status'] ?? '等待检测'}
桥接诊断：${IslandService.lastError ?? '正常'}
${error ?? ''}

${data['logs'] ?? ''}''';
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('小米超级岛'),
      actions: [
        IconButton(
          onPressed: busy ? null : refresh,
          icon: const Icon(Icons.refresh),
          tooltip: '刷新状态',
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('临近截止的待办可通过本机通知进入小米焦点通知 / 超级岛。系统支持、通知权限和小米焦点权限都会影响结果。'),
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('自动显示任务岛'),
          subtitle: const Text('遵循任务优先级、截止窗口与夜间静默；完成或删除后撤下'),
          value: settings.island,
          onChanged: busy ? null : (v) => save(() => settings.island = v),
        ),
        DropdownButtonFormField<String>(
          initialValue: settings.islandRule == '所有待办' ? '所有待办' : '仅紧急和重要',
          decoration: const InputDecoration(labelText: '显示任务'),
          items: [
            '仅紧急和重要',
            '所有待办',
          ].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
          onChanged: busy ? null : (v) => save(() => settings.islandRule = v!),
        ),
        const SizedBox(height: 12),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('截止前进入展示'),
          subtitle: Text('${settings.islandHours} 小时'),
          trailing: const Icon(Icons.tune),
          onTap: busy
              ? null
              : () async {
                  final value = await showDialog<int>(
                    context: context,
                    builder: (ctx) => SimpleDialog(
                      title: const Text('提前多久显示'),
                      children: [0, 1, 2, 6, 12, 24]
                          .map(
                            (v) => SimpleDialogOption(
                              onPressed: () => Navigator.pop(ctx, v),
                              child: Text(v == 0 ? '到期时' : '$v 小时'),
                            ),
                          )
                          .toList(),
                    ),
                  );
                  if (value != null && mounted) {
                    await save(() => settings.islandHours = value);
                  }
                },
        ),
        const Divider(height: 28),
        Text('系统检测', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Text(
          '${data['manufacturer'] ?? '检测中'} ${data['model'] ?? ''} · ${data['hyperOS'] ?? ''}\n焦点协议：${data['focusProtocol'] ?? '未知'} · 岛属性：${data['islandFeature'] ?? '未知'}\n系统通知：${state(data['notificationsAllowed'])}\n焦点权限：${state(data['focusAllowed'])}\n${data['status'] ?? ''}',
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: busy
              ? null
              : () async {
                  await LocalReminderService.instance
                      .openNotificationSettings();
                },
          icon: const Icon(Icons.notifications_outlined),
          label: const Text('打开系统通知设置'),
        ),
        if (data['sdk'] is num && !testSupported)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              '测试通知需要 Android 8.0 及以上；当前系统无法保证 60 秒自动清除。Root 检测仍可使用。',
            ),
          ),
        FilledButton.icon(
          key: const Key('islandTest'),
          onPressed: busy || !testSupported ? null : () => action('test'),
          icon: const Icon(Icons.play_arrow),
          label: const Text('发送普通超级岛测试'),
        ),
        const Divider(height: 28),
        Text('本地 Root 测试', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        const Text(
          'Android 8.0 及以上可发送 Root 测试：点击后向手机上的 root 管理器申请权限，在本地通过系统通知服务发送同样的岛参数，60 秒后消失。拿到 uid=0 或提交成功，都不能证明小米白名单已放行。',
        ),
        const SizedBox(height: 8),
        Text(data['rootStatus']?.toString() ?? '尚未检测 Root'),
        OutlinedButton.icon(
          key: const Key('islandRootCheck'),
          onPressed: busy ? null : () => action('rootCheck'),
          icon: const Icon(Icons.admin_panel_settings_outlined),
          label: const Text('检测并申请 Root'),
        ),
        OutlinedButton.icon(
          key: const Key('islandRootTest'),
          onPressed: busy || !testSupported ? null : () => action('rootTest'),
          icon: const Icon(Icons.science_outlined),
          label: const Text('使用 Root 发送测试'),
        ),
        if (busy)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Column(
              children: [
                LinearProgressIndicator(),
                SizedBox(height: 8),
                Text('正在执行；Root 授权最多等待约 25 秒'),
              ],
            ),
          ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text(
            '若只能在通知栏看到测试：系统可能尚未放行应用。HyperCeiler 等 LSPosed 模块可调整焦点通知校验，但需要模块对当前 ROM 适配；诊断日志可用于确定下一步。',
            style: TextStyle(fontSize: 12),
          ),
        ),
        TextButton(
          onPressed: busy ? null : () => action('clear'),
          child: const Text('清除岛与测试通知'),
        ),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        const Divider(height: 28),
        Row(
          children: [
            Expanded(
              child: Text(
                '诊断与操作日志',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            TextButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: report));
                if (context.mounted) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(const SnackBar(content: Text('超级岛诊断已复制')));
                }
              },
              icon: const Icon(Icons.copy),
              label: const Text('复制全部'),
            ),
          ],
        ),
        SelectableText(report, style: const TextStyle(fontSize: 12)),
      ],
    ),
  );
}
