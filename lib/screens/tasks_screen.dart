import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:universal_html/html.dart' as html;
import '../theme.dart';
import '../providers/budget_provider.dart';
import '../providers/language_provider.dart';
import '../models/models.dart';
import 'appointments_view.dart';

const _surfaceLighter = Color(0xFF243A1F);
const _quadColors = <int, Color>{1: kPrimaryColor, 2: Colors.amber, 3: Colors.orangeAccent, 4: Colors.redAccent};
const _quadLabels = <int, String>{1: 'Do First', 2: 'Schedule', 3: 'Delegate', 4: 'Eliminate'};

enum _Sort { manual, due, newest }

enum _When { all, today, tomorrow, week, overdue, noDate, range }

const _sortLabels = <_Sort, String>{_Sort.manual: 'task_sort_manual', _Sort.due: 'task_sort_due', _Sort.newest: 'task_sort_newest'};
const _whenLabels = <_When, String>{
  _When.all: 'task_when_all',
  _When.today: 'Today',
  _When.tomorrow: 'Tomorrow',
  _When.week: 'task_when_week',
  _When.overdue: 'task_when_overdue',
  _When.noDate: 'task_when_nodate',
  _When.range: 'task_when_range',
};

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// Overdue = past its day, or past its hour when it has one.
bool _isOverdue(TimeTask t) {
  if (t.dueAt == null || t.isDone) return false;
  final now = DateTime.now();
  return t.dueHasTime ? t.dueAt!.isBefore(now) : _day(t.dueAt!).isBefore(_day(now));
}

String _fmtTime(BuildContext context, DateTime d) {
  final ar = Provider.of<LanguageProvider>(context, listen: false).locale == 'ar';
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final suffix = d.hour < 12 ? (ar ? 'ص' : 'AM') : (ar ? 'م' : 'PM');
  return '$h:${d.minute.toString().padLeft(2, '0')} $suffix';
}

String _fmtDue(BuildContext context, TimeTask t) {
  final d = t.dueAt!;
  final diff = _day(d).difference(_day(DateTime.now())).inDays;
  final dayText = diff == 0
      ? context.t('Today')
      : diff == 1
          ? context.t('Tomorrow')
          : diff == -1
              ? context.t('Yesterday')
              : '${d.day}/${d.month}${d.year != DateTime.now().year ? '/${d.year}' : ''}';
  return t.dueHasTime ? '$dayText · ${_fmtTime(context, d)}' : dayText;
}

String _loadPref(String key, String fallback) {
  try {
    return html.window.localStorage[key] ?? fallback;
  } catch (_) {
    return fallback;
  }
}

void _savePref(String key, String value) {
  try {
    html.window.localStorage[key] = value;
  } catch (_) {}
}

