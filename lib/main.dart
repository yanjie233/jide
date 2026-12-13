import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'domain.dart';
import 'task_editor.dart';
import 'settings_page.dart';
import 'task_effects.dart';
import 'local_reminders.dart';
import 'cloud_controller.dart';
import 'connection_page.dart';
import 'android_background.dart';

const blue = Color(0xFF2854D8);
const priorityColors = [
  Color(0xFFCC3448),
  Color(0xFFB56A12),
  Color(0xFF287A78),
  Color(0xFF68788E),
];
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = TaskStore();
  await store.load();
  await LocalReminderService.instance.initialize();
  await LocalReminderService.instance.synchronize(store.tasks, store.settings);
  final cloud = CloudController(store);
  await cloud.initialize();
  runApp(JideApp(store: store, cloud: cloud));
  unawaited(initializeBackgroundPolling());
}

class JideApp extends StatelessWidget {
  final TaskStore store;
  final CloudController? cloud;
  const JideApp({super.key, required this.store, this.cloud});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => MaterialApp(
      debugShowCheckedModeBanner: false,
      title: '记得',
      locale: const Locale('zh', 'CN'),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
      themeMode: store.settings.theme == '深色'
          ? ThemeMode.dark
          : store.settings.theme == '浅色'
          ? ThemeMode.light
          : ThemeMode.system,
      theme: makeTheme(Brightness.light),
      darkTheme: makeTheme(Brightness.dark),
      home: HomePage(store: store, cloud: cloud),
    ),
  );
}

ThemeData makeTheme(Brightness b) {
  final scheme = ColorScheme.fromSeed(seedColor: blue, brightness: b);
  final bg = b == Brightness.light
      ? const Color(0xFFF5F7FC)
      : const Color(0xFF10141D);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      surfaceTintColor: Colors.transparent,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLow,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      indicatorColor: Color(0x222854D8),
    ),
  );
}

