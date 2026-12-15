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

import 'design.dart';
import 'agenda.dart';
import 'glass_navigation.dart';
import 'android_glass.dart';

export 'design.dart' show PriorityPill, priorityColors, blue, makeTheme;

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

class HomePage extends StatefulWidget {
  final TaskStore store;
  final CloudController? cloud;
  const HomePage({super.key, required this.store, this.cloud});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  int tab = 0, filter = 0;
  GlassMode mode = GlassMode.classic;

  void selectTab(int next) {
    FocusScope.of(context).unfocus();
    if (searching) closeSearch();
    setState(() => tab = next);
  }

  Future<void> loadAppearance() async {
    final available = await glassMode();
    if (mounted && available != mode) setState(() => mode = available);
  }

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
    unawaited(loadAppearance());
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
          scrollable: true,
          title: const Text('取消任务？'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(task.title, maxLines: 4, overflow: TextOverflow.ellipsis),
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
              style: keep
                  ? null
                  : FilledButton.styleFrom(
                      backgroundColor: Theme.of(ctx).colorScheme.error,
                      foregroundColor: Theme.of(ctx).colorScheme.onError,
                    ),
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
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionHeading('稍后提醒', top: 0),
                Text(
                  task.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(ctx).textTheme.bodyLarge,
                ),
                const SizedBox(height: 4),
                const HintLine('只调整下一次提醒，截止时间不变。'),
                const SizedBox(height: 12),
                for (final option in <(String, DateTime, IconData)>[
                  (
                    '15 分钟后',
                    now.add(const Duration(minutes: 15)),
                    Icons.timer_outlined,
                  ),
                  (
                    '1 小时后',
                    now.add(const Duration(hours: 1)),
                    Icons.schedule_rounded,
                  ),
                  (
                    dayOf(tonight) == dayOf(now) ? '今晚' : '明晚',
                    tonight,
                    Icons.dark_mode_outlined,
                  ),
                  (
                    '明早',
                    DateTime(now.year, now.month, now.day + 1, 9),
                    Icons.wb_sunny_outlined,
                  ),
                ])
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    leading: IconTile(option.$3),
                    title: Text(option.$1),
                    trailing: Text(
                      dayOf(option.$2) == dayOf(now)
                          ? clock(option.$2)
                          : dateText(option.$2),
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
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
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  icon: const Icon(Icons.edit_calendar_outlined, size: 19),
                  label: const Text('修改截止时间'),
                  onPressed: () {
                    Navigator.pop(ctx);
                    editor(task);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void detail(Task task) {
    final scheme = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  PriorityPill(task.priority),
                  if (task.pinned)
                    Padding(
                      padding: const EdgeInsets.only(left: 10),
                      child: Icon(
                        Icons.push_pin_rounded,
                        size: 16,
                        color: scheme.primary,
                      ),
                    ),
                  const Spacer(),
                  IconButton(
                    tooltip: '编辑任务',
                    icon: const Icon(Icons.edit_outlined, size: 21),
                    onPressed: () {
                      Navigator.pop(ctx);
                      editor(task);
                    },
                  ),
                  IconButton(
                    tooltip: '关闭详情',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              SelectableText(
                task.title,
                style: type.titleLarge?.copyWith(fontSize: 24),
              ),
              if (task.anchor.isNotEmpty) ...[
                const SizedBox(height: 8),
                HintLine(task.anchor, icon: Icons.location_on_outlined),
              ],
              if (task.note.isNotEmpty) ...[
                const SizedBox(height: 14),
                SelectableText(task.note, style: type.bodyLarge),
              ],
              const SizedBox(height: 20),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: Theme.of(ctx).scaffoldBackgroundColor,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Column(
                    children: [
                      info(
                        '截止时间',
                        dateText(task.due),
                        ink: task.overdue(DateTime.now()) ? scheme.error : null,
                      ),
                      if (task.pending)
                        info(
                          '下一次提醒',
                          task.fused
                              ? '已达上限，等待恢复'
                              : dateText(task.nextReminder),
                        ),
                      if (!task.pending)
                        info(
                          task.status == 'done' ? '已完成' : '已放弃',
                          dateText(task.settledAt),
                        ),
                      info(
                        '提醒频率',
                        '每 ${task.effectiveInterval(store.settings)} 分钟',
                      ),
                      info('当前催办', '${task.reminders} 次'),
                      info('重复', task.repeat),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              if (task.pending) ...[
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    complete(task);
                  },
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('完成任务'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    snooze(task);
                  },
                  icon: const Icon(Icons.snooze_rounded, size: 20),
                  label: const Text('稍后提醒'),
                ),
                TextButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    cancelTask(task);
                  },
                  style: TextButton.styleFrom(foregroundColor: scheme.error),
                  child: const Text('放弃 / 取消这件事'),
                ),
              ] else
                FilledButton(
                  onPressed: () {
                    store.reopen(task);
                    Navigator.pop(ctx);
                  },
                  child: const Text('恢复为待办'),
                ),
              if (task.events.isNotEmpty) ...[
                const SectionHeading('操作记录', top: 14),
                for (final event in task.events.reversed.take(12))
                  info(
                    event['type'] as String,
                    dateText(readDate(event['at'])),
                  ),
              ],
              if (task.original.isNotEmpty) ...[
                const Divider(height: 28),
                HintLine('最初记下「${task.original}」', icon: Icons.notes_rounded),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget info(String name, String value, {Color? ink}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 4,
          child: Text(name, style: Theme.of(context).textTheme.bodySmall),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 6,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(color: ink, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    ),
  );

  void closeSearch() {
    FocusScope.of(context).unfocus();
    setState(() {
      searching = false;
      query = '';
      search.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    queueTutorial();
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final scheme = Theme.of(context).colorScheme;
    final inSearch = tab == 0 && searching;
    final floating = mode != GlassMode.classic;
    final extendDock = floating && keyboard == 0;
    final paired = widget.cloud?.paired == true;
    final status = widget.cloud?.status;
    final synced = status == CloudStatus.synced;
    return PopScope(
      canPop: !inSearch,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && inSearch) closeSearch();
      },
      child: Scaffold(
        extendBody: extendDock,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          toolbarHeight: 62,
          titleSpacing: inSearch ? 4 : 18,
          leading: inSearch
              ? IconButton(
                  tooltip: '退出搜索',
                  onPressed: closeSearch,
                  icon: const Icon(Icons.arrow_back_rounded),
                )
              : null,
          title: inSearch
              ? TextField(
                  key: const Key('taskSearch'),
                  controller: search,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onChanged: (v) => setState(() => query = v.trim()),
                  decoration: InputDecoration(
                    hintText: '搜索任务、地点或备注',
                    isDense: true,
                    filled: true,
                    fillColor: scheme.surface,
                    suffixIcon: search.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: '清空搜索',
                            onPressed: () {
                              search.clear();
                              setState(() => query = '');
                            },
                            icon: const Icon(Icons.close_rounded, size: 21),
                          ),
                  ),
                )
              : Text(
                  ['记得', '复盘', '设置'][tab],
                  maxLines: 1,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 26,
                    height: 1.15,
                  ),
                ),
          actions: [
            if (!inSearch && tab != 2)
              GlassPane(
                mode: mode,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (tab == 0 && !inSearch) ...[
                      IconButton(
                        key: const Key('cloudSync'),
                        tooltip: widget.cloud?.label ?? '同步失败',
                        onPressed: manualSync,
                        icon: status == CloudStatus.syncing
                            ? const SizedBox.square(
                                dimension: 21,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Icon(
                                synced
                                    ? Icons.cloud_done_outlined
                                    : paired
                                    ? Icons.cloud_off_outlined
                                    : Icons.cloud_outlined,
                                color: synced
                                    ? priorityInk(context, 2)
                                    : paired
                                    ? scheme.error
                                    : scheme.onSurfaceVariant,
                              ),
                      ),
                      IconButton(
                        tooltip: '搜索任务',
                        onPressed: () => setState(() => searching = true),
                        icon: const Icon(Icons.search_rounded),
                      ),
                      IconButton(
                        tooltip: '历史记录',
                        onPressed: history,
                        icon: const Icon(Icons.history_rounded),
                      ),
                    ],
                    if (tab == 1)
                      IconButton(
                        tooltip: '历史记录',
                        onPressed: history,
                        icon: const Icon(Icons.history_rounded),
                      ),
                  ],
                ),
              ),
            const SizedBox(width: 10),
          ],
        ),
        body: SafeArea(
          top: false,
          bottom: keyboard > 0,
          child: Builder(
            builder: (context) {
              // Scaffold measures the entire dock, including multiline input and safe area.
              final dock = extendDock
                  ? MediaQuery.paddingOf(context).bottom
                  : 0.0;
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: tab == 0
                      ? tasksPage(dock)
                      : tab == 1
                      ? reviewPage(dock)
                      : SettingsPage(
                          store: store,
                          cloud: widget.cloud,
                          dockInset: dock,
                        ),
                ),
              );
            },
          ),
        ),
        bottomNavigationBar: inSearch && keyboard > 0
            ? null
            : Padding(
                padding: EdgeInsets.only(bottom: keyboard),
                child: Material(
                  color: floating ? Colors.transparent : scheme.surface,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!floating) const Divider(),
                      if (tab == 0 && !inSearch)
                        Padding(
                          padding: floating
                              ? const EdgeInsets.fromLTRB(14, 5, 14, 8)
                              : EdgeInsets.zero,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 680),
                            child: GlassPane(
                              mode: mode,
                              child: QuickBar(
                                floating: floating,
                                controller: quick,
                                busy: quickBusy,
                                onSave: quickSave,
                                onEdit: () => editor(),
                              ),
                            ),
                          ),
                        ),
                      if (keyboard == 0 && mode == GlassMode.apple)
                        SafeArea(
                          top: false,
                          child: SizedBox(
                            height: 68,
                            width: 520,
                            child: AppleTabs(index: tab, select: selectTab),
                          ),
                        )
                      else if (keyboard == 0 && mode == GlassMode.android)
                        AndroidGlassTabs(index: tab, select: selectTab)
                      else if (keyboard == 0)
                        NavigationBar(
                          selectedIndex: tab,
                          onDestinationSelected: selectTab,
                          destinations: const [
                            NavigationDestination(
                              icon: Icon(Icons.checklist_rounded),
                              label: '待办',
                            ),
                            NavigationDestination(
                              icon: Icon(Icons.bar_chart_rounded),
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

  Widget tasksPage(double dock) {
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
      key: PageStorageKey('pending-$searching-$filter'),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(16, 8, 16, 20 + dock),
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

        if (!searching) ...[
          DaySummary(
            now: now,
            pending: all.length,
            lateCount: all.where((t) => t.overdue(now)).length,
            done: doneToday,
          ),
          const SizedBox(height: 12),
        ],
        Row(
          children: [
            Expanded(
              child: FilterStrip(
                labels: const ['全部', '今天', '超时', '高优先'],
                selected: filter,
                onSelect: (i) => setState(() => filter = i),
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

        if (filter == 4 || query.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              '${filter == 4 ? '未设时间' : '搜索结果'}  ${list.length} 件',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        const SizedBox(height: 8),
        if (list.isEmpty)
          EmptyList(
            query.isNotEmpty
                ? '没有找到匹配的任务'
                : filter != 0
                ? '这个分类下没有待办'
                : '这里暂时没有任务',
            query.isNotEmpty
                ? '试试任务标题、地点或备注中的关键词。'
                : filter != 0
                ? '可以切换分类，看看其他待办。'
                : searching
                ? '退出搜索后就能添加任务。'
                : '在下方输入「明早 9 点买早餐」\n也可以点加号详细录入',
            query.isNotEmpty
                ? Icons.search_off_rounded
                : Icons.playlist_add_check_rounded,
            action: filter == 0 && query.isEmpty
                ? null
                : TextButton(
                    onPressed: () {
                      if (searching) closeSearch();
                      setState(() => filter = 0);
                    },
                    child: const Text('查看全部待办'),
                  ),
          ),
        for (final task in list) taskCard(task),
        if (list.isNotEmpty && !searching && !store.settings.swipeTutorialSeen)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '向右滑到底完成，轻点查看详情',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }

  Widget taskCard(Task task, {bool historical = false}) {
    final overdue = task.overdue(DateTime.now());

    final content = TaskRow(
      task: task,
      onTap: () {
        if (!cancelling.contains(task.id)) detail(task);
      },
      overdue: overdue,
      timeLabel: historical
          ? '${task.status == 'done' ? '已完成' : '已放弃'} · ${dateText(task.settledAt)}'
          : '${dateText(task.due)}${overdue ? ' · 已超时 ${overdueText(task)}' : ''}',
      menu: historical
          ? null
          : PopupMenuButton<String>(
              tooltip: '任务操作',
              icon: Icon(
                Icons.more_horiz_rounded,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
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
                      Duration(minutes: task.effectiveInterval(store.settings)),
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
                const PopupMenuItem(value: 'cancel', child: Text('放弃 / 取消')),
              ],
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

                body: PageFrame(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 26),
                    children: [
                      FilterStrip(
                        labels: const ['全部', '已完成', '已放弃'],
                        selected: const [
                          '全部',
                          '已完成',
                          '已放弃',
                        ].indexOf(historyFilter),
                        onSelect: (i) => change(
                          () => historyFilter = const ['全部', '已完成', '已放弃'][i],
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (list.isEmpty)
                        const EmptyList(
                          '暂无记录',
                          '处理过的任务会保存在这里',
                          Icons.history_rounded,
                        ),
                      for (final t in list) taskCard(t, historical: true),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget reviewPage(double dock) {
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

    final theme = Theme.of(context);
    final mean = lateness.isEmpty
        ? '—'
        : '${(lateness.reduce((a, b) => a + b) / lateness.length).round()} 分钟';
    return ListView(
      key: const PageStorageKey('review'),
      padding: EdgeInsets.fromLTRB(16, 6, 16, 30 + dock),
      children: [
        Panel(
          padding: const EdgeInsets.all(18),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('今天，收个尾', style: theme.textTheme.titleLarge),
                      const SizedBox(height: 6),
                      Text(
                        '完成 $done 件，共 ${relevant.length} 件',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Semantics(
                  label: '今日任务完成率',
                  child: SizedBox.square(
                    dimension: 78,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned.fill(
                          child: CircularProgressIndicator(
                            value: rate,
                            strokeCap: StrokeCap.round,
                            strokeWidth: 7,
                            backgroundColor: theme.colorScheme.surfaceContainer,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(9),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              relevant.isEmpty
                                  ? '—'
                                  : '${(rate * 100).round()}%',
                              style: theme.textTheme.titleLarge?.copyWith(
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const HintLine('统计今日截止或今天处理过的任务。'),
            const Divider(height: 28),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${unsettled.length} 件',
                        style: theme.textTheme.titleMedium,
                      ),
                      Text('等待结算', style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(mean, style: theme.textTheme.titleMedium),
                      Text('已完成任务平均超时', style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        SectionHeading(
          '晚间结算',
          trailing: unsettled.isEmpty
              ? null
              : TextButton(
                  onPressed: unsettled.isEmpty
                      ? null
                      : () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              scrollable: true,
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
        ),
        if (unsettled.isEmpty)
          const Panel(
            padding: EdgeInsets.all(17),
            children: [HintLine('今天没有等待结算的任务。', icon: Icons.task_alt_rounded)],
          ),
        for (final t in unsettled) taskCard(t),
        const SectionHeading('最近七天'),
        WeekChart(now: now, completed: completed),
        const SectionHeading('完成前的平均催办次数'),
        Panel(
          divided: true,
          children: [
            for (var p = 0; p < 4; p++)
              Builder(
                builder: (_) {
                  final group = completed
                      .where((t) => t.priority == p)
                      .toList();
                  final count = group.fold<int>(
                    0,
                    (a, t) =>
                        a + t.events.where((e) => e['type'] == '提醒').length,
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
          ],
        ),
        const SizedBox(height: 14),
        const HintLine('统计只使用本机记录。', icon: Icons.phone_android_rounded),
      ],
    );
  }
}