/// Filter values: 0 = all, 1..4 = quadrant, -1 = completed.
class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  static const _completedFilter = -1;
  static const _legacyKey = 'naseh_tasks';
  static const _legacyImportedKey = 'naseh_tasks_imported';
  static const _sortKey = 'naseh_tasks_sort';
  static const _sectionKey = 'naseh_tasks_section';

  int _filter = 0;
  /// Tasks or the nested "مواعيدي" (appointments) page; remembered per browser.
  bool _appointments = _loadPref(_sectionKey, 'tasks') == 'appointments';
  int _newTaskQuadrant = 1;
  _Sort _sort = _Sort.values.firstWhere((s) => s.name == _loadPref(_sortKey, 'manual'), orElse: () => _Sort.manual);
  _When _when = _When.all;
  DateTimeRange? _range;
  bool _showCompleted = false;
  final _inputCtrl = TextEditingController();
  final _inputFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _inputFocus.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) => _importLegacyTasks());
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  /// The old standalone tasks page kept tasks in this browser's localStorage; move them to the account once.
  Future<void> _importLegacyTasks() async {
    try {
      final storage = html.window.localStorage;
      final raw = storage[_legacyKey];
      if (raw == null || storage[_legacyImportedKey] == '1') return;
      final provider = Provider.of<BudgetProvider>(context, listen: false);
      if (provider.currentUser == null) return;
      final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
      for (final t in list) {
        final text = (t['text'] ?? '').toString().trim();
        if (text.isEmpty) continue;
        final category = t['category'];
        await provider.importTimeTask(
          text,
          note: category == 'work' ? 'عمل' : category == 'personal' ? 'شخصي' : '',
          quadrant: category == 'work' ? 1 : 2,
          isDone: t['completed'] == true,
        );
      }
      storage[_legacyImportedKey] = '1';
      if (mounted && list.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: kSurfaceColor,
          content: Text(context.t('legacy_tasks_imported').replaceAll('{0}', '${list.length}')),
        ));
      }
    } catch (e) {
      debugPrint('Legacy tasks import skipped: $e');
    }
  }

  void _setAppointments(bool on) {
    setState(() => _appointments = on);
    _savePref(_sectionKey, on ? 'appointments' : 'tasks');
  }

  Widget _sectionSwitch(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: SegmentedButton<bool>(
          segments: [
            ButtonSegment(value: false, icon: const Icon(Icons.checklist_rounded, size: 18), label: Text(context.t('My Tasks'))),
            ButtonSegment(value: true, icon: const Icon(Icons.event_rounded, size: 18), label: Text(context.t('appt_title'))),
          ],
          selected: {_appointments},
          showSelectedIcon: false,
          onSelectionChanged: (s) => _setAppointments(s.first),
          style: ButtonStyle(
            foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.black : kSubtextColor),
            backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? kPrimaryColor : Colors.transparent),
          ),
        ),
      );

  void _addTask(BudgetProvider provider) {
    final text = _inputCtrl.text.trim();
    if (text.isEmpty) return;
    final quadrant = _filter >= 1 ? _filter : _newTaskQuadrant;
    provider.addTimeTask(text, '', quadrant);
    _inputCtrl.clear();
    _inputFocus.requestFocus();
  }

  String _filterTitle(BuildContext context) {
    if (_filter == 0) return context.t('My Tasks');
    if (_filter == _completedFilter) return context.t('Completed');
    return context.t(_quadLabels[_filter]!);
  }

  bool _matchesWhen(TimeTask t) {
    final due = t.dueAt == null ? null : _day(t.dueAt!);
    final today = _day(DateTime.now());
    switch (_when) {
      case _When.all:
        return true;
      case _When.today:
        return due != null && !due.isAfter(today); // today plus anything overdue
      case _When.tomorrow:
        return due == today.add(const Duration(days: 1));
      case _When.week:
        return due != null && !due.isAfter(today.add(const Duration(days: 6)));
      case _When.overdue:
        return _isOverdue(t);
      case _When.noDate:
        return due == null;
      case _When.range:
        return _range == null || (due != null && !due.isBefore(_day(_range!.start)) && !due.isAfter(_day(_range!.end)));
    }
  }

  void _sortList(List<TimeTask> list) {
    switch (_sort) {
      case _Sort.manual:
        list.sort(BudgetProvider.compareManualOrder);
      case _Sort.due:
        // Dated tasks by when they're due (all-day ones at the end of their day), undated ones after.
        DateTime key(TimeTask t) => t.dueHasTime ? t.dueAt! : _day(t.dueAt!).add(const Duration(hours: 23, minutes: 59));
        list.sort((a, b) {
          if (a.dueAt == null || b.dueAt == null) {
            if (a.dueAt == null && b.dueAt == null) return BudgetProvider.compareManualOrder(a, b);
            return a.dueAt == null ? 1 : -1;
          }
          return key(a).compareTo(key(b));
        });
      case _Sort.newest:
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<BudgetProvider>(context);
    final all = provider.timeTasks;
    bool inList(TimeTask t) => _filter < 1 || t.quadrant == _filter;
    final showingCompleted = _filter == _completedFilter;
    final open = all.where((t) => !showingCompleted && !t.isDone && inList(t) && _matchesWhen(t)).toList();
    final done = all.where((t) => t.isDone && inList(t) && _matchesWhen(t)).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    _sortList(open);
    final remaining = all.where((t) => !t.isDone).length;

    return LayoutBuilder(builder: (context, constraints) {
      final isMobile = constraints.maxWidth < 768;
      final main = _appointments ? AppointmentsView(isMobile: isMobile) : _mainContent(context, provider, open, done, remaining, isMobile);
      if (isMobile) return Column(children: [_sectionSwitch(context), Expanded(child: main)]);
      return Row(
        children: [
          _sidebar(context, all),
          Expanded(child: main),
        ],
      );
    });
  }

  // ── Sidebar (desktop) ────────────────────────────────────────────────────
  Widget _sidebar(BuildContext context, List<TimeTask> all) {
    int countFor(int f) => f == 0
        ? all.where((t) => !t.isDone).length
        : f == _completedFilter
            ? all.where((t) => t.isDone).length
            : all.where((t) => t.quadrant == f && !t.isDone).length;

    return Container(
      width: 260,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: kSurfaceColor,
        border: BorderDirectional(end: BorderSide(color: kPrimaryColor.withOpacity(0.1))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: kPrimaryColor,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: [BoxShadow(color: kPrimaryColor.withOpacity(0.3), blurRadius: 15)],
                ),
                child: const Icon(Icons.check_rounded, color: Colors.black, size: 20),
              ),
              const SizedBox(width: 12),
              Text('Naseh Tasks', style: GoogleFonts.manrope(fontSize: 20, fontWeight: FontWeight.w900, color: kPrimaryColor)),
            ],
          ),
          const SizedBox(height: 40),
          _sectionTitle(context.t('Lists')),
          _sideItem(0, Icons.checklist_rounded, context.t('My Tasks'), countFor(0)),
          for (final q in _quadLabels.keys)
            _sideItem(q, Icons.circle, context.t(_quadLabels[q]!), countFor(q), dotColor: _quadColors[q]),
          const SizedBox(height: 24),
          _sectionTitle(context.t('Status')),
          _sideItem(_completedFilter, Icons.check_circle_rounded, context.t('Completed'), countFor(_completedFilter)),
          const SizedBox(height: 24),
          _sectionTitle(context.t('appt_title')),
          _sideItem(0, Icons.event_rounded, context.t('appt_title'), 0, appointments: true),
        ],
      ),
    );
  }

  Widget _sectionTitle(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(text.toUpperCase(),
            style: const TextStyle(fontSize: 12, letterSpacing: 1.5, color: kSubtextColor, fontWeight: FontWeight.w700)),
      );

  Widget _sideItem(int filter, IconData icon, String label, int count, {Color? dotColor, bool appointments = false}) {
    final active = appointments ? _appointments : !_appointments && _filter == filter;
    return _HoverBuilder(
      builder: (hovered) => GestureDetector(
        onTap: () {
          if (!appointments) setState(() => _filter = filter);
          _setAppointments(appointments);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          decoration: BoxDecoration(
            color: active
                ? kPrimaryColor.withOpacity(0.15)
                : hovered
                    ? kPrimaryColor.withOpacity(0.05)
                    : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              if (dotColor != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: Container(width: 10, height: 10, decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle)),
                )
              else
                Icon(icon, size: 20, color: active ? kPrimaryColor : (hovered ? kTextColor : kSubtextColor)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(label,
                    style: TextStyle(
                      color: active ? kPrimaryColor : (hovered ? kTextColor : kSubtextColor),
                      fontWeight: active ? FontWeight.w600 : FontWeight.normal,
                      fontSize: 14,
                    )),
              ),
              if (count > 0)
                Text('$count', style: TextStyle(color: active ? kPrimaryColor : kSubtextColor, fontSize: 12, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ),
    );
  }

  // ── Main content ─────────────────────────────────────────────────────────
  Widget _mainContent(BuildContext context, BudgetProvider provider, List<TimeTask> open, List<TimeTask> done, int remaining, bool isMobile) {
    final showingCompleted = _filter == _completedFilter;
    final canDrag = _sort == _Sort.manual && !showingCompleted;
    Widget card(TimeTask t, {int? dragIndex}) => Padding(
          key: ValueKey(t.id),
          padding: const EdgeInsets.only(bottom: 12),
          child: _TaskCard(task: t, dragIndex: dragIndex, isMobile: isMobile),
        );

    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: AlignmentDirectional.topEnd,
          radius: 1.4,
          colors: [Color(0xFF1A2B17), Color(0xFF0D1A0A)],
        ),
      ),
      child: ListView(
        padding: EdgeInsets.all(isMobile ? 20 : 40),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(_filterTitle(context), style: GoogleFonts.readexPro(fontSize: isMobile ? 26 : 32, fontWeight: FontWeight.w800, color: kTextColor)),
                  Text(context.t('tasks_remaining').replaceAll('{0}', '$remaining'),
                      style: const TextStyle(color: kSubtextColor, fontSize: 14)),
                  SizedBox(height: isMobile ? 16 : 32),
                  if (isMobile) ...[_mobileFilters(context), const SizedBox(height: 16)],
                  if (!showingCompleted) ...[_inputBar(context, provider), const SizedBox(height: 16)],
                  _toolbar(context, showingCompleted),
                  const SizedBox(height: 16),
                  if (showingCompleted) ...[
                    if (done.isEmpty) _emptyState(context) else for (final t in done) card(t),
                  ] else ...[
                    if (open.isEmpty)
                      _emptyState(context)
                    else if (canDrag)
                      ReorderableListView(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        buildDefaultDragHandles: false,
                        proxyDecorator: (child, _, __) => Material(color: Colors.transparent, elevation: 12, shadowColor: Colors.black, child: child),
                        onReorder: (from, to) {
                          final list = [...open];
                          final moved = list.removeAt(from);
                          list.insert(to > from ? to - 1 : to, moved);
                          provider.reorderTimeTasks(list);
                        },
                        children: [for (var i = 0; i < open.length; i++) card(open[i], dragIndex: i)],
                      )
                    else
                      for (final t in open) card(t),
                    if (done.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _completedHeader(context, done.length),
                      if (_showCompleted) ...[const SizedBox(height: 12), for (final t in done) card(t)],
                    ],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Completed tasks stay folded under this header until the user opens it.
  Widget _completedHeader(BuildContext context, int count) {
    return _HoverBuilder(
      builder: (hovered) => GestureDetector(
        onTap: () => setState(() => _showCompleted = !_showCompleted),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: hovered ? kPrimaryColor.withOpacity(0.05) : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(children: [
            AnimatedRotation(
              turns: _showCompleted ? 0 : -0.25,
              duration: const Duration(milliseconds: 200),
              child: const Icon(Icons.expand_more_rounded, color: kSubtextColor),
            ),
            const SizedBox(width: 8),
            Text('${context.t('Completed')} ($count)',
                style: const TextStyle(color: kSubtextColor, fontWeight: FontWeight.w700, fontSize: 14)),
          ]),
        ),
      ),
    );
  }

  /// Time filter chips and the sort menu.
  Widget _toolbar(BuildContext context, bool showingCompleted) {
    String whenLabel(_When w) {
      if (w == _When.range && _range != null) return '${_range!.start.day}/${_range!.start.month} → ${_range!.end.day}/${_range!.end.month}';
      return context.t(_whenLabels[w]!);
    }

    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 34,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _When.values.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (_, i) {
                final w = _When.values[i];
                final active = _when == w;
                final color = w == _When.overdue ? Colors.redAccent : kPrimaryColor;
                return GestureDetector(
                  onTap: () async {
                    if (w == _When.range) {
                      final now = DateTime.now();
                      final picked = await showDateRangePicker(
                        context: context,
                        firstDate: DateTime(now.year - 2),
                        lastDate: DateTime(now.year + 3),
                        initialDateRange: _range ?? DateTimeRange(start: _day(now), end: _day(now).add(const Duration(days: 7))),
                      );
                      if (picked == null) return;
                      setState(() {
                        _range = picked;
                        _when = _When.range;
                      });
                      return;
                    }
                    setState(() => _when = w);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: active ? color.withOpacity(0.15) : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: active ? color.withOpacity(0.5) : Colors.white10),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (w == _When.range) ...[Icon(Icons.date_range_rounded, size: 14, color: active ? color : kSubtextColor), const SizedBox(width: 4)],
                      Text(whenLabel(w),
                          style: TextStyle(color: active ? color : kSubtextColor, fontSize: 12, fontWeight: active ? FontWeight.w700 : FontWeight.normal)),
                    ]),
                  ),
                );
              },
            ),
          ),
        ),
        if (!showingCompleted) ...[
          const SizedBox(width: 8),
          PopupMenuButton<_Sort>(
            tooltip: context.t('task_sort'),
            color: kSurfaceColor,
            initialValue: _sort,
            onSelected: (s) {
              setState(() => _sort = s);
              _savePref(_sortKey, s.name);
            },
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: Colors.white10)),
            itemBuilder: (_) => [
              for (final s in _Sort.values)
                PopupMenuItem(
                  value: s,
                  child: Row(children: [
                    Icon(
                        s == _Sort.manual
                            ? Icons.drag_indicator_rounded
                            : s == _Sort.due
                                ? Icons.schedule_rounded
                                : Icons.new_releases_outlined,
                        size: 18,
                        color: s == _sort ? kPrimaryColor : kSubtextColor),
                    const SizedBox(width: 10),
                    Text(context.t(_sortLabels[s]!), style: TextStyle(color: s == _sort ? kPrimaryColor : kTextColor)),
                  ]),
                ),
              if (_sort != _Sort.manual)
                PopupMenuItem(
                  onTap: _keepCurrentOrder,
                  child: Row(children: [
                    const Icon(Icons.push_pin_outlined, size: 18, color: kSubtextColor),
                    const SizedBox(width: 10),
                    Text(context.t('task_keep_order')),
                  ]),
                ),
            ],
            child: Container(
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white10)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.sort_rounded, size: 16, color: kSubtextColor),
                const SizedBox(width: 4),
                Text(context.t(_sortLabels[_sort]!), style: const TextStyle(color: kSubtextColor, fontSize: 12)),
              ]),
            ),
          ),
        ],
      ],
    );
  }

  /// Turns the current sort (by due date / newest) into the hand-arranged order, so you can keep dragging from there.
  void _keepCurrentOrder() {
    final provider = Provider.of<BudgetProvider>(context, listen: false);
    final list = provider.timeTasks.where((t) => !t.isDone).toList();
    _sortList(list);
    provider.reorderTimeTasks(list);
    setState(() => _sort = _Sort.manual);
    _savePref(_sortKey, _Sort.manual.name);
  }

  Widget _mobileFilters(BuildContext context) {
    final filters = [0, ..._quadLabels.keys, _completedFilter];
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: filters.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final f = filters[i];
          final active = _filter == f;
          final label = f == 0 ? context.t('My Tasks') : f == _completedFilter ? context.t('Completed') : context.t(_quadLabels[f]!);
          return GestureDetector(
            onTap: () => setState(() => _filter = f),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: active ? kPrimaryColor.withOpacity(0.15) : kSurfaceColor,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: active ? kPrimaryColor.withOpacity(0.5) : Colors.white10),
              ),
              child: Text(label,
                  style: TextStyle(color: active ? kPrimaryColor : kSubtextColor, fontWeight: active ? FontWeight.w600 : FontWeight.normal, fontSize: 13)),
            ),
          );
        },
      ),
    );
  }

  Widget _inputBar(BuildContext context, BudgetProvider provider) {
    final focused = _inputFocus.hasFocus;
    final showQuadPicker = _filter < 1;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: kSurfaceColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: focused ? kPrimaryColor : kPrimaryColor.withOpacity(0.1)),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.3), blurRadius: 20, offset: const Offset(0, 4)),
          if (focused) BoxShadow(color: kPrimaryColor.withOpacity(0.1), blurRadius: 20),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _inputCtrl,
              focusNode: _inputFocus,
              onSubmitted: (_) => _addTask(provider),
              style: const TextStyle(fontSize: 16, color: kTextColor),
              cursorColor: kPrimaryColor,
              decoration: InputDecoration(
                hintText: context.t('Add a new task...'),
                hintStyle: const TextStyle(color: kSubtextColor),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              ),
            ),
          ),
          if (showQuadPicker) _quadPicker(context),
          const SizedBox(width: 6),
          _HoverBuilder(
            builder: (hovered) => GestureDetector(
              onTap: () => _addTask(provider),
              child: AnimatedScale(
                scale: hovered ? 1.05 : 1.0,
                duration: const Duration(milliseconds: 200),
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: kPrimaryColor, borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.add_rounded, color: Colors.black, size: 26),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }

  Widget _quadPicker(BuildContext context) {
    final color = _quadColors[_newTaskQuadrant]!;
    return PopupMenuButton<int>(
      tooltip: context.t('Quadrant'),
      color: kSurfaceColor,
      initialValue: _newTaskQuadrant,
      onSelected: (q) => setState(() => _newTaskQuadrant = q),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: Colors.white10)),
      itemBuilder: (_) => [
        for (final q in _quadLabels.keys)
          PopupMenuItem(
            value: q,
            child: Row(children: [
              Container(width: 10, height: 10, decoration: BoxDecoration(color: _quadColors[q], shape: BoxShape.circle)),
              const SizedBox(width: 10),
              Text(context.t(_quadLabels[q]!)),
            ]),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withOpacity(0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withOpacity(0.35)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(context.t(_quadLabels[_newTaskQuadrant]!), style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
          Icon(Icons.expand_more_rounded, size: 16, color: color),
        ]),
      ),
    );
  }

  Widget _emptyState(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 60),
      child: Column(
        children: [
          Icon(Icons.assignment_rounded, size: 64, color: kSubtextColor.withOpacity(0.2)),
          const SizedBox(height: 20),
          Text(context.t('No tasks right now'),
              style: const TextStyle(color: kSubtextColor, fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(context.t(_when == _When.all ? 'tasks_empty_hint' : 'tasks_empty_filter'),
              textAlign: TextAlign.center, style: const TextStyle(color: kSubtextColor, fontSize: 14)),
        ],
      ),
    );
  }
}

