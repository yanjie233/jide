import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'state_repository.dart';

const priorities = ['紧急', '重要', '一般', '普通'];
const defaultIntervals = [5, 10, 15, 30];
const defaultSounds = [6, 4, 2, 2];
const repeatLabels = ['不重复', '每天', '工作日', '每周', '每月', '自定义间隔'];
String uid() =>
    '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(999999)}';
DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);
String clock(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
String dateText(DateTime? d) {
  if (d == null) return '未设时间';
  final today = dayOf(DateTime.now());
  final delta = dayOf(d).difference(today).inDays;
  final date = delta == 0
      ? '今天'
      : delta == 1
      ? '明天'
      : delta == -1
      ? '昨天'
      : '${d.month}月${d.day}日';
  return '$date ${clock(d)}';
}

DateTime? readDate(dynamic value) =>
    value == null ? null : DateTime.tryParse(value.toString());

class Task {
  String id, title, anchor, note, original, status, repeat, seriesId;
  int priority, customDays, reminders;
  int? interval;
  bool pinned, generateIfPending, fused;
  DateTime createdAt, updatedAt;
  DateTime? due, nextReminder, settledAt, nextOccurrence;
  List<Map<String, dynamic>> events;
  Task({
    String? id,
    required this.title,
    this.anchor = '',
    this.note = '',
    this.original = '',
    this.status = 'pending',
    this.priority = 3,
    this.interval,
    this.pinned = false,
    this.repeat = '不重复',
    this.customDays = 2,
    this.generateIfPending = false,
    this.reminders = 0,
    this.fused = false,
    this.due,
    this.nextReminder,
    this.settledAt,
    this.nextOccurrence,
    String? seriesId,
    DateTime? createdAt,
    DateTime? updatedAt,
    List<Map<String, dynamic>>? events,
  }) : id = id ?? uid(),
       seriesId = seriesId ?? uid(),
       createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now(),
       events = events ?? [];
  bool get pending => status == 'pending';
  bool overdue(DateTime now) => pending && due != null && due!.isBefore(now);
  int effectiveInterval(Settings s) => interval ?? s.intervals[priority];
  void event(String type, {String? detail}) {
    updatedAt = DateTime.now();
    events.add({
      'type': type,
      'at': updatedAt.toIso8601String(),
      'detail': ?detail,
    });
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'anchor': anchor,
    'note': note,
    'original': original,
    'status': status,
    'priority': priority,
    'interval': interval,
    'pinned': pinned,
    'repeat': repeat,
    'customDays': customDays,
    'generateIfPending': generateIfPending,
    'reminders': reminders,
    'fused': fused,
    'due': due?.toIso8601String(),
    'nextReminder': nextReminder?.toIso8601String(),
    'settledAt': settledAt?.toIso8601String(),
    'nextOccurrence': nextOccurrence?.toIso8601String(),
    'seriesId': seriesId,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'events': events,
  };
  factory Task.fromJson(Map<String, dynamic> j) => Task(
    id: j['id'] as String,
    title: j['title'] as String,
    anchor: j['anchor'] as String? ?? '',
    note: j['note'] as String? ?? '',
    original: j['original'] as String? ?? '',
    status: j['status'] as String? ?? 'pending',
    priority: (j['priority'] as int? ?? 3).clamp(0, 3),
    interval: j['interval'] as int?,
    pinned: j['pinned'] == true,
    repeat: j['repeat'] as String? ?? '不重复',
    customDays: j['customDays'] as int? ?? 2,
    generateIfPending: j['generateIfPending'] == true,
    reminders: j['reminders'] as int? ?? 0,
    fused: j['fused'] == true,
    due: readDate(j['due']),
    nextReminder: readDate(j['nextReminder']),
    settledAt: readDate(j['settledAt']),
    nextOccurrence: readDate(j['nextOccurrence']),
    seriesId: j['seriesId'] as String?,
    createdAt: readDate(j['createdAt']),
    updatedAt: readDate(j['updatedAt']),
    events: (j['events'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList(),
  );
  Task clone() => Task.fromJson(toJson());
}

class Settings {
  List<int> intervals = [...defaultIntervals],
      sounds = [...defaultSounds],
      limits = [5, 5, 5, 5],
      vibrations = [3, 2, 1, 1],
      tones = [2, 1, 0, 0];
  bool quiet = true, dailyReview = true, haptics = true, notifications = true;
  int quietStart = 23 * 60, quietEnd = 7 * 60 + 30, reviewAt = 21 * 60 + 30;
  String theme = '跟随系统',
      islandRule = '所有待办',
      server = '',
      model = '',
      notifyDevice = '本机提醒';
  int islandHours = 2;
  bool island = true;
  bool swipeTutorialSeen = false;
  bool autoSync = true;
  String aiMode = 'server', aiBaseUrl = '';
  int aiTimeoutSeconds = 60;
  bool isQuiet(DateTime now) {
    if (!quiet) return false;
    final m = now.hour * 60 + now.minute;
    if (quietStart == quietEnd) return true;
    return quietStart > quietEnd
        ? m >= quietStart || m < quietEnd
        : m >= quietStart && m < quietEnd;
  }

  Map<String, dynamic> toJson() => {
    'intervals': intervals,
    'sounds': sounds,
    'limits': limits,
    'vibrations': vibrations,
    'tones': tones,
    'quiet': quiet,
    'dailyReview': dailyReview,
    'haptics': haptics,
    'notifications': notifications,
    'quietStart': quietStart,
    'quietEnd': quietEnd,
    'reviewAt': reviewAt,
    'theme': theme,
    'islandRule': islandRule,
    'islandSummaryVersion': 1,
    'islandHours': islandHours,
    'island': island,
    'swipeTutorialSeen': swipeTutorialSeen,
    'server': server,
    'model': model,
    'autoSync': autoSync,
    'aiMode': aiMode,
    'aiBaseUrl': aiBaseUrl,
    'aiTimeoutSeconds': aiTimeoutSeconds,
    'notifyDevice': notifyDevice,
  };
  factory Settings.fromJson(Map<String, dynamic> j) {
    final s = Settings();
    List<int> numbers(String k, List<int> fallback, int min, int max) {
      final l = j[k];
      return l is List && l.length == 4
          ? l.map((e) => (e as num).toInt().clamp(min, max)).toList()
          : fallback;
    }

    s.intervals = numbers('intervals', s.intervals, 1, 1440);
    s.sounds = numbers('sounds', s.sounds, 1, 29);
    s.limits = numbers('limits', s.limits, 1, 100);
    s.vibrations = numbers('vibrations', s.vibrations, 0, 3);
    s.tones = numbers('tones', s.tones, 0, 2);
    s.quiet = j['quiet'] as bool? ?? true;
    s.dailyReview = j['dailyReview'] as bool? ?? true;
    s.haptics = j['haptics'] as bool? ?? true;
    s.notifications = j['notifications'] as bool? ?? true;
    s.quietStart = (j['quietStart'] as int? ?? s.quietStart).clamp(0, 1439);
    s.quietEnd = (j['quietEnd'] as int? ?? s.quietEnd).clamp(0, 1439);
    s.reviewAt = (j['reviewAt'] as int? ?? s.reviewAt).clamp(0, 1439);
    s.theme = j['theme'] as String? ?? s.theme;
    s.islandRule = j['islandSummaryVersion'] == 1
        ? j['islandRule'] as String? ?? s.islandRule
        : '所有待办';
    s.islandHours = (j['islandHours'] as int? ?? 2).clamp(0, 168);
    s.island = j['island'] as bool? ?? true;
    s.swipeTutorialSeen = j['swipeTutorialSeen'] == true;
    s.server = j['server'] as String? ?? '';
    s.model = j['model'] as String? ?? '';
    s.autoSync = j['autoSync'] != false;
    s.aiMode = const ['off', 'server', 'local'].contains(j['aiMode'])
        ? j['aiMode'] as String
        : 'server';
    s.aiBaseUrl = j['aiBaseUrl'] as String? ?? '';
    s.aiTimeoutSeconds = (j['aiTimeoutSeconds'] as int? ?? 60).clamp(1, 120);
    s.notifyDevice = j['notifyDevice'] as String? ?? '本机提醒';
    return s;
  }
  Settings();
}

class ParsedTask {
  String title, anchor, repeat;
  int priority;
  DateTime? due;
  ParsedTask(
    this.title, {
    this.anchor = '',
    this.priority = 3,
    this.due,
    this.repeat = '不重复',
  });
}

int? _quickInteger(String text) {
  final arabic = int.tryParse(text);
  if (arabic != null) return arabic;
  const digits = {
    '零': 0,
    '〇': 0,
    '一': 1,
    '二': 2,
    '两': 2,
    '三': 3,
    '四': 4,
    '五': 5,
    '六': 6,
    '七': 7,
    '八': 8,
    '九': 9,
  };
  const units = {'十': 10, '百': 100, '千': 1000, '万': 10000};
  var total = 0, section = 0, digit = 0;
  for (final character in text.split('')) {
    final value = digits[character];
    if (value != null) {
      if (digit != 0) return null;
      digit = value;
    } else {
      final unit = units[character];
      if (unit == null) return null;
      if (unit == 10000) {
        total += (section + digit) * unit;
        section = 0;
      } else {
        section += (digit == 0 ? 1 : digit) * unit;
      }
      digit = 0;
    }
  }
  return total + section + digit;
}

double? _quickNumber(String text) {
  final arabic = double.tryParse(text);
  if (arabic != null) return arabic;
  final parts = text.split('点');
  final integer = _quickInteger(parts.first);
  if (integer == null || parts.length > 2) return null;
  if (parts.length == 1) return integer.toDouble();
  const digits = '零一二三四五六七八九';
  final fraction = StringBuffer();
  for (final character in parts[1].split('')) {
    final digit = digits.indexOf(character);
    if (digit < 0) return null;
    fraction.write(digit);
  }
  return double.tryParse('$integer.$fraction');
}

String _quickRemoveTime(String title, String time) {
  final start = title.indexOf(time);
  var before = title.substring(0, start);
  var after = title.substring(start + time.length);
  if (RegExp(r'^[\s，,：:；;]*(?:(?:到时候提醒我|提醒我|记得|帮我)[\s，,：:；;]*)+$')
      .hasMatch(after)) {
    after = '';
  }
  if (after.trim().isEmpty) {
    before = before.replaceFirst(RegExp(r'[\s，,：:；;]+$'), '');
  }
  if (before.trim().isEmpty) {
    after = after.replaceFirst(RegExp(r'^[\s，,：:；;]+'), '');
  }
  return before + after;
}

ParsedTask parseQuick(String input, {DateTime? now}) {
  now ??= DateTime.now();
  var title = input.trim();
  var priority = 3;
  for (var i = 0; i < priorities.length; i++) {
    if (title.contains(priorities[i])) {
      priority = i;
      title = title.replaceAll(priorities[i], '');
      break;
    }
  }
  var repeat = '不重复';
  for (final pair in {
    '每天': '每天',
    '每个工作日': '工作日',
    '工作日': '工作日',
    '每周': '每周',
    '每月': '每月',
  }.entries) {
    if (title.contains(pair.key)) {
      repeat = pair.value;
      title = title.replaceAll(pair.key, '');
      break;
    }
  }
  DateTime base = dayOf(now);
  bool hasDay = false;
  for (final entry in {'大后天': 3, '后天': 2, '明天': 1, '今天': 0}.entries) {
    if (title.contains(entry.key)) {
      base = DateTime(now.year, now.month, now.day + entry.value);
      hasDay = true;
      title = title.replaceAll(entry.key, '');
      break;
    }
  }
  final week = RegExp(r'(下周|周|星期)([一二三四五六日天])').firstMatch(title);
  if (week != null) {
    final target = '一二三四五六日'.indexOf(week[2]!.replaceAll('天', '日')) + 1;
    var offset = (target - now.weekday + 7) % 7;
    if (week[1] == '下周') offset = 7 - now.weekday + target;
    base = DateTime(now.year, now.month, now.day + offset);
    hasDay = true;
    title = title.replaceFirst(week[0]!, '');
  }
  final explicit = RegExp(r'(\d{1,2})[月/](\d{1,2})日?').firstMatch(title);
  if (explicit != null) {
    final m = int.parse(explicit[1]!), d = int.parse(explicit[2]!);
    final candidate = DateTime(now.year, m, d);
    if (candidate.month == m && candidate.day == d) {
      base = candidate;
      if (base.isBefore(dayOf(now))) base = DateTime(now.year + 1, m, d);
      hasDay = true;
      title = title.replaceFirst(explicit[0]!, '');
    }
  }
  final time = RegExp(
    r'(凌晨|早上|上午|中午|下午|晚上|今晚)?\s*(\d{1,2})(?:[:：](\d{1,2})|[点时](半|\d{1,2}分?)?)',
  ).firstMatch(title);
  DateTime? due;
  if (time != null) {
    var h = int.parse(time[2]!);
    final minute = time[3] != null
        ? int.parse(time[3]!)
        : time[4] == '半'
        ? 30
        : int.tryParse((time[4] ?? '').replaceAll('分', '')) ?? 0;
    if (['下午', '晚上', '今晚'].contains(time[1]) && h < 12) h += 12;
    if (time[1] == '中午' && h < 11) h += 12;
    if (h <= 23 && minute <= 59) {
      due = DateTime(base.year, base.month, base.day, h, minute);
      if (!hasDay && due.isBefore(now)) {
        due = DateTime(due.year, due.month, due.day + 1, h, minute);
      }
      title = _quickRemoveTime(title, time[0]!);
    }
  } else if (hasDay) {
    due = DateTime(base.year, base.month, base.day, 9);
  }
  const relativePart =
      r'([0-9零〇一二两三四五六七八九十百千万]+(?:[.点][0-9零〇一二两三四五六七八九]+)?)?\s*个?\s*(半)?\s*个?\s*(分钟|小时|钟头|天)(半)?';
  final relative = RegExp(
    '($relativePart(?:\\s*(?:又|和)?\\s*$relativePart)*)\\s*后',
  ).firstMatch(title);
  if (relative != null) {
    var minutes = 0.0;
    // Do not turn the tail of an unsupported/malformed duration into a new due.
    final before = title.substring(0, relative.start).trimRight();
    var valid = !RegExp(
      r'[0-9零〇一二两三四五六七八九十百千万亿几多半点.负+\-]$|'
      r'[0-9零〇一二两三四五六七八九十百千万亿几多半点.负+\-]+\s*个?\s*(?:年|月|周|星期|日|天|小时|时|分钟|分|钟头|秒)\s*(?:又|和)?$',
    ).hasMatch(before);
    for (final part in RegExp(relativePart).allMatches(relative[1]!)) {
      final whole = part[1] == null ? 0 : _quickNumber(part[1]!);
      final hasHalf = part[2] != null || part[4] != null;
      final value = whole == null ? null : whole + (hasHalf ? 0.5 : 0.0);
      if (value == null ||
          value < 0 ||
          value > 100000 ||
          (part[2] != null && part[4] != null)) {
        valid = false;
        break;
      }
      final unitMinutes = part[3] == '天'
          ? 1440
          : part[3] == '分钟'
          ? 1
          : 60;
      minutes += value * unitMinutes;
    }
    if (valid && minutes > 0) {
      due = now.add(Duration(milliseconds: (minutes * 60000).round()));
      title = _quickRemoveTime(title, relative[0]!);
    }
  }
  final anchorMatch = RegExp(r'[#＃]([^\s#＃]+)').firstMatch(title);
  final anchor = anchorMatch?[1] ?? '';
  if (anchorMatch != null) title = title.replaceFirst(anchorMatch[0]!, '');
  title = title.replaceAll(
    RegExp(r'^\s*(?:(?:到时候提醒我|提醒我|记得|帮我)[\s，,：:；;]*)+'),
    '',
  );
  title = title.replaceAll(RegExp(r'\s+'), ' ').trim();
  return ParsedTask(
    title.isEmpty ? input.trim() : title,
    anchor: anchor,
    priority: priority,
    due: due,
    repeat: repeat,
  );
}

DateTime following(DateTime previous, String repeat, int customDays) {
  switch (repeat) {
    case '工作日':
      var d = DateTime(
        previous.year,
        previous.month,
        previous.day + 1,
        previous.hour,
        previous.minute,
      );
      while (d.weekday > 5) {
        d = DateTime(d.year, d.month, d.day + 1, d.hour, d.minute);
      }
      return d;
    case '每周':
      return DateTime(
        previous.year,
        previous.month,
        previous.day + 7,
        previous.hour,
        previous.minute,
      );
    case '每月':
      final last = DateTime(previous.year, previous.month + 2, 0).day;
      return DateTime(
        previous.year,
        previous.month + 1,
        min(previous.day, last),
        previous.hour,
        previous.minute,
      );
    default:
      return DateTime(
        previous.year,
        previous.month,
        previous.day + (repeat == '自定义间隔' ? customDays : 1),
        previous.hour,
        previous.minute,
      );
  }
}

class TaskStore extends ChangeNotifier {
  static const storageKey = 'jide.state.v1';
  List<Task> tasks = [];
  Settings settings = Settings();
  List<String> logs = [];
  Map<String, dynamic> syncMeta = {};
  SharedPreferences? _prefs;
  final StateRepository repository;
  TaskStore({StateRepository? repository})
    : repository = repository ?? StateRepository();
  Map<String, dynamic> _base = {};
  Map<String, dynamic> _scheduled = {};
  Map<String, dynamic>? _failedBase;
  String? storageError;
  Future<void> _writes = Future.value();

  Map<String, dynamic> _snapshot() => decodeState(
    jsonEncode({
      'schema': 1,
      'tasks': tasks.map((t) => t.toJson()).toList(),
      'settings': settings.toJson(),
      'logs': logs,
      'syncMeta': syncMeta,
    }),
  );

  void _apply(Map<String, dynamic> data) {
    final existing = {for (final task in tasks) task.id: task};
    tasks = (data['tasks'] as List? ?? []).map((e) {
      final raw = Map<String, dynamic>.from(e as Map);
      final previous = existing[raw['id']];
      return previous != null && sameState(previous.toJson(), raw)
          ? previous
          : Task.fromJson(raw);
    }).toList();
    settings = Settings.fromJson(
      Map<String, dynamic>.from(data['settings'] as Map? ?? {}),
    );
    logs = (data['logs'] as List? ?? []).cast<String>();
    syncMeta = Map<String, dynamic>.from(data['syncMeta'] as Map? ?? {});
  }

  Future<void> load() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      final raw = _prefs!.getString(storageKey);
      var data = repository.supported ? await repository.read() : null;
      if (data == null && raw != null) {
        data = decodeState(raw);
        if (repository.supported) data = await repository.save({}, data);
      }
      if (data != null) _apply(data);
      _base = _snapshot();
      _scheduled = _base;
      tickRecurrences(DateTime.now());
    } catch (e) {
      storageError = '本地数据读取失败：$e';
    }
    notifyListeners();
  }

  Future<void> reload() async {
    if (!repository.supported) return;
    await _writes;
    final atRead = _failedBase ?? _base;
    final data = await repository.read();
    if (data == null || sameState(data, _base)) return;
    final current = _snapshot();
    _apply(mergeState(atRead, current, data));
    _base = data;
    _scheduled = _snapshot();
    notifyListeners();
  }

  void log(String message) {
    logs.insert(0, '${DateTime.now().toIso8601String()}  $message');
    if (logs.length > 150) logs.removeRange(150, logs.length);
  }

  Future<void> persist() {
    final snapshot = _snapshot();
    final previous = _scheduled;
    _scheduled = snapshot;
    _writes = _writes.then((_) async {
      final baseline = _failedBase ?? previous;
      try {
        if (repository.supported) {
          final saved = await repository.save(baseline, snapshot);
          final current = _snapshot();
          if (!sameState(saved, snapshot)) {
            _apply(mergeState(snapshot, current, saved));
            if (sameState(_scheduled, snapshot)) _scheduled = _snapshot();
            notifyListeners();
          }
          _base = saved;
        } else {
          _prefs ??= await SharedPreferences.getInstance();
          if (!await _prefs!.setString(storageKey, jsonEncode(snapshot))) {
            throw StateError('写入未完成');
          }
          _base = snapshot;
        }
        _failedBase = null;
        storageError = null;
      } catch (e) {
        _failedBase ??= baseline;
        storageError = '保存失败，请导出备份：$e';
        notifyListeners();
      }
    });
    notifyListeners();
    return _writes;
  }

  Future<void> flush() => _writes;

  Future<List<Map<String, dynamic>>> readAiJobs() async {
    if (repository.supported) return repository.readAiJobs();
    _prefs ??= await SharedPreferences.getInstance();
    final raw = _prefs!.getString('jide.ai.jobs.v1');
    return raw == null
        ? []
        : (jsonDecode(raw) as List)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
  }

  Future<void> putAiJob(Map<String, dynamic> job) async {
    if (repository.supported) return repository.putAiJob(job);
    final jobs = await readAiJobs();
    jobs.removeWhere((e) => e['job_id'] == job['job_id']);
    jobs.add(job);
    if (!await _prefs!.setString('jide.ai.jobs.v1', jsonEncode(jobs))) {
      throw StateError('AI 作业保存失败');
    }
  }

  Future<void> removeAiJob(String id) async {
    if (repository.supported) return repository.removeAiJob(id);
    final jobs = await readAiJobs();
    jobs.removeWhere((e) => e['job_id'] == id);
    if (!await _prefs!.setString('jide.ai.jobs.v1', jsonEncode(jobs))) {
      throw StateError('AI 作业更新失败');
    }
  }

  List<Task> get pending {
    final list = tasks.where((t) => t.pending).toList();
    list.sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      final p = a.priority.compareTo(b.priority);
      if (p != 0) return p;
      final d = (a.due ?? DateTime(9999)).compareTo(b.due ?? DateTime(9999));
      return d != 0 ? d : a.createdAt.compareTo(b.createdAt);
    });
    return list;
  }

  Task addQuick(String text) => addParsed(text, parseQuick(text));

  Task addParsed(
    String text,
    ParsedTask p, {
    String note = '',
    String source = '本地时间识别',
  }) {
    final task = Task(
      title: p.title,
      note: note,
      original: text.trim(),
      anchor: p.anchor,
      priority: p.priority,
      due: p.due,
      nextReminder: p.due,
      repeat: p.repeat,
    );
    if (task.repeat != '不重复' && task.due != null) {
      task.nextOccurrence = following(task.due!, task.repeat, task.customDays);
    }
    task.event('创建', detail: source);
    tasks.add(task);
    log('已保存任务 ${task.title}');
    persist();
    return task;
  }

  void saveTask(Task task) {
    final index = tasks.indexWhere((t) => t.id == task.id);
    final previous = index < 0 ? null : tasks[index];
    if (previous == null || task.due != previous.due) {
      task.nextReminder = task.due;
      task.fused = false;
      if (previous != null) task.reminders = 0;
    }
    if (task.repeat != '不重复' && task.due != null) {
      if (previous == null ||
          task.repeat != previous.repeat ||
          task.due != previous.due ||
          task.customDays != previous.customDays) {
        task.nextOccurrence = following(
          task.due!,
          task.repeat,
          task.customDays,
        );
      }
    } else {
      task.nextOccurrence = null;
    }
    task.event(
      previous == null
          ? '创建'
          : task.due != previous.due
          ? '改期'
          : '编辑',
    );
    if (index < 0) {
      tasks.add(task);
    } else {
      tasks[index] = task;
    }
    log('已保存 ${task.title}');
    persist();
  }

  void settle(Task task, String status) {
    if (!task.pending) return;
    task.status = status;
    task.settledAt = DateTime.now();
    task.nextReminder = null;
    task.event(status == 'done' ? '完成' : '放弃');
    if (status == 'cancelled') {
      task.nextOccurrence = null;
    } else {
      tickRecurrences(DateTime.now());
    }
    log('${status == 'done' ? '完成' : '放弃'} ${task.title}');
    persist();
  }

  void deleteTask(Task task) {
    tasks.removeWhere((t) => t.id == task.id);
    // Remove only log messages whose title field exactly identifies this task.
    final title = task.title;
    logs.removeWhere(
      (entry) =>
          [
            '已保存任务 $title',
            '已保存 $title',
            '完成 $title',
            '放弃 $title',
            '撤销 $title',
          ].any((message) => entry.endsWith('  $message')) ||
          entry.contains('  稍后提醒 $title → '),
    );
    log('已删除一条任务记录');
    persist();
  }

  void restoreSnapshot(Task snapshot) {
    final i = tasks.indexWhere((t) => t.id == snapshot.id);
    if (i >= 0) {
      tasks[i] = snapshot.clone()..event('撤销');
    } else {
      tasks.add(snapshot.clone()..event('撤销'));
    }
    log('撤销 ${snapshot.title}');
    persist();
  }

  void reopen(Task task) {
    task.status = 'pending';
    task.settledAt = null;
    task.fused = false;
    task.reminders = 0;
    task.nextReminder = task.due == null
        ? null
        : task.due!.isBefore(DateTime.now())
        ? DateTime.now().add(
            Duration(minutes: task.effectiveInterval(settings)),
          )
        : task.due;
    task.event('恢复待办');
    persist();
  }

  void snooze(Task task, DateTime until) {
    task.nextReminder = until;
    task.fused = false;
    task.reminders = 0;
    task.event('稍后提醒', detail: until.toIso8601String());
    log('稍后提醒 ${task.title} → ${dateText(until)}');
    persist();
  }

  void reschedule(Task task, DateTime due) {
    final edit = task.clone();
    edit.due = due;
    saveTask(edit);
  }

  void tickRecurrences(DateTime now) {
    var changed = false;
    for (final task in [...tasks]) {
      if (task.status == 'cancelled' ||
          task.repeat == '不重复' ||
          task.nextOccurrence == null ||
          task.nextOccurrence!.isAfter(now)) {
        continue;
      }
      if (task.pending && !task.generateIfPending) continue;
      // Generate the latest eligible occurrence after a long absence, never an unbounded backlog.
      var due = task.nextOccurrence!;
      var next = following(due, task.repeat, task.customDays);
      while (!next.isAfter(now)) {
        due = next;
        next = following(due, task.repeat, task.customDays);
      }
      final duplicate = tasks.any(
        (t) => t.seriesId == task.seriesId && t.due == due,
      );
      if (!duplicate) {
        final instance = Task(
          title: task.title,
          anchor: task.anchor,
          note: task.note,
          priority: task.priority,
          interval: task.interval,
          repeat: task.repeat,
          customDays: task.customDays,
          generateIfPending: task.generateIfPending,
          due: due,
          nextReminder: due,
          nextOccurrence: next,
          seriesId: task.seriesId,
        );
        instance.event('周期生成');
        tasks.add(instance);
      }
      task.nextOccurrence = null;
      task.event('周期推进');
      changed = true;
    }
    if (changed) persist();
  }

  String exportData() => const JsonEncoder.withIndent('  ').convert({
    'schema': 1,
    'tasks': tasks.map((t) => t.toJson()).toList(),
    'settings': settings.toJson(),
  });
  void importData(String raw) {
    final data = jsonDecode(raw);
    if (data is! Map ||
        data['schema'] != 1 ||
        data['tasks'] is! List ||
        (data['tasks'] as List).length > 10000) {
      throw const FormatException('不是有效的记得备份文件');
    }
    final imported = (data['tasks'] as List)
        .map((t) => Task.fromJson(Map<String, dynamic>.from(t as Map)))
        .toList();
    if (imported.any(
      (t) =>
          t.title.trim().isEmpty ||
          (t.interval != null && (t.interval! < 1 || t.interval! > 1440)) ||
          t.customDays < 1 ||
          t.customDays > 365,
    )) {
      throw const FormatException('备份包含无效任务字段');
    }
    final byId = {for (final t in tasks) t.id: t};
    for (final t in imported) {
      if (!byId.containsKey(t.id) ||
          t.updatedAt.isAfter(byId[t.id]!.updatedAt)) {
        byId[t.id] = t;
      }
    }
    tasks = byId.values.toList();
    log('导入 ${imported.length} 条任务，按修改时间合并');
    persist();
  }
}
