import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'domain.dart';
import 'design.dart';

/// Interactive app-only preview; no ActivityKit or OEM API calls.
class LivePreview extends StatefulWidget {
  final TaskStore store;
  const LivePreview({super.key, required this.store});
  @override
  State<LivePreview> createState() => _LivePreviewState();
}

class _LivePreviewState extends State<LivePreview> {
  Timer? timer;
  bool expanded = true;
  TaskStore get store => widget.store;
  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  String countdown(Task task) {
    if (task.due == null) return '未设截止';
    final minutes = task.due!.difference(DateTime.now()).inMinutes;
    if (task.overdue(DateTime.now())) {
      return '已超时 ${minutes.abs()} 分钟 · 已提醒 ${task.reminders} 次';
    }
    return minutes > 60
        ? '剩余 ${minutes ~/ 60} 小时 ${minutes % 60} 分钟'
        : '剩余 ${minutes < 0 ? 0 : minutes} 分钟';
  }

  void complete(Task task) {
    final snapshot = task.clone();
    store.settle(task, 'done');
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 3),
        content: const Text('已完成'),
        action: SnackBarAction(
          label: '撤销',
          onPressed: () => store.restoreSnapshot(snapshot),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final now = DateTime.now();
      final s = store.settings;
      final tasks = store.pending
          .where(
            (t) =>
                s.island &&
                (s.islandRule == '所有待办' || t.priority <= 1) &&
                (t.pinned ||
                    (t.due != null &&
                        !t.due!.isAfter(
                          now.add(Duration(hours: s.islandHours)),
                        ))),
          )
          .toList();
      return Scaffold(
        appBar: AppBar(title: const Text('实时展示预览')),
        body: PageFrame(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              const HintLine(
                '这是应用内预览，完成和稍后提醒会修改真实任务。',
                icon: Icons.info_outline_rounded,
              ),
              const SectionHeading('紧凑态'),
              Material(
                color: const Color(0xFF151A24),
                borderRadius: BorderRadius.circular(32),
                child: InkWell(
                  borderRadius: BorderRadius.circular(32),
                  onTap: () => setState(() => expanded = !expanded),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: tasks.isEmpty
                        ? const Text(
                            '没有符合展示规则的任务',
                            style: TextStyle(color: Colors.white),
                          )
                        : Row(
                            children: [
                              const Icon(Icons.checklist, color: Colors.white),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      tasks.first.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Text(
                                      countdown(tasks.first),
                                      style: TextStyle(
                                        color: tasks.first.overdue(now)
                                            ? const Color(0xFFFF8595)
                                            : const Color(0xFFBFD0FF),
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (tasks.length > 1)
                                Text(
                                  '+${tasks.length - 1}',
                                  style: const TextStyle(color: Colors.white),
                                ),
                            ],
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextButton.icon(
                onPressed: () => setState(() => expanded = !expanded),
                icon: Icon(expanded ? Icons.expand_less : Icons.expand_more),
                label: Text(expanded ? '收起展开态' : '显示展开态'),
              ),
              if (expanded && tasks.isNotEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        PriorityPill(tasks.first.priority),
                        const SizedBox(height: 12),
                        Text(
                          tasks.first.title,
                          style: const TextStyle(
                            fontSize: 23,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (tasks.first.anchor.isNotEmpty)
                          Text(tasks.first.anchor),
                        const SizedBox(height: 8),
                        Text(
                          countdown(tasks.first),
                          style: TextStyle(
                            color: tasks.first.overdue(now)
                                ? Theme.of(context).colorScheme.error
                                : Theme.of(context).colorScheme.primary,
                          ),
                        ),
                        if (tasks.first.fused) const Text('已达催办上限，静默保留'),
                        if (s.isQuiet(now)) const Text('当前在静默时段'),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.icon(
                              key: const Key('liveComplete'),
                              onPressed: () => complete(tasks.first),
                              icon: const Icon(Icons.check),
                              label: const Text('完成'),
                            ),
                            OutlinedButton(
                              onPressed: () {
                                store.snooze(
                                  tasks.first,
                                  now.add(const Duration(minutes: 15)),
                                );
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('15 分钟后提醒，原截止时间保留'),
                                  ),
                                );
                              },
                              child: const Text('+15 分钟'),
                            ),
                            OutlinedButton(
                              onPressed: () => store.snooze(
                                tasks.first,
                                now.add(const Duration(hours: 1)),
                              ),
                              child: const Text('+1 小时'),
                            ),
                          ],
                        ),
                        for (final task in tasks.skip(1).take(2))
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: PriorityPill(task.priority),
                            title: Text(
                              task.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(dateText(task.due)),
                          ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              HintLine(
                '当前规则为${s.islandRule}，截止前 ${s.islandHours} 小时开始展示，置顶任务会提前出现。',
              ),
              const SizedBox(height: 8),
              const HintLine('实际展示由手机系统决定。小米设备可在设置中检查超级岛权限。'),
            ],
          ),
        ),
      );
    },
  );
}