// ── Task card ──────────────────────────────────────────────────────────────────
class _TaskCard extends StatefulWidget {
  final TimeTask task;
  final int? dragIndex; // set when the list can be rearranged by dragging
  final bool isMobile;
  const _TaskCard({required this.task, this.dragIndex, required this.isMobile});

  @override
  State<_TaskCard> createState() => _TaskCardState();
}

class _TaskCardState extends State<_TaskCard> with SingleTickerProviderStateMixin {
  bool _hovered = false;
  late final AnimationController _entry =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 400))..forward();

  @override
  void dispose() {
    _entry.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<BudgetProvider>(context, listen: false);
    final t = widget.task;
    final qColor = _quadColors[t.quadrant.clamp(1, 4)]!;
    final isTouch = widget.isMobile;
    final curve = CurvedAnimation(parent: _entry, curve: Curves.easeOut);
    final overdue = _isOverdue(t);
    final stepsDone = t.steps.where((s) => s.done).length;

    Widget card = AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      transform: Matrix4.translationValues(0, _hovered ? -2 : 0, 0),
      padding: EdgeInsetsDirectional.fromSTEB(widget.dragIndex != null && !isTouch ? 8 : 20, 14, 8, 14),
      decoration: BoxDecoration(
        color: _hovered ? _surfaceLighter : kSurfaceColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _hovered ? kPrimaryColor.withOpacity(0.2) : Colors.white.withOpacity(0.03)),
      ),
      child: Row(
        children: [
          if (widget.dragIndex != null && !isTouch)
            ReorderableDragStartListener(
              index: widget.dragIndex!,
              child: MouseRegion(
                cursor: SystemMouseCursors.grab,
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: Icon(Icons.drag_indicator_rounded, size: 20, color: kSubtextColor.withOpacity(_hovered ? 0.9 : 0.35)),
                ),
              ),
            ),
          GestureDetector(
            onTap: () => provider.toggleTimeTaskDone(t),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: t.isDone ? kPrimaryColor : Colors.transparent,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: t.isDone ? kPrimaryColor : kSubtextColor, width: 2),
              ),
              child: AnimatedOpacity(
                opacity: t.isDone ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                child: const Icon(Icons.check_rounded, size: 16, color: Colors.black),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _StrikeText(text: t.title, done: t.isDone),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(width: 7, height: 7, decoration: BoxDecoration(color: qColor, shape: BoxShape.circle)),
                      const SizedBox(width: 6),
                      Text(context.t(_quadLabels[t.quadrant.clamp(1, 4)]!),
                          style: TextStyle(color: qColor.withOpacity(0.85), fontSize: 11, fontWeight: FontWeight.w600)),
                    ]),
                    if (t.dueAt != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: (overdue ? Colors.redAccent : kPrimaryColor).withOpacity(0.1),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.schedule_rounded, size: 12, color: overdue ? Colors.redAccent : kSubtextColor),
                          const SizedBox(width: 4),
                          Text(_fmtDue(context, t),
                              style: TextStyle(color: overdue ? Colors.redAccent : kSubtextColor, fontSize: 11, fontWeight: FontWeight.w600)),
                        ]),
                      ),
                    if (t.steps.isNotEmpty)
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.checklist_rounded, size: 13, color: stepsDone == t.steps.length ? kPrimaryColor : kSubtextColor),
                        const SizedBox(width: 3),
                        Text('$stepsDone/${t.steps.length}',
                            style: TextStyle(color: stepsDone == t.steps.length ? kPrimaryColor : kSubtextColor, fontSize: 11)),
                      ]),
                    if (t.note.isNotEmpty)
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 320),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.notes_rounded, size: 13, color: kSubtextColor),
                          const SizedBox(width: 3),
                          Flexible(
                            child: Text(t.note.split('\n').first,
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: kSubtextColor, fontSize: 11)),
                          ),
                        ]),
                      ),
                  ],
                ),
              ],
            ),
          ),
          AnimatedOpacity(
            opacity: _hovered || isTouch ? 1 : 0,
            duration: const Duration(milliseconds: 200),
            child: IconButton(
              onPressed: t.id == null ? null : () => provider.deleteTimeTask(t.id!),
              icon: const Icon(Icons.delete_outline_rounded, size: 20),
              color: const Color(0xFF666666),
              hoverColor: const Color(0x1AFF4D4D),
              style: IconButton.styleFrom(foregroundColor: const Color(0xFF888888)),
              tooltip: context.t('Delete'),
            ),
          ),
        ],
      ),
    );

    card = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(onTap: () => showTaskDetails(context, t), child: card),
    );
    // On phones the whole card is the handle: press and hold, then drag.
    if (widget.dragIndex != null && isTouch) card = ReorderableDelayedDragStartListener(index: widget.dragIndex!, child: card);

    return FadeTransition(
      opacity: curve,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, -0.25), end: Offset.zero).animate(curve),
        child: card,
      ),
    );
  }
}

