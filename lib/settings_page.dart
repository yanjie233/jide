import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'domain.dart';
import 'cloud_controller.dart';
import 'connection_page.dart';
import 'local_reminders.dart';
import 'task_editor.dart';
import 'main.dart' show blue, PriorityPill;

class SettingsPage extends StatefulWidget {
  final TaskStore store;
  final CloudController? cloud;
  const SettingsPage({super.key, required this.store, this.cloud});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  TaskStore get store => widget.store;
  Settings get s => store.settings;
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
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  title: Text(
                    '${priorities[p]}任务',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: const Text('系统通知接入后使用这些设置'),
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
                  subtitle: const Text('苹果震动遵循系统设置'),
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
                  subtitle: const Text('接入通知后生效'),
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
                    style: TextStyle(fontSize: 12, color: Colors.grey),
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
                    minLines: 6,
                    maxLines: 10,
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
    final text =
        '记得 0.2.0\n任务 ${store.tasks.length} 条 / 待办 ${store.pending.length} 条\n本地保存：${store.storageError ?? '正常'}\n本机通知：${LocalReminderService.instance.lastError ?? '已接入，实际提醒受系统权限限制'}\n云端同步：${widget.cloud?.label ?? '未初始化'}\n同步详情：${widget.cloud?.error ?? '正常'}\nAI：${s.aiMode} / 超时 ${s.aiTimeoutSeconds} 秒\nAPNs / 小米推送 / 系统组件：未接入\n\n${store.logs.join('\n')}';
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
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
    children: [
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: blue,
                borderRadius: BorderRadius.circular(14),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.asset(
                  'assets/branding/jide-mark.png',
                  width: 48,
                  height: 48,
                ),
              ),
            ),
            const SizedBox(width: 14),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '记得',
                    style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
                  ),
                  Text('本地记录，联网后自动同步', style: TextStyle(fontSize: 12)),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.cloud_outlined),
        title: const Text('云端同步与 AI'),
        subtitle: Text(
          widget.cloud?.paired == true
              ? '${widget.cloud!.label} · ${s.aiMode == 'off' ? '本地解析' : 'AI 录入'}'
              : '配对云端、配置 AI 与超时',
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: connection,
      ),
      section('提醒策略'),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('启用任务提醒'),
        subtitle: const Text('本机通知接入后，在截止和催办时间提示'),
        value: s.notifications,
        onChanged: (v) => update(() => s.notifications = v),
      ),
      for (var p = 0; p < 4; p++)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: PriorityPill(p),
          title: Text('每 ${s.intervals[p]} 分钟 · 铃声 ${s.sounds[p]} 秒'),
          subtitle: Text('连续 ${s.limits[p]} 次未处理后静默'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => prioritySettings(p),
        ),
      const Divider(height: 30),
      section('免打扰与结算'),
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
        subtitle: Text('每天 ${minuteText(s.reviewAt)} · 需要接入系统通知'),
        value: s.dailyReview,
        onChanged: (v) => update(() => s.dailyReview = v),
      ),
      if (s.dailyReview)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('结算时间'),
          trailing: Text(minuteText(s.reviewAt)),
          onTap: () => pickTime('每日结算时间', s.reviewAt, (v) => s.reviewAt = v),
        ),
      section('数据'),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.ios_share),
        title: const Text('导出备份'),
        onTap: () => backup(false),
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.download_outlined),
        title: const Text('导入备份'),
        onTap: () => backup(true),
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.troubleshoot),
        title: const Text('诊断与操作日志'),
        onTap: diagnostics,
      ),
      const Divider(height: 30),
      section('外观与交互'),
      DropdownButtonFormField<String>(
        initialValue: s.theme,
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
      const SizedBox(height: 26),
      const Text(
        '记得 0.2.0 · 本地与云端\n@ Yanjie233',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 12, color: Colors.grey),
      ),
    ],
  );
  Widget section(String title) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Text(
      title,
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
    ),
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
                          const Icon(Icons.done_all_rounded, color: blue),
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