class HomePage extends StatefulWidget {
  final TaskStore store;
  final CloudController? cloud;
  const HomePage({super.key, required this.store, this.cloud});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  int tab = 0, filter = 0;
  String query = '', historyFilter = '全部';
  bool searching = false, tutorialQueued = false, quickBusy = false;
  final cancelling = <String>{};
  final cancelTimers = <String, Timer>{};
  final cancelCommits = <String, VoidCallback>{};
  final quick = TextEditingController(), search = TextEditingController();
  Timer? timer, deviceRefresh;
  TaskStore get store => widget.store;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.cloud?.addListener(cloudChanged);
    store.addListener(storeChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final granted = await LocalReminderService.instance
          .ensureStartupPermission();
      if (!mounted) return;
      if (!granted && LocalReminderService.instance.supported) {
        message('通知未开启，无法收到任务提醒；可在设置中授权');
      }
      await refreshDeviceState();
    });
    timer = Timer.periodic(const Duration(seconds: 30), (_) {
      store.tickRecurrences(DateTime.now());
      LocalReminderService.instance.synchronize(store.tasks, store.settings);
      if (mounted) setState(() {});
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    widget.cloud?.setForeground(state == AppLifecycleState.resumed);
    if (state == AppLifecycleState.resumed) unawaited(refreshDeviceState());
  }

  Future<void> refreshDeviceState() async {
    await store.reload();
    if (!mounted) return;
    store.tickRecurrences(DateTime.now());
    await LocalReminderService.instance.refreshPermissionStatus();
    await widget.cloud?.pollAiJobs();
    if (store.settings.autoSync) await widget.cloud?.sync();
    if (!mounted) return;
    await LocalReminderService.instance.synchronize(
      store.tasks,
      store.settings,
    );
    await updateHomeWidget(store);
    if (mounted) setState(() {});
  }

  void storeChanged() {
    deviceRefresh?.cancel();
    deviceRefresh = Timer(const Duration(milliseconds: 350), () async {
      if (!mounted) return;
      await store.flush();
      await LocalReminderService.instance.synchronize(
        store.tasks,
        store.settings,
      );
      await updateHomeWidget(store);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.cloud?.removeListener(cloudChanged);
    store.removeListener(storeChanged);
    deviceRefresh?.cancel();
    timer?.cancel();
    for (final timer in cancelTimers.values) {
      timer.cancel();
    }
    for (final commit in cancelCommits.values) {
      commit();
    }
    quick.dispose();
    search.dispose();
    super.dispose();
  }

  void cloudChanged() {
    if (!mounted) return;
    setState(() {});
    final notice = widget.cloud?.notice;
    if (notice != null) {
      widget.cloud?.notice = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) message(notice);
      });
    }
    if (widget.cloud?.status == CloudStatus.synced) {
      LocalReminderService.instance.synchronize(store.tasks, store.settings);
    }
  }

  Future<void> manualSync() async {
    final cloud = widget.cloud;
    if (cloud == null || !cloud.paired) {
      if (cloud != null) {
        await Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => ConnectionPage(store: store, cloud: cloud),
          ),
        );
      } else {
        message('请打开设置配置云端连接');
      }
      return;
    }
    await cloud.sync();
    if (mounted) message(cloud.error ?? '已同步');
  }

  void message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> editor([Task? task]) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => TaskEditor(store: store, task: task),
      ),
    );
  }

  void complete(Task task, [String status = 'done']) {
    final snapshot = task.clone();
    store.settle(task, status);
    LocalReminderService.instance.synchronize(store.tasks, store.settings);
    if (store.settings.haptics) HapticFeedback.mediumImpact();
    LocalReminderService.instance.synchronize(store.tasks, store.settings);
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 3),
        content: Text(
          status == 'done' ? '已完成「${task.title}」' : '已放弃「${task.title}」',
        ),
        action: SnackBarAction(
          label: '撤销',
          onPressed: () => store.restoreSnapshot(snapshot),
        ),
      ),
    );
  }

  void queueTutorial() {
    if (tutorialQueued ||
        store.settings.swipeTutorialSeen ||
        store.pending.isEmpty ||
        tab != 0) {
      return;
    }
    tutorialQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || tab != 0 || ModalRoute.of(context)?.isCurrent != true) {
        tutorialQueued = false;
        return;
      }
      final result = await showSwipeTutorial(context);
      if (!mounted || result != true) {
        tutorialQueued = false;
        return;
      }
      store.settings.swipeTutorialSeen = true;
      await store.persist();
      tutorialQueued = false;
    });
  }

  Future<void> cancelTask(Task task) async {
    if (cancelling.contains(task.id) || !task.pending) return;
    var keep = true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, change) => AlertDialog(
          title: const Text('取消任务？'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(task.title),
              const SizedBox(height: 12),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('保留该任务记录'),
                subtitle: Text(keep ? '取消后可在历史记录中查看或恢复' : '记错了，彻底删除这条任务和操作记录'),
                value: keep,
                onChanged: (v) => change(() => keep = v ?? true),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('返回'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(keep ? '确认取消' : '彻底删除'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted || !task.pending) return;
    final snapshot = task.clone();
    cancelCommits[task.id] = () {
      if (keep) {
        store.settle(task, 'cancelled');
      } else {
        store.deleteTask(task);
      }
      LocalReminderService.instance.synchronize(store.tasks, store.settings);
    };
    setState(() => cancelling.add(task.id));
    cancelTimers[task.id] = Timer(const Duration(milliseconds: 850), () {
      cancelTimers.remove(task.id);
      cancelCommits.remove(task.id)?.call();
      if (!mounted) return;
      setState(() => cancelling.remove(task.id));
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 3),
          content: Text(keep ? '已取消，记录已保留' : '已删除任务记录'),
          action: SnackBarAction(
            label: '撤销',
            onPressed: () => store.restoreSnapshot(snapshot),
          ),
        ),
      );
    });
  }

  Future<void> snooze(Task task) async {
    final now = DateTime.now();
    var tonight = DateTime(now.year, now.month, now.day, 20);
    if (!tonight.isAfter(now)) {
      tonight = DateTime(now.year, now.month, now.day + 1, 20);
    }
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text(
                '稍后提醒',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text('只调整提醒时间，原截止时间保留'),
            ),
            for (final option in <(String, DateTime)>[
              ('15 分钟后', now.add(const Duration(minutes: 15))),
              ('1 小时后', now.add(const Duration(hours: 1))),
              ('今晚 20:00', tonight),
              ('明天 09:00', DateTime(now.year, now.month, now.day + 1, 9)),
            ])
              ListTile(
                leading: const Icon(Icons.snooze_rounded),
                title: Text(option.$1),
                trailing: Text(dateText(option.$2)),
                onTap: () {
                  store.snooze(task, option.$2);
                  LocalReminderService.instance.synchronize(
                    store.tasks,
                    store.settings,
                  );
                  Navigator.pop(ctx);
                  message('已设为${dateText(option.$2)}提醒');
                },
              ),
            ListTile(
              leading: const Icon(Icons.edit_calendar_outlined),
              title: const Text('修改截止时间'),
              onTap: () {
                Navigator.pop(ctx);
                editor(task);
              },
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  void detail(Task task) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  PriorityPill(task.priority),
                  const Spacer(),
                  IconButton(
                    tooltip: '编辑任务',
                    onPressed: () {
                      Navigator.pop(ctx);
                      editor(task);
                    },
                    icon: const Icon(Icons.edit_outlined),
                  ),
                ],
              ),
              Text(
                task.title,
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (task.anchor.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    task.anchor,
                    style: const TextStyle(fontSize: 17),
                  ),
                ),
              if (task.note.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: SelectableText(task.note),
                ),
              const SizedBox(height: 16),
              info('截止时间', dateText(task.due)),
              info(
                '下一次提醒',
                task.fused ? '已熔断，等待手动恢复' : dateText(task.nextReminder),
              ),
              info('提醒频率', '每 ${task.effectiveInterval(store.settings)} 分钟'),
              info('当前催办', '${task.reminders} 次'),
              info('重复', task.repeat),
              if (task.pending)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.pop(ctx);
                            snooze(task);
                          },
                          icon: const Icon(Icons.snooze),
                          label: const Text('稍后提醒'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: () {
                            Navigator.pop(ctx);
                            editor(task);
                          },
                          child: const Text('编辑任务'),
                        ),
                      ),
                    ],
                  ),
                ),
              if (task.pending)
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    complete(task);
                  },
                  icon: const Icon(Icons.check),
                  label: const Text('完成任务'),
                ),
              if (task.pending)
                TextButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    cancelTask(task);
                  },
                  icon: const Icon(Icons.block, size: 18),
                  label: const Text('放弃 / 取消这件事'),
                ),
              if (!task.pending)
                FilledButton(
                  onPressed: () {
                    store.reopen(task);
                    Navigator.pop(ctx);
                  },
                  child: const Text('恢复为待办'),
                ),
              const Divider(height: 32),
              const Text('操作记录', style: TextStyle(fontWeight: FontWeight.bold)),
              for (final event in task.events.reversed.take(12))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(event['type'] as String),
                  subtitle: Text(dateText(readDate(event['at']))),
                ),
              if (task.original.isNotEmpty)
                Text(
                  '最初记下：${task.original}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget info(String name, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      children: [
        Text(
          name,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const Spacer(),
        Flexible(child: Text(value, textAlign: TextAlign.end)),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) {
    queueTutorial();
    final width = MediaQuery.sizeOf(context).width;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          ['记得', '复盘', '设置'][tab],
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 26),
        ),
        actions: [
          if (tab == 0)
            IconButton(
              key: const Key('cloudSync'),
              tooltip: widget.cloud?.label ?? '同步失败',
              onPressed: manualSync,
              icon: widget.cloud?.status == CloudStatus.syncing
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      widget.cloud?.status == CloudStatus.synced
                          ? Icons.cloud_done_outlined
                          : Icons.cloud_off_outlined,
                      color: widget.cloud?.status == CloudStatus.synced
                          ? priorityColors[2]
                          : priorityColors[0],
                    ),
            ),
          if (tab == 0)
            IconButton(
              tooltip: '搜索任务',
              onPressed: () => setState(() {
                searching = !searching;
                if (!searching) {
                  query = '';
                  search.clear();
                }
              }),
              icon: Icon(searching ? Icons.search_off : Icons.search),
            ),
          if (tab == 0)
            IconButton(
              tooltip: '历史记录',
              onPressed: history,
              icon: const Icon(Icons.history_rounded),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: tab == 0
              ? tasksPage()
              : tab == 1
              ? reviewPage()
              : SettingsPage(store: store, cloud: widget.cloud),
        ),
      ),
      bottomNavigationBar: AnimatedPadding(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (tab == 0)
              Container(
                padding: EdgeInsets.fromLTRB(
                  width > 800 ? (width - 720) / 2 : 16,
                  10,
                  width > 800 ? (width - 720) / 2 : 16,
                  6,
                ),
                color: Theme.of(context).colorScheme.surface,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('quickInput'),
                        controller: quick,
                        enabled: !quickBusy,
                        minLines: 1,
                        maxLines: 3,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => quickSave(),
                        decoration: const InputDecoration(
                          hintText: '一句话记下',
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 13,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      key: const Key('quickSave'),
                      tooltip: '立即保存',
                      onPressed: quickBusy ? null : quickSave,
                      icon: quickBusy
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.arrow_upward_rounded),
                    ),
                    IconButton(
                      tooltip: '详细录入',
                      onPressed: () => editor(),
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ],
                ),
              ),
            if (MediaQuery.viewInsetsOf(context).bottom == 0)
              NavigationBar(
                selectedIndex: tab,
                onDestinationSelected: (v) => setState(() => tab = v),
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.checklist_rounded),
                    label: '待办',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.insights_rounded),
                    label: '复盘',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.tune_rounded),
                    label: '设置',
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Future<void> quickSave() async {
    if (quickBusy || quick.text.trim().isEmpty) return;
    if (quick.text.length > 2000) {
      message('快录最多输入 2000 字，长内容请放入备注');
      return;
    }
    final text = quick.text.trim();
    setState(() => quickBusy = true);
    FocusScope.of(context).unfocus();
    try {
      final cloud = widget.cloud;
      final result = cloud == null
          ? QuickSaveResult(store.addQuick(text))
          : await cloud.addQuick(text);
      await store.persist();
      unawaited(
        LocalReminderService.instance.synchronize(store.tasks, store.settings),
      );
      if (!mounted) return;
      quick.clear();
      final t = result.task;
      message(
        result.fallback ??
            (result.pendingAI
                ? '已保存，云端 AI 正在识别，完成后会自动更新'
                : t.due == null
                ? '已保存，尚未设置截止时间'
                : '${result.usedAI ? 'AI 已识别并保存' : '已保存'}，截止${dateText(t.due)}'),
      );
    } catch (_) {
      if (mounted) message('保存失败，请保留输入内容并重试');
    } finally {
      if (mounted) setState(() => quickBusy = false);
    }
  }

  Widget tasksPage() {
    final now = DateTime.now(), all = store.pending;
    var list = all
        .where(
          (t) =>
              query.isEmpty ||
              '${t.title} ${t.anchor} ${t.note}'.toLowerCase().contains(
                query.toLowerCase(),
              ),
        )
        .toList();
    if (filter == 1) {
      list = list
          .where((t) => t.due != null && !dayOf(t.due!).isAfter(dayOf(now)))
          .toList();
    }
    if (filter == 2) list = list.where((t) => t.overdue(now)).toList();
    if (filter == 3) list = list.where((t) => t.priority <= 1).toList();
    if (filter == 4) list = list.where((t) => t.due == null).toList();
    final doneToday = store.tasks
        .where(
          (t) =>
              t.status == 'done' &&
              t.settledAt != null &&
              dayOf(t.settledAt!) == dayOf(now),
        )
        .length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        if (store.storageError != null)
          MaterialBanner(
            content: Text(store.storageError!),
            actions: [
              TextButton(
                onPressed: () => store.persist(),
                child: const Text('重试保存'),
              ),
            ],
          ),
        if (searching)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextField(
              controller: search,
              autofocus: true,
              onChanged: (v) => setState(() => query = v),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: '搜索标题、行动锚点和备注',
              ),
            ),
          ),
        Text(
          '${now.month}月${now.day}日  星期${'一二三四五六日'[now.weekday - 1]}',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 8),
        Text(
          all.isEmpty ? '留点空间给今天' : '把重要的事，记在眼前',
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(child: stat('${all.length}', '件待办', blue)),
            Expanded(
              child: stat(
                '${all.where((t) => t.overdue(now)).length}',
                '件已超时',
                priorityColors[0],
              ),
            ),
            Expanded(child: stat('$doneToday', '件今日完成', priorityColors[2])),
          ],
        ),
        const SizedBox(height: 20),

        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final entry in ['全部', '今天', '超时', '高优先'].asMap().entries)
                    ChoiceChip(
                      label: Text(entry.value),
                      selected: filter == entry.key,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => filter = entry.key),
                    ),
                ],
              ),
            ),
            PopupMenuButton<int>(
              tooltip: '筛选任务',
              initialValue: filter,
              onSelected: (value) => setState(() => filter = value),
              icon: Icon(
                Icons.filter_list_rounded,
                color: filter == 4
                    ? Theme.of(context).colorScheme.primary
                    : null,
              ),
              itemBuilder: (_) => [
                for (final entry in [
                  '全部',
                  '今天',
                  '超时',
                  '高优先',
                  '无时间',
                ].asMap().entries)
                  CheckedPopupMenuItem<int>(
                    value: entry.key,
                    checked: filter == entry.key,
                    child: Text(entry.value),
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 48),
            child: Column(
              children: [
                Icon(
                  query.isEmpty
                      ? Icons.playlist_add_check_circle_outlined
                      : Icons.search_off,
                  size: 60,
                  color: Theme.of(context).colorScheme.outline,
                ),
                const SizedBox(height: 14),
                Text(
                  query.isEmpty ? '这里暂时没有任务' : '没有找到匹配的任务',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                const Text('在下方记一句话，或打开详细录入'),
              ],
            ),
          ),
        for (final task in list) taskCard(task),
        if (list.isNotEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text(
              '向右滑动到底完成 · 点击卡片查看详情',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ),
      ],
    );
  }

  Widget stat(String value, String label, Color color) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        value,
        style: TextStyle(
          fontSize: 31,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
      Text(label, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
  Widget taskCard(Task task, {bool historical = false}) {
    final overdue = task.overdue(DateTime.now());
    final content = Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: overdue
              ? priorityColors[0].withValues(alpha: .35)
              : Theme.of(context).colorScheme.outlineVariant
                    .withValues(alpha: .45),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => detail(task),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
          child: Row(
            children: [
              Container(
                width: 4,
                height: 48,
                decoration: BoxDecoration(
                  color: priorityColors[task.priority],
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        PriorityPill(task.priority),
                        if (task.pinned)
                          const Padding(
                            padding: EdgeInsets.only(left: 8),
                            child: Icon(Icons.push_pin, size: 14, color: blue),
                          ),
                        if (task.repeat != '不重复')
                          const Padding(
                            padding: EdgeInsets.only(left: 6),
                            child: Icon(Icons.repeat, size: 15),
                          ),
                        if (task.fused)
                          const Padding(
                            padding: EdgeInsets.only(left: 6),
                            child: Text('已熔断', style: TextStyle(fontSize: 11)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      task.title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (task.anchor.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          task.anchor,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    const SizedBox(height: 7),
                    Text(
                      historical
                          ? '${task.status == 'done' ? '已完成' : '已放弃'} · ${dateText(task.settledAt)}'
                          : '${dateText(task.due)}${overdue ? ' · 已超时 ${overdueText(task)}' : ''}',
                      style: TextStyle(
                        color: overdue
                            ? priorityColors[0]
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                    if (task.nextReminder != null &&
                        task.nextReminder != task.due)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '稍后提醒：${dateText(task.nextReminder)}',
                          style: const TextStyle(fontSize: 12, color: blue),
                        ),
                      ),
                  ],
                ),
              ),
              if (!historical)
                PopupMenuButton<String>(
                  tooltip: '任务操作',
                  onSelected: (v) {
                    if (cancelling.contains(task.id)) return;
                    if (v == 'pin') {
                      task.pinned = !task.pinned;
                      task.event(task.pinned ? '置顶' : '取消置顶');
                      store.persist();
                    }
                    if (v == 'edit') editor(task);
                    if (v == 'snooze') snooze(task);
                    if (v == 'cancel') cancelTask(task);
                    if (v == 'done') complete(task);
                    if (v == 'resume') {
                      store.snooze(
                        task,
                        DateTime.now().add(
                          Duration(
                            minutes: task.effectiveInterval(store.settings),
                          ),
                        ),
                      );
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'done', child: Text('完成任务')),
                    PopupMenuItem(
                      value: 'pin',
                      child: Text(task.pinned ? '取消置顶' : '置顶'),
                    ),
                    const PopupMenuItem(value: 'snooze', child: Text('稍后提醒')),
                    const PopupMenuItem(value: 'edit', child: Text('编辑 / 改期')),
                    if (task.fused)
                      const PopupMenuItem(value: 'resume', child: Text('恢复提醒')),
                    const PopupMenuItem(
                      value: 'cancel',
                      child: Text('放弃 / 取消'),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
    if (historical) return content;
    return Dismissible(
      key: ValueKey('${task.id}-${task.status}'),
      direction: cancelling.contains(task.id)
          ? DismissDirection.none
          : DismissDirection.startToEnd,
      dismissThresholds: const {DismissDirection.startToEnd: .9},
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 24),
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: priorityColors[2],
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Row(
          children: [
            Icon(Icons.check, color: Colors.white),
            SizedBox(width: 10),
            Text('滑到底完成', style: TextStyle(color: Colors.white)),
          ],
        ),
      ),
      confirmDismiss: (_) async {
        complete(task);
        return false;
      },
      child: CancellationEffect(
        active: cancelling.contains(task.id),
        child: content,
      ),
    );
  }

  String overdueText(Task task) {
    final minutes = DateTime.now().difference(task.due!).inMinutes;
    return minutes >= 1440
        ? '${minutes ~/ 1440}天'
        : minutes >= 60
        ? '${minutes ~/ 60}小时${minutes % 60}分'
        : '$minutes 分钟';
  }

  Future<void> history() async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => StatefulBuilder(
          builder: (ctx, change) => ListenableBuilder(
            listenable: store,
            builder: (_, _) {
              final list =
                  store.tasks
                      .where(
                        (t) =>
                            !t.pending &&
                            (historyFilter == '全部' ||
                                (historyFilter == '已完成'
                                    ? t.status == 'done'
                                    : t.status == 'cancelled')),
                      )
                      .toList()
                    ..sort(
                      (a, b) => (b.settledAt ?? b.updatedAt).compareTo(
                        a.settledAt ?? a.updatedAt,
                      ),
                    );
              return Scaffold(
                appBar: AppBar(title: const Text('历史记录')),
                body: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final label in ['全部', '已完成', '已放弃'])
                          ChoiceChip(
                            label: Text(label),
                            selected: historyFilter == label,
                            onSelected: (_) =>
                                change(() => historyFilter = label),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (list.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(30),
                        child: Text('处理过的任务会保存在这里'),
                      ),
                    for (final t in list) taskCard(t, historical: true),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget reviewPage() {
    final now = DateTime.now(), today = dayOf(DateTime.now());
    final relevant = store.tasks
        .where(
          (t) =>
              (t.due != null && dayOf(t.due!) == today) ||
              (t.settledAt != null && dayOf(t.settledAt!) == today),
        )
        .toList();
    final done = relevant.where((t) => t.status == 'done').length;
    final unsettled = store.pending
        .where((t) => t.due != null && !dayOf(t.due!).isAfter(today))
        .toList();
    final completed = store.tasks.where((t) => t.status == 'done').toList();
    final rate = relevant.isEmpty ? 0.0 : done / relevant.length;
    final lateness = completed
        .where((t) => t.due != null && t.settledAt != null)
        .map(
          (t) => t.settledAt!.isAfter(t.due!)
              ? t.settledAt!.difference(t.due!).inMinutes
              : 0,
        )
        .toList();
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          '今天，收个尾',
          style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text('完成的留下记录，没做完的重新安排。'),
        const SizedBox(height: 24),
        Card(
          elevation: 0,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${(rate * 100).round()}%',
                  style: const TextStyle(
                    fontSize: 48,
                    fontWeight: FontWeight.w800,
                    color: blue,
                  ),
                ),
                const Text('今日任务完成率'),
                const SizedBox(height: 14),
                LinearProgressIndicator(
                  value: rate,
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(8),
                ),
                const SizedBox(height: 12),
                Text('已完成 $done / ${relevant.length} 件 · 含今日截止及今日结算任务'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: stat('${unsettled.length}', '件等待结算', priorityColors[1]),
            ),
            Expanded(
              child: stat(
                lateness.isEmpty
                    ? '—'
                    : '${(lateness.reduce((a, b) => a + b) / lateness.length).round()}分',
                '平均超时 / 已完成',
                blue,
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            const Expanded(
              child: Text(
                '晚间结算',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
              ),
            ),
            TextButton(
              onPressed: unsettled.isEmpty
                  ? null
                  : () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('全部改到明天？'),
                          content: Text(
                            '将 ${unsettled.length} 件任务的截止时间改为明天，保留原来的时刻。',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('返回'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('确认改期'),
                            ),
                          ],
                        ),
                      );
                      if (ok == true) {
                        for (final t in unsettled) {
                          store.reschedule(
                            t,
                            DateTime(
                              now.year,
                              now.month,
                              now.day + 1,
                              t.due!.hour,
                              t.due!.minute,
                            ),
                          );
                        }
                      }
                    },
              child: const Text('全部改到明天'),
            ),
          ],
        ),
        if (unsettled.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Text('今天没有等待结算的任务。'),
          ),
        for (final t in unsettled) taskCard(t),
        const SizedBox(height: 20),
        const Text(
          '最近七天',
          style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 118,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: List.generate(7, (i) {
              final day = DateTime(now.year, now.month, now.day - 6 + i);
              final count = completed
                  .where(
                    (t) => t.settledAt != null && dayOf(t.settledAt!) == day,
                  )
                  .length;
              return Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text('$count', style: const TextStyle(fontSize: 12)),
                    const SizedBox(height: 4),
                    Container(
                      width: 22,
                      height: count == 0
                          ? 4
                          : 12 +
                                58 *
                                    count /
                                    (completed.isEmpty ? 1 : completed.length),
                      decoration: BoxDecoration(
                        color: i == 6 ? blue : blue.withValues(alpha: .3),
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${day.month}/${day.day}',
                      style: const TextStyle(fontSize: 11),
                    ),
                  ],
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: 28),
        const Text(
          '各优先级完成前的平均催办次数',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        ),
        for (var p = 0; p < 4; p++)
          Builder(
            builder: (_) {
              final group = completed.where((t) => t.priority == p).toList();
              final count = group.fold<int>(
                0,
                (a, t) => a + t.events.where((e) => e['type'] == '提醒').length,
              );
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: PriorityPill(p),
                title: Text('${group.length} 件已完成'),
                trailing: Text(
                  group.isEmpty
                      ? '—'
                      : '${(count / group.length).toStringAsFixed(1)} 次',
                ),
              );
            },
          ),
        const Text(
          '统计只使用本机记录。',
          style: TextStyle(fontSize: 12, color: Colors.grey),
        ),
      ],
    );
  }
}

class PriorityPill extends StatelessWidget {
  final int priority;
  const PriorityPill(this.priority, {super.key});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: priorityColors[priority].withValues(alpha: .12),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      priorities[priority],
      style: TextStyle(
        color: priorityColors[priority],
        fontSize: 11,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}