// ── Task details (title, details text, checklist steps, due date/time, box) ───────────
Future<void> showTaskDetails(BuildContext context, TimeTask task) {
  final isMobile = MediaQuery.of(context).size.width < 768;
  if (isMobile) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: kSurfaceColor,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.9),
          child: _TaskDetails(task: task),
        ),
      ),
    );
  }
  return showDialog(
    context: context,
    builder: (_) => Dialog(
      backgroundColor: kSurfaceColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: BorderSide(color: kPrimaryColor.withOpacity(0.15))),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 580, maxHeight: MediaQuery.of(context).size.height * 0.85),
        child: _TaskDetails(task: task),
      ),
    ),
  );
}

class _TaskDetails extends StatefulWidget {
  final TimeTask task;
  const _TaskDetails({required this.task});

  @override
  State<_TaskDetails> createState() => _TaskDetailsState();
}

class _TaskDetailsState extends State<_TaskDetails> {
  late final BudgetProvider _provider;
  late final _title = TextEditingController(text: widget.task.title);
  late final _note = TextEditingController(text: widget.task.note);
  final _newStep = TextEditingController();
  final _newStepFocus = FocusNode();
  late List<TaskStep> _steps = [...widget.task.steps];
  late final List<TextEditingController> _stepCtrls = [for (final s in widget.task.steps) TextEditingController(text: s.text)];
  late int _quadrant = widget.task.quadrant;
  late DateTime? _due = widget.task.dueAt;
  late bool _hasTime = widget.task.dueHasTime;
  bool _deleted = false;

