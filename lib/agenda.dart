import 'package:material_ui/material_ui.dart';

import 'design.dart';
import 'domain.dart';

class QuickBar extends StatelessWidget {
  const QuickBar({
    super.key,
    required this.controller,
    required this.busy,
    required this.onSave,
    required this.onEdit,
    this.floating = false,
  });
  final TextEditingController controller;
  final bool busy, floating;
  final VoidCallback onSave, onEdit;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final compact =
        MediaQuery.sizeOf(context).height -
            MediaQuery.viewInsetsOf(context).bottom <
        290;
    return SafeArea(
      top: false,
      bottom: false,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 752),
        child: Padding(
          padding: floating
              ? const EdgeInsets.fromLTRB(6, 4, 5, 4)
              : const EdgeInsets.fromLTRB(14, 9, 8, 5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  key: const Key('quickInput'),
                  controller: controller,
                  enabled: !busy,
                  minLines: 1,
                  maxLines: compact ? 1 : 3,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => onSave(),
                  decoration: InputDecoration(
                    filled: floating ? false : null,
                    enabledBorder: floating ? InputBorder.none : null,
                    focusedBorder: floating ? InputBorder.none : null,
                    disabledBorder: floating ? InputBorder.none : null,
                    hintText: '一句话记下',
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 13,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: controller,
                builder: (ctx, value, _) => IconButton.filled(
                  key: const Key('quickSave'),
                  tooltip: '立即保存',
                  onPressed: busy || value.text.trim().isEmpty ? null : onSave,
                  style: IconButton.styleFrom(
                    minimumSize: const Size.square(46),
                    disabledBackgroundColor: colors.primaryContainer,
                    disabledForegroundColor: colors.onPrimaryContainer,
                  ),
                  icon: busy
                      ? const SizedBox.square(
                          dimension: 19,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.arrow_upward_rounded),
                ),
              ),
              IconButton(
                tooltip: '详细录入',
                onPressed: onEdit,
                icon: const Icon(Icons.add_rounded, size: 26),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A daily tear-off calendar echoes the two bindings on the launcher icon.
class DayStamp extends StatelessWidget {
  const DayStamp(this.day, {super.key});
  final DateTime day;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: '${day.month}月${day.day}日',
      excludeSemantics: true,
      child: SizedBox(
        width: 58,
        height: 68,
        child: Stack(
          children: [
            Positioned.fill(
              top: 5,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      height: 24,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        color: blue,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(13),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${day.month} 月',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              height: 1.2,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${day.day}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 25,
                              height: 1.12,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            for (final x in [14.0, 39.0])
              Positioned(
                left: x,
                top: 1,
                child: Container(
                  width: 5,
                  height: 11,
                  decoration: BoxDecoration(
                    color: const Color(0xffafc8ff),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class DaySummary extends StatelessWidget {
  const DaySummary({
    super.key,
    required this.now,
    required this.pending,
    required this.lateCount,
    required this.done,
  });
  final DateTime now;
  final int pending, lateCount, done;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    Widget count(IconData icon, String text, Color color) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
    return Row(
      children: [
        DayStamp(now),
        const SizedBox(width: 15),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 9,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '星期${'一二三四五六日'[now.weekday - 1]}',
                    style: theme.textTheme.titleLarge,
                  ),
                  Text(
                    '$pending 件待办',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              Wrap(
                spacing: 16,
                runSpacing: 4,
                children: [
                  count(
                    Icons.schedule_rounded,
                    '已超时 $lateCount',
                    lateCount > 0 ? theme.colorScheme.error : muted,
                  ),
                  count(
                    Icons.task_alt_rounded,
                    '今日完成 $done',
                    done > 0 ? priorityInk(context, 2) : muted,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class FilterStrip extends StatelessWidget {
  const FilterStrip({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelect,
  });
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (i, label) in labels.indexed)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Semantics(
                selected: selected == i,
                button: true,
                child: InkWell(
                  onTap: () => onSelect(i),
                  borderRadius: BorderRadius.circular(17),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: 48,
                      minWidth: 49,
                    ),
                    child: Center(
                      child: AnimatedContainer(
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 150),
                        decoration: BoxDecoration(
                          color: i == selected
                              ? scheme.primary
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 8,
                        ),
                        child: Text(
                          label,
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.32,
                            color: i == selected
                                ? scheme.onPrimary
                                : scheme.onSurfaceVariant,
                            fontWeight: i == selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class EmptyList extends StatelessWidget {
  const EmptyList(
    this.title,
    this.caption,
    this.icon, {
    super.key,
    this.action,
  });
  final String title, caption;
  final IconData icon;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 32, 12, 18),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              color: theme.colorScheme.primaryContainer,
            ),
            child: Icon(icon, color: theme.colorScheme.primary, size: 36),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            caption,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
          if (action != null) ...[const SizedBox(height: 6), action!],
        ],
      ),
    );
  }
}

class TaskRow extends StatelessWidget {
  const TaskRow({
    super.key,
    required this.task,
    required this.onTap,
    required this.timeLabel,
    required this.overdue,
    this.menu,
  });
  final Task task;
  final VoidCallback onTap;
  final Widget? menu;
  final String timeLabel;
  final bool overdue;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final pending = task.pending;
    final timeInk = overdue
        ? c.error
        : !pending && task.status == 'done'
        ? priorityInk(context, 2)
        : c.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Material(
        color: c.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: overdue
                ? c.error.withValues(alpha: .32)
                : c.outlineVariant.withValues(alpha: .82),
            width: .8,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 14, menu == null ? 16 : 2, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (task.pinned && pending)
                            Padding(
                              padding: const EdgeInsets.only(top: 3, right: 6),
                              child: Icon(
                                Icons.push_pin_rounded,
                                color: c.primary,
                                size: 17,
                                semanticLabel: '已置顶',
                              ),
                            ),
                          Expanded(
                            child: Text(
                              task.title,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (task.anchor.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        HintLine(task.anchor, icon: Icons.place_outlined),
                      ],
                      const SizedBox(height: 9),
                      Wrap(
                        spacing: 9,
                        runSpacing: 7,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          PriorityPill(task.priority),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                pending
                                    ? Icons.schedule_rounded
                                    : task.status == 'done'
                                    ? Icons.task_alt_rounded
                                    : Icons.block_rounded,
                                size: 15,
                                color: timeInk,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  timeLabel,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: timeInk,
                                    fontSize: 12.5,
                                    fontWeight: overdue
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (task.repeat != '不重复')
                            Icon(
                              Icons.repeat_rounded,
                              color: c.onSurfaceVariant,
                              semanticLabel: task.repeat,
                              size: 16,
                            ),
                          if (task.fused && pending)
                            Text('已暂停催办', style: theme.textTheme.bodySmall),
                        ],
                      ),
                      if (pending &&
                          task.nextReminder != null &&
                          task.nextReminder != task.due &&
                          !task.fused)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            '稍后提醒：${dateText(task.nextReminder)}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: c.primary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                ?menu,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class WeekChart extends StatelessWidget {
  const WeekChart({super.key, required this.now, required this.completed});
  final DateTime now;
  final List<Task> completed;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final days = List.generate(
      7,
      (i) => DateTime(now.year, now.month, now.day - 6 + i),
    );
    final values = {for (final day in days) day: 0};
    for (final t in completed) {
      if (t.settledAt == null) continue;
      final day = dayOf(t.settledAt!);
      if (values.containsKey(day)) values[day] = values[day]! + 1;
    }
    final peak = values.values.fold(1, (int a, int b) => a > b ? a : b);
    return Panel(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 14),
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Text(
            '共完成 ${values.values.fold<int>(0, (a, b) => a + b)} 件',
            style: theme.textTheme.bodySmall,
          ),
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final day in days)
              Expanded(
                child: Semantics(
                  excludeSemantics: true,
                  label: '${day.month}月${day.day}日完成 ${values[day]} 件',
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${values[day]}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        width: 19,
                        height: values[day] == 0
                            ? 4
                            : 12 + 60 * values[day]! / peak,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(5),
                          color: values[day] == 0
                              ? theme.colorScheme.outlineVariant
                              : day == days.last
                              ? theme.colorScheme.primary
                              : theme.colorScheme.primary.withValues(
                                  alpha: .48,
                                ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          day == days.last ? '今天' : '${day.month}/${day.day}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            color: day == days.last
                                ? theme.colorScheme.primary
                                : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
