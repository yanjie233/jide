import 'package:flutter/services.dart';
import 'package:jide_island/jide_island.dart';
import 'package:material_ui/material_ui.dart';

import 'domain.dart';
import 'design.dart';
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
      '''记得 0.2.7+9 · 小米超级岛诊断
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

  Widget checkLine(String field, dynamic value) {
    final color = value == true
        ? priorityInk(context, 2)
        : value == false
        ? priorityInk(context, 1)
        : Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(child: Text(field)),
          Flexible(
            child: Text(
              state(value),
              style: TextStyle(color: color, fontWeight: FontWeight.w600),
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );
  }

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

    body: PageFrame(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            divided: false,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('自动显示任务岛'),
                subtitle: const Text('多项待办显示总数，展开通知后可查看全部。'),
                value: settings.island,
                onChanged: busy ? null : (v) => save(() => settings.island = v),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: settings.islandRule == '所有待办' ? '所有待办' : '仅紧急和重要',
                decoration: const InputDecoration(labelText: '显示任务'),
                items: ['仅紧急和重要', '所有待办']
                    .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                    .toList(),
                onChanged: busy
                    ? null
                    : (v) => save(() => settings.islandRule = v!),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('显示时间'),
                subtitle: Text(
                  settings.islandHours == 0
                      ? '到期时'
                      : '提前 ${settings.islandHours} 小时',
                ),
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
            ],
          ),

          const SizedBox(height: 10),
          const HintLine(
            '遵循优先级与夜间静默。系统支持、通知权限和小米焦点权限都会影响显示。',
            icon: Icons.info_outline_rounded,
          ),
          const SectionHeading('系统检测'),
          Panel(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                [
                  data['manufacturer'] ?? '检测中',
                  data['model'],
                  data['hyperOS'],
                ].where((v) => v != null && v.toString().isNotEmpty).join(' '),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              HintLine(
                '焦点协议 ${data['focusProtocol'] ?? '未知'} · 岛属性 ${data['islandFeature'] ?? '未知'}',
              ),
              const Divider(height: 18),
              checkLine('系统通知', data['notificationsAllowed']),
              checkLine('焦点权限', data['focusAllowed']),
              if (data['status']?.toString().isNotEmpty == true)
                HintLine(data['status'].toString()),
              const SizedBox(height: 14),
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
              const SizedBox(height: 8),
              FilledButton.icon(
                key: const Key('islandTest'),
                onPressed: busy || !testSupported ? null : () => action('test'),
                icon: const Icon(Icons.play_arrow),
                label: const Text('发送普通超级岛测试'),
              ),
            ],
          ),
          const SectionHeading('本地 Root 测试'),
          Panel(
            padding: const EdgeInsets.all(16),
            children: [
              Text(data['rootStatus']?.toString() ?? '尚未检测 Root'),

              const SizedBox(height: 8),
              const HintLine(
                '仅在你点击下方按钮后申请 Root。测试通知将在 60 秒后清除。授权或提交成功仍需在小米手机上确认显示效果。',
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                key: const Key('islandRootCheck'),
                onPressed: busy ? null : () => action('rootCheck'),
                icon: const Icon(Icons.admin_panel_settings_outlined),
                label: const Text('检测并申请 Root'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('islandRootTest'),
                onPressed: busy || !testSupported
                    ? null
                    : () => action('rootTest'),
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

              const SizedBox(height: 10),
              const HintLine('如果只显示普通通知，请检查系统焦点权限和 ROM 支持情况。'),
              TextButton(
                onPressed: busy ? null : () => action('clear'),
                child: const Text('清除岛与测试通知'),
              ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
          SectionHeading(
            '诊断与操作日志',
            trailing: TextButton.icon(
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
          ),
          Panel(
            padding: const EdgeInsets.all(14),
            children: [
              SelectableText(
                report,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(height: 1.65),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