  @override
  void initState() {
    super.initState();
    _provider = Provider.of<BudgetProvider>(context, listen: false);
  }

  /// Closing the panel any way (button, tap outside, swipe down) saves what changed.
  @override
  void dispose() {
    if (!_deleted) _save();
    for (final c in [_title, _note, _newStep, ..._stepCtrls]) {
      c.dispose();
    }
    _newStepFocus.dispose();
    super.dispose();
  }

  List<TaskStep> _currentSteps() => [
        for (var i = 0; i < _steps.length; i++)
          if (_stepCtrls[i].text.trim().isNotEmpty) TaskStep(_stepCtrls[i].text.trim(), done: _steps[i].done),
        if (_newStep.text.trim().isNotEmpty) TaskStep(_newStep.text.trim()),
      ];

  /// Runs after the frame, since it's also called from dispose while the tree is locked.
  void _save({bool? isDone}) {
    final t = widget.task;
    final title = _title.text.trim().isEmpty ? t.title : _title.text.trim();
    final steps = _currentSteps();
    final changed = isDone != null ||
        title != t.title ||
        _note.text != t.note ||
        _quadrant != t.quadrant ||
        _due != t.dueAt ||
        _hasTime != t.dueHasTime ||
        jsonEncode(steps.map((s) => s.toMap()).toList()) != jsonEncode(t.steps.map((s) => s.toMap()).toList());
    if (!changed || t.id == null) return;
    final updated = t.copyWith(
      title: title,
      note: _note.text,
      quadrant: _quadrant,
      isDone: isDone,
      dueAt: _due,
      clearDue: _due == null,
      dueHasTime: _hasTime,
      steps: steps,
    );
    Future.microtask(() => _provider.updateTimeTask(updated));
  }

