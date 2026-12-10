import 'package:material_ui/material_ui.dart';

import 'domain.dart';
import 'main.dart' show blue, priorityColors;

class TaskEditor extends StatefulWidget {
  final TaskStore store;
  final Task? task;
  const TaskEditor({super.key, required this.store, this.task});
  @override
  State<TaskEditor> createState() => _TaskEditorState();
}

class _TaskEditorState extends State<TaskEditor> {
  final form = GlobalKey<FormState>();
  late final TextEditingController title, anchor, note, interval, custom;
  late Task draft;
  late bool customInterval;
  bool dirty = false, saving = false;
  @override
  void initState() {
    super.initState();
    draft = widget.task?.clone() ?? Task(title: '');
    title = TextEditingController(text: draft.title);
    anchor = TextEditingController(text: draft.anchor);
    note = TextEditingController(text: draft.note);
    interval = TextEditingController(
      text:
          '${draft.interval ?? draft.effectiveInterval(widget.store.settings)}',
    );
    custom = TextEditingController(text: '${draft.customDays}');
    customInterval = draft.interval != null;
    for (final c in [title, anchor, note, interval, custom]) {
      c.addListener(() => dirty = true);
    }
  }

  @override
  void dispose() {
    for (final c in [title, anchor, note, interval, custom]) {
      c.dispose();
    }
    super.dispose();
  }

  void edit(VoidCallback fn) => setState(() {
    dirty = true;
    fn();
  });
  Future<void> chooseDate() async {
    final now = DateTime.now(), initial = draft.due ?? now;
    final date = await showDatePicker(
      context: context,
      initialDate: initial.year < 2020 || initial.year > 2100 ? now : initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100, 12, 31),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time != null && mounted) {
      edit(
        () => draft.due = DateTime(
          date.year,
          date.month,
          date.day,
          time.hour,
          time.minute,
        ),
      );
    }
  }

  Future<bool> leave() async {
    if (!dirty) return true;
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('放弃未保存的修改？'),
            content: const Text('返回后，本次修改不会保存。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('继续编辑'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('放弃修改'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> save() async {
    if (saving || !form.currentState!.validate()) return;
    if (draft.repeat != '不重复' && draft.due == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('周期任务需要设置首期截止时间')));
      return;
    }
    setState(() => saving = true);
    draft.title = title.text.trim();
    draft.anchor = anchor.text.trim();
    draft.note = note.text.trim();
    draft.interval = customInterval ? int.parse(interval.text) : null;
    draft.customDays = int.tryParse(custom.text) ?? 2;
    widget.store.saveTask(draft);
    await widget.store.persist();
    if (!mounted) return;
    if (widget.store.storageError != null) {
      setState(() => saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(widget.store.storageError!)));
      return;
    }
    dirty = false;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !dirty,
    onPopInvokedWithResult: (didPop, _) async {
      if (didPop) return;
      if (await leave() && context.mounted) {
        setState(() => dirty = false);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) Navigator.pop(context);
        });
      }
    },
    child: Scaffold(
      appBar: AppBar(
        title: Text(widget.task == null ? '新建任务' : '编辑任务'),
        actions: [
          TextButton(
            key: const Key('editorSave'),
            onPressed: saving ? null : save,
            child: Text(saving ? '保存中' : '保存'),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Form(
            key: form,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                TextFormField(
                  key: const Key('taskTitle'),
                  controller: title,
                  maxLength: 300,
                  minLines: 1,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: '要做什么',
                    hintText: '例如：去南门拿顺丰快递',
                  ),
                  validator: (v) =>
                      v == null || v.trim().isEmpty ? '请填写任务标题' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: anchor,
                  maxLength: 80,
                  decoration: const InputDecoration(
                    labelText: '行动锚点（地点或关键提示）',
                    hintText: '例如：南门顺丰 · 一眼知道去哪做什么',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: note,
                  maxLength: 5000,
                  minLines: 3,
                  maxLines: 8,
                  textAlignVertical: TextAlignVertical.top,
                  decoration: const InputDecoration(
                    labelText: '备注',
                    hintText: '取件码、地址或需要带的东西',
                  ),
                ),
                const SizedBox(height: 16),
                heading('优先级'),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var p = 0; p < 4; p++)
                      ChoiceChip(
                        label: Text(priorities[p]),
                        selected: draft.priority == p,
                        selectedColor: priorityColors[p].withValues(alpha: .16),
                        onSelected: (_) => edit(() {
                          draft.priority = p;
                          if (!customInterval) {
                            interval.text =
                                '${widget.store.settings.intervals[p]}';
                          }
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 22),
                heading('截止与提醒'),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event_outlined, color: blue),
                  title: const Text('截止时间'),
                  subtitle: Text(dateText(draft.due)),
                  trailing: draft.due == null
                      ? const Icon(Icons.chevron_right)
                      : IconButton(
                          tooltip: '清除截止时间',
                          onPressed: () => edit(() => draft.due = null),
                          icon: const Icon(Icons.close),
                        ),
                  onTap: chooseDate,
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final option in ['今天 18:00', '明天 09:00'])
                      ActionChip(
                        label: Text(option),
                        onPressed: () {
                          final n = DateTime.now();
                          edit(
                            () => draft.due = option.startsWith('今天')
                                ? DateTime(n.year, n.month, n.day, 18)
                                : DateTime(n.year, n.month, n.day + 1, 9),
                          );
                        },
                      ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('单独设置提醒间隔'),
                  subtitle: Text(
                    '默认每 ${widget.store.settings.intervals[draft.priority]} 分钟催办一次',
                  ),
                  value: customInterval,
                  onChanged: (v) => edit(() => customInterval = v),
                ),
                if (customInterval)
                  TextFormField(
                    controller: interval,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '提醒间隔',
                      suffixText: '分钟 · 1–1440',
                    ),
                    validator: (v) {
                      final n = int.tryParse(v ?? '');
                      return n == null || n < 1 || n > 1440
                          ? '请输入 1–1440 之间的整数'
                          : null;
                    },
                  ),
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Text(
                    '截止时开始催办。稍后提醒保留截止时间，改期会调整截止时间。未设时间的任务只保存在列表中。',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                const SizedBox(height: 26),
                heading('周期任务'),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: draft.repeat,
                  items: repeatLabels
                      .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                      .toList(),
                  onChanged: (v) => edit(() => draft.repeat = v!),
                  decoration: const InputDecoration(labelText: '重复规则'),
                ),
                if (draft.repeat == '自定义间隔')
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: TextFormField(
                      controller: custom,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: '每隔多少天',
                        suffixText: '天',
                      ),
                      validator: (v) {
                        final n = int.tryParse(v ?? '');
                        return n == null || n < 1 || n > 365
                            ? '请输入 1–365 天'
                            : null;
                      },
                    ),
                  ),
                if (draft.repeat != '不重复')
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('上一期未完成也生成下一期'),
                    subtitle: const Text('关闭后，等待上一期结算再补生成；离开很久只补最近一期。'),
                    value: draft.generateIfPending,
                    onChanged: (v) => edit(() => draft.generateIfPending = v),
                  ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('手动置顶'),
                  subtitle: const Text('置顶任务排在所有优先级之前'),
                  value: draft.pinned,
                  onChanged: (v) => edit(() => draft.pinned = v),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: saving ? null : save,
                  icon: const Icon(Icons.check),
                  label: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Text('保存任务'),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  Widget heading(String text) => Text(
    text,
    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
  );
}
