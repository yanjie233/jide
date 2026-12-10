import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'domain.dart';
import 'task_editor.dart';
import 'live_preview.dart';
import 'main.dart' show blue, PriorityPill;

class SettingsPage extends StatefulWidget {
  final TaskStore store;
  const SettingsPage({super.key, required this.store});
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
    final server = TextEditingController(text: s.server),
        model = TextEditingController(text: s.model);
    final form = GlobalKey<FormState>();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('同步与 AI'),
        content: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('本版本仅保存连接偏好，尚未连接服务端。不会上传任务或伪造登录状态。'),
                const SizedBox(height: 20),
                TextFormField(
                  controller: server,
                  decoration: const InputDecoration(
                    labelText: '自托管服务器地址',
                    hintText: 'https://your-server.example',
                  ),
                  validator: (v) {
                    if (v == null || v.isEmpty) return null;
                    final u = Uri.tryParse(v);
                    return u == null ||
                            u.scheme != 'https' ||
                            u.host.isEmpty ||
                            u.userInfo.isNotEmpty
                        ? '请输入不含账号密码的 HTTPS 地址'
                        : null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: model,
                  decoration: const InputDecoration(labelText: '模型名称 / 可选'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              if (!form.currentState!.validate()) return;
              update(() {
                s.server = server.text.trim();
                s.model = model.text.trim();
              });
              Navigator.pop(ctx);
            },
            child: const Text('保存偏好'),
          ),
        ],
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 250));
    server.dispose();
    model.dispose();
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
        '记得 0.1.0 前端版\n任务 ${store.tasks.length} 条 / 待办 ${store.pending.length} 条\n本地保存：${store.storageError ?? '正常'}\n系统通知：未接入\nAPNs / 小米推送：未接入\n云同步 / AI：未接入\n小组件 / 实时活动：未接入\n\n${store.logs.join('\n')}';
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
              child: const Icon(
                Icons.done_all_rounded,
                color: Colors.white,
                size: 30,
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
                  Text('任务留在本机，不必登录就能记录', style: TextStyle(fontSize: 12)),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      section('提醒策略'),
      const Padding(
        padding: EdgeInsets.only(bottom: 8),
        child: Text(
          '下面的提醒偏好已保存；系统通知引擎尚未接入。',
          style: TextStyle(fontSize: 12, color: Colors.grey),
        ),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('启用任务提醒'),
        subtitle: const Text('当前仅保存偏好，不代表通知权限已获得'),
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
      const Divider(height: 30),
      section('实时展示与组件'),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('锁屏实时展示'),
        subtitle: const Text('iPhone 13 使用锁屏实时活动；本版未接入'),
        value: s.island,
        onChanged: (v) => update(() => s.island = v),
      ),
      DropdownButtonFormField<String>(
        initialValue: s.islandRule,
        decoration: const InputDecoration(labelText: '展示范围'),
        items: [
          '仅紧急和重要',
          '所有待办',
        ].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
        onChanged: (v) => update(() => s.islandRule = v!),
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('提前展示'),
        trailing: Text('${s.islandHours} 小时'),
        onTap: () async {
          final n = await number('截止前多少小时展示', s.islandHours, 0, 168);
          if (n != null) update(() => s.islandHours = n);
        },
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('组件预览'),
        subtitle: const Text('查看小、中、大尺寸的任务展示'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => WidgetPreview(store: store)),
        ),
      ),
      const Divider(height: 30),
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('实时展示预览'),
        subtitle: const Text('紧凑态、展开态、倒计时与快捷结算'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => LivePreview(store: store)),
        ),
      ),
      section('连接与数据'),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.cloud_off_outlined),
        title: const Text('本地模式'),
        subtitle: Text(s.server.isEmpty ? '云同步与 AI 尚未连接' : '已保存服务器地址，尚未建立连接'),
        trailing: const Icon(Icons.chevron_right),
        onTap: connection,
      ),
      DropdownButtonFormField<String>(
        initialValue: s.notifyDevice,
        decoration: const InputDecoration(labelText: '跨端提醒偏好 / 待接入'),
        items: [
          '本机提醒',
          '仅主设备提醒',
          '所有设备提醒',
        ].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
        onChanged: (v) => update(() => s.notifyDevice = v!),
      ),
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
        '记得 0.1.0 · 本地前端版\n@ Yanjie233',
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