  void _addStep() {
    final text = _newStep.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _steps.add(TaskStep(text));
      _stepCtrls.add(TextEditingController(text: text));
      _newStep.clear();
    });
    _newStepFocus.requestFocus();
  }

  void _setDay(DateTime day) {
    setState(() => _due = _hasTime && _due != null ? DateTime(day.year, day.month, day.day, _due!.hour, _due!.minute) : _day(day));
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _due ?? now,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null) _setDay(picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _due != null && _hasTime ? TimeOfDay.fromDateTime(_due!) : const TimeOfDay(hour: 9, minute: 0),
    );
    if (picked == null) return;
    final day = _due ?? DateTime.now();
    setState(() {
      _due = DateTime(day.year, day.month, day.day, picked.hour, picked.minute);
      _hasTime = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final today = _day(DateTime.now());
    final dueDay = _due == null ? null : _day(_due!);
    Widget dayChip(String label, DateTime day) {
      final active = dueDay == day;
      return ChoiceChip(
        label: Text(label),
        selected: active,
        onSelected: (_) => _setDay(day),
        selectedColor: kPrimaryColor.withOpacity(0.2),
        backgroundColor: Colors.transparent,
        side: BorderSide(color: active ? kPrimaryColor.withOpacity(0.6) : Colors.white12),
        labelStyle: TextStyle(color: active ? kPrimaryColor : kSubtextColor, fontSize: 12),
        showCheckmark: false,
      );
    }

    final preview = _due == null ? null : TimeTask(title: '', note: '', quadrant: 1, dueAt: _due, dueHasTime: _hasTime);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            Expanded(
              child: TextField(
                controller: _title,
                style: GoogleFonts.readexPro(fontSize: 22, fontWeight: FontWeight.w700, color: kTextColor),
                cursorColor: kPrimaryColor,
                maxLines: null,
                decoration: InputDecoration(border: InputBorder.none, hintText: context.t('task_title_hint'), hintStyle: const TextStyle(color: kSubtextColor)),
              ),
            ),
            IconButton(
              tooltip: context.t('Delete'),
              icon: const Icon(Icons.delete_outline_rounded, color: kSubtextColor),
              onPressed: () {
                _deleted = true;
                if (widget.task.id != null) _provider.deleteTimeTask(widget.task.id!);
                Navigator.of(context).pop();
              },
            ),
            IconButton(
              tooltip: context.t('Close'),
              icon: const Icon(Icons.close_rounded, color: kSubtextColor),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ]),
          const SizedBox(height: 8),
          // box
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final q in _quadLabels.keys)
              ChoiceChip(
                avatar: Container(width: 8, height: 8, decoration: BoxDecoration(color: _quadColors[q], shape: BoxShape.circle)),
                label: Text(context.t(_quadLabels[q]!)),
                selected: _quadrant == q,
                onSelected: (_) => setState(() => _quadrant = q),
                selectedColor: _quadColors[q]!.withOpacity(0.18),
                backgroundColor: Colors.transparent,
                side: BorderSide(color: _quadrant == q ? _quadColors[q]!.withOpacity(0.6) : Colors.white12),
                labelStyle: TextStyle(color: _quadrant == q ? _quadColors[q] : kSubtextColor, fontSize: 12),
                showCheckmark: false,
              ),
          ]),
          const SizedBox(height: 20),
          // due date / time
          Row(children: [
            const Icon(Icons.schedule_rounded, size: 18, color: kSubtextColor),
            const SizedBox(width: 8),
            Text(context.t('task_due'), style: const TextStyle(color: kSubtextColor, fontWeight: FontWeight.w700)),
            const Spacer(),
            if (preview != null)
              Text(_fmtDue(context, preview),
                  style: TextStyle(color: _isOverdue(preview) ? Colors.redAccent : kPrimaryColor, fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            dayChip(context.t('Today'), today),
            dayChip(context.t('Tomorrow'), today.add(const Duration(days: 1))),
            dayChip(context.t('task_next_week'), today.add(const Duration(days: 7))),
            ActionChip(
              avatar: const Icon(Icons.calendar_month_rounded, size: 16, color: kSubtextColor),
              label: Text(context.t('task_pick_date')),
              onPressed: _pickDate,
              backgroundColor: Colors.transparent,
              side: const BorderSide(color: Colors.white12),
              labelStyle: const TextStyle(color: kSubtextColor, fontSize: 12),
            ),
            ActionChip(
              avatar: Icon(Icons.access_time_rounded, size: 16, color: _hasTime ? kPrimaryColor : kSubtextColor),
              label: Text(_hasTime && _due != null ? _fmtTime(context, _due!) : context.t('task_add_time')),
              onPressed: _pickTime,
              backgroundColor: Colors.transparent,
              side: BorderSide(color: _hasTime ? kPrimaryColor.withOpacity(0.6) : Colors.white12),
              labelStyle: TextStyle(color: _hasTime ? kPrimaryColor : kSubtextColor, fontSize: 12),
            ),
            if (_hasTime)
              IconButton(
                tooltip: context.t('task_remove_time'),
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.timer_off_outlined, size: 18, color: kSubtextColor),
                onPressed: () => setState(() {
                  _hasTime = false;
                  if (_due != null) _due = _day(_due!);
                }),
              ),
            if (_due != null)
              TextButton(
                onPressed: () => setState(() {
                  _due = null;
                  _hasTime = false;
                }),
                child: Text(context.t('task_clear_due'), style: const TextStyle(color: kSubtextColor, fontSize: 12)),
              ),
          ]),
          const SizedBox(height: 20),
          // details
          Row(children: [
            const Icon(Icons.notes_rounded, size: 18, color: kSubtextColor),
            const SizedBox(width: 8),
            Text(context.t('task_details'), style: const TextStyle(color: kSubtextColor, fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 8),
          TextField(
            controller: _note,
            minLines: 3,
            maxLines: 10,
            style: const TextStyle(color: kTextColor, fontSize: 14, height: 1.5),
            cursorColor: kPrimaryColor,
            decoration: InputDecoration(
              hintText: context.t('task_details_hint'),
              hintStyle: const TextStyle(color: kSubtextColor, fontSize: 13),
              filled: true,
              fillColor: Colors.black.withOpacity(0.15),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: kPrimaryColor.withOpacity(0.5))),
            ),
          ),
          const SizedBox(height: 20),
          // steps
          Row(children: [
            const Icon(Icons.checklist_rounded, size: 18, color: kSubtextColor),
            const SizedBox(width: 8),
            Text(context.t('task_steps'), style: const TextStyle(color: kSubtextColor, fontWeight: FontWeight.w700)),
            const Spacer(),
            if (_steps.isNotEmpty)
              Text('${_steps.where((s) => s.done).length}/${_steps.length}', style: const TextStyle(color: kSubtextColor, fontSize: 12)),
          ]),
          const SizedBox(height: 4),
          ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            onReorder: (from, to) => setState(() {
              final s = _steps.removeAt(from);
              final c = _stepCtrls.removeAt(from);
              final at = to > from ? to - 1 : to;
              _steps.insert(at, s);
              _stepCtrls.insert(at, c);
            }),
            children: [
              for (var i = 0; i < _steps.length; i++)
                Row(
                  key: ObjectKey(_stepCtrls[i]),
                  children: [
                    ReorderableDragStartListener(
                      index: i,
                      child: const MouseRegion(
                        cursor: SystemMouseCursors.grab,
                        child: Icon(Icons.drag_indicator_rounded, size: 18, color: Colors.white24),
                      ),
                    ),
                    Checkbox(
                      value: _steps[i].done,
                      activeColor: kPrimaryColor,
                      checkColor: Colors.black,
                      side: const BorderSide(color: kSubtextColor, width: 1.5),
                      onChanged: (v) => setState(() => _steps[i] = TaskStep(_steps[i].text, done: v == true)),
                    ),
                    Expanded(
                      child: TextField(
                        controller: _stepCtrls[i],
                        style: TextStyle(
                          color: _steps[i].done ? kSubtextColor : kTextColor,
                          decoration: _steps[i].done ? TextDecoration.lineThrough : null,
                          fontSize: 14,
                        ),
                        cursorColor: kPrimaryColor,
                        decoration: const InputDecoration(border: InputBorder.none, isDense: true),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close_rounded, size: 16, color: kSubtextColor),
                      onPressed: () => setState(() {
                        _steps.removeAt(i);
                        _stepCtrls.removeAt(i).dispose();
                      }),
                    ),
                  ],
                ),
            ],
          ),
          Row(children: [
            const SizedBox(width: 18),
            const Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: Icon(Icons.add_rounded, size: 20, color: kPrimaryColor)),
            Expanded(
              child: TextField(
                controller: _newStep,
                focusNode: _newStepFocus,
                onSubmitted: (_) => _addStep(),
                style: const TextStyle(color: kTextColor, fontSize: 14),
                cursorColor: kPrimaryColor,
                decoration: InputDecoration(
                  border: InputBorder.none,
                  isDense: true,
                  hintText: context.t('task_add_step'),
                  hintStyle: const TextStyle(color: kSubtextColor, fontSize: 14),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 24),
          Row(children: [
            OutlinedButton.icon(
              onPressed: () {
                _save(isDone: !widget.task.isDone);
                _deleted = true; // already saved; skip the save on close
                Navigator.of(context).pop();
              },
              icon: Icon(widget.task.isDone ? Icons.undo_rounded : Icons.check_rounded, size: 18),
              label: Text(context.t(widget.task.isDone ? 'task_mark_open' : 'task_mark_done')),
              style: OutlinedButton.styleFrom(
                foregroundColor: kPrimaryColor,
                side: BorderSide(color: kPrimaryColor.withOpacity(0.5)),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const Spacer(),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: ElevatedButton.styleFrom(
                backgroundColor: kPrimaryColor,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Text(context.t('Done'), style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          ]),
        ],
      ),
    );
  }
}

/// Task text with an animated strike-through line, as in the original tasks page.
class _StrikeText extends StatelessWidget {
  final String text;
  final bool done;
  const _StrikeText({required this.text, required this.done});

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: done ? 0.6 : 1,
      duration: const Duration(milliseconds: 300),
      child: Stack(
        alignment: AlignmentDirectional.centerStart,
        children: [
          Text(text, style: TextStyle(fontSize: 16, color: done ? kSubtextColor : kTextColor)),
          Positioned.fill(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: done ? 1 : 0),
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOut,
                builder: (_, v, __) => FractionallySizedBox(
                  widthFactor: v,
                  child: Container(height: 1.5, color: kPrimaryColor),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HoverBuilder extends StatefulWidget {
  final Widget Function(bool hovered) builder;
  const _HoverBuilder({required this.builder});

  @override
  State<_HoverBuilder> createState() => _HoverBuilderState();
}

class _HoverBuilderState extends State<_HoverBuilder> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: widget.builder(_hovered),
    );
  }
}
