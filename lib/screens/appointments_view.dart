import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/models.dart';
import '../providers/budget_provider.dart';
import '../providers/language_provider.dart';
import '../services/firestore_service.dart';
import '../theme.dart';
import '../widgets/time_12h_picker.dart';

/// Reminder choices, in minutes before the meeting (0 = at its time).
const _reminderOptions = [0, 15, 30, 60, 120, 1440];
const _reminderLabels = {
  0: 'appt_remind_0',
  15: 'appt_remind_15',
  30: 'appt_remind_30',
  60: 'appt_remind_60',
  120: 'appt_remind_120',
  1440: 'appt_remind_1440',
};

DateTime _dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

String _time(BuildContext context, DateTime d) {
  final ar = Provider.of<LanguageProvider>(context, listen: false).locale == 'ar';
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? (ar ? 'ص' : 'AM') : (ar ? 'م' : 'PM')}';
}

String _dayLabel(BuildContext context, DateTime d) {
  final diff = _dayOf(d).difference(_dayOf(DateTime.now())).inDays;
  if (diff == 0) return context.t('Today');
  if (diff == 1) return context.t('Tomorrow');
  if (diff == -1) return context.t('Yesterday');
  return '${d.day}/${d.month}${d.year != DateTime.now().year ? '/${d.year}' : ''}';
}

/// "مواعيدي": client meetings with a time, place and reason; the Telegram bot reminds before each one.
class AppointmentsView extends StatefulWidget {
  final bool isMobile;
  const AppointmentsView({super.key, required this.isMobile});

  @override
  State<AppointmentsView> createState() => _AppointmentsViewState();
}

class _AppointmentsViewState extends State<AppointmentsView> {
  final _firestore = FirestoreService();
  Stream<List<Appointment>>? _stream;
  String? _uid;
  bool _showPast = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final uid = Provider.of<BudgetProvider>(context).currentUser?.uid;
    if (uid != _uid) {
      _uid = uid;
      _stream = uid == null ? null : _firestore.getAppointments(uid);
    }
  }

  void _openEditor([Appointment? existing]) {
    showDialog(context: context, builder: (_) => AppointmentDialog(existing: existing, userId: _uid));
  }

  @override
  Widget build(BuildContext context) {
    final pad = widget.isMobile ? 16.0 : 40.0;
    return StreamBuilder<List<Appointment>>(
      stream: _stream,
      builder: (context, snap) {
        final all = snap.data ?? const <Appointment>[];
        // A meeting stays "upcoming" for an hour after it starts, unless marked done.
        final cutoff = DateTime.now().subtract(const Duration(hours: 1));
        final upcoming = all.where((a) => !a.isDone && a.startAt.isAfter(cutoff)).toList();
        final past = all.where((a) => a.isDone || !a.startAt.isAfter(cutoff)).toList().reversed.toList();
        final byDay = <DateTime, List<Appointment>>{};
        for (final a in upcoming) {
          byDay.putIfAbsent(_dayOf(a.startAt), () => []).add(a);
        }

        return ListView(
          padding: EdgeInsets.fromLTRB(pad, widget.isMobile ? 16 : 40, pad, 120),
          children: [
            _header(),
            const SizedBox(height: 24),
            if (snap.hasError) Text('${snap.error}', style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
            if (!snap.hasData && !snap.hasError) const Center(child: CircularProgressIndicator(color: kPrimaryColor)),
            if (snap.hasData && upcoming.isEmpty) _empty(),
            for (final day in byDay.keys) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 10, top: 6),
                child: Text(_dayLabel(context, day),
                    style: const TextStyle(color: kPrimaryColor, fontWeight: FontWeight.w800, fontSize: 14)),
              ),
              for (final a in byDay[day]!) _AppointmentCard(appointment: a, onEdit: () => _openEditor(a)),
            ],
            if (past.isNotEmpty) ...[
              const SizedBox(height: 12),
              InkWell(
                onTap: () => setState(() => _showPast = !_showPast),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(children: [
                    Icon(_showPast ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: kSubtextColor),
                    const SizedBox(width: 6),
                    Text('${context.t('appt_past')} (${past.length})', style: const TextStyle(color: kSubtextColor, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
              if (_showPast)
                for (final a in past) _AppointmentCard(appointment: a, onEdit: () => _openEditor(a), faded: true),
            ],
          ],
        );
      },
    );
  }

  Widget _header() {
    final add = ElevatedButton.icon(
      style: ElevatedButton.styleFrom(
        backgroundColor: kPrimaryColor,
        foregroundColor: Colors.black,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      onPressed: () => _openEditor(),
      icon: const Icon(Icons.add_rounded),
      label: Text(context.t('appt_new'), style: const TextStyle(fontWeight: FontWeight.w800)),
    );
    final title = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(context.t('appt_title'), style: GoogleFonts.manrope(fontSize: widget.isMobile ? 26 : 34, fontWeight: FontWeight.w900, color: Colors.white)),
      const SizedBox(height: 4),
      Text(context.t('appt_subtitle'), style: const TextStyle(color: kSubtextColor, fontSize: 13)),
    ]);
    if (widget.isMobile) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [title, const SizedBox(height: 14), add]);
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [Expanded(child: title), add]);
  }

  Widget _empty() => Padding(
        padding: const EdgeInsets.symmetric(vertical: 48),
        child: Column(children: [
          Icon(Icons.event_available_rounded, size: 56, color: kPrimaryColor.withOpacity(0.4)),
          const SizedBox(height: 12),
          Text(context.t('appt_empty'), textAlign: TextAlign.center, style: const TextStyle(color: kSubtextColor)),
        ]),
      );
}

class _AppointmentCard extends StatelessWidget {
  final Appointment appointment;
  final VoidCallback onEdit;
  final bool faded;
  const _AppointmentCard({required this.appointment, required this.onEdit, this.faded = false});

  Future<void> _openMap() async {
    final q = Uri.encodeComponent(appointment.place);
    await launchUrl(Uri.parse('https://www.google.com/maps/search/?api=1&query=$q'), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final a = appointment;
    final firestore = FirestoreService();
    return Opacity(
      opacity: faded ? 0.55 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: kSurfaceColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: kPrimaryColor.withOpacity(0.12)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 74,
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(color: kPrimaryColor.withOpacity(0.1), borderRadius: BorderRadius.circular(12)),
            child: Column(children: [
              Text(_time(context, a.startAt), textAlign: TextAlign.center,
                  style: const TextStyle(color: kPrimaryColor, fontWeight: FontWeight.w900, fontSize: 14)),
              if (faded)
                Text(_dayLabel(context, a.startAt), style: const TextStyle(color: kSubtextColor, fontSize: 10)),
            ]),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(a.title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    decoration: a.isDone ? TextDecoration.lineThrough : null,
                  )),
              if (a.place.isNotEmpty) ...[
                const SizedBox(height: 6),
                InkWell(
                  onTap: _openMap,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.location_on_rounded, size: 15, color: kSubtextColor),
                    const SizedBox(width: 4),
                    Flexible(child: Text(a.place, style: const TextStyle(color: kSubtextColor, fontSize: 13, decoration: TextDecoration.underline))),
                  ]),
                ),
              ],
              if (a.reason.isNotEmpty) ...[
                const SizedBox(height: 4),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Icon(Icons.notes_rounded, size: 15, color: kSubtextColor),
                  const SizedBox(width: 4),
                  Expanded(child: Text(a.reason, style: const TextStyle(color: kSubtextColor, fontSize: 13))),
                ]),
              ],
              if (a.remindMinutes.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final m in a.remindMinutes)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: Colors.white.withOpacity(0.05), borderRadius: BorderRadius.circular(8)),
                      child: Text('${context.t(_reminderLabels[m] ?? '$m')}', style: const TextStyle(fontSize: 11, color: kSubtextColor)),
                    ),
                ]),
              ],
            ]),
          ),
          Column(children: [
            IconButton(
              tooltip: context.t(a.isDone ? 'appt_undone' : 'appt_done'),
              icon: Icon(a.isDone ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                  color: a.isDone ? kPrimaryColor : kSubtextColor),
              onPressed: () => firestore.setAppointmentDone(a.id!, !a.isDone),
            ),
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert_rounded, color: kSubtextColor),
              color: kSurfaceColor,
              onSelected: (v) async {
                if (v == 'edit') onEdit();
                if (v == 'delete') {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      backgroundColor: kSurfaceColor,
                      title: Text(context.t('appt_delete_q')),
                      content: Text(a.title),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.t('Cancel'))),
                        TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(context.t('Delete'), style: const TextStyle(color: Colors.redAccent))),
                      ],
                    ),
                  );
                  if (ok == true) await firestore.deleteAppointment(a.id!);
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'edit', child: Text(context.t('Edit'))),
                PopupMenuItem(value: 'delete', child: Text(context.t('Delete'), style: const TextStyle(color: Colors.redAccent))),
              ],
            ),
          ]),
        ]),
      ),
    );
  }
}

class AppointmentDialog extends StatefulWidget {
  final Appointment? existing;
  final String? userId;
  const AppointmentDialog({super.key, this.existing, required this.userId});

  @override
  State<AppointmentDialog> createState() => _AppointmentDialogState();
}

class _AppointmentDialogState extends State<AppointmentDialog> {
  late final _titleCtrl = TextEditingController(text: widget.existing?.title ?? '');
  late final _placeCtrl = TextEditingController(text: widget.existing?.place ?? '');
  late final _reasonCtrl = TextEditingController(text: widget.existing?.reason ?? '');
  late DateTime _date = _dayOf(widget.existing?.startAt ?? DateTime.now());
  late TimeOfDay? _time = widget.existing == null ? null : TimeOfDay.fromDateTime(widget.existing!.startAt);
  late final Set<int> _reminders = {...(widget.existing?.remindMinutes ?? const [60])};
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _placeCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  ThemeData _pickerTheme(BuildContext ctx) => Theme.of(ctx).copyWith(
        colorScheme: const ColorScheme.dark(primary: kPrimaryColor, onPrimary: Colors.black, surface: kSurfaceColor),
      );

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
      builder: (ctx, child) => Theme(data: _pickerTheme(ctx), child: child!),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTime12hPicker(context, initial: _time);
    if (picked != null) setState(() => _time = picked);
  }

  Future<void> _save() async {
    if (_titleCtrl.text.trim().isEmpty || _time == null) {
      setState(() => _error = context.t('appt_need_title_time'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await FirestoreService().saveAppointment(Appointment(
        id: widget.existing?.id,
        title: _titleCtrl.text.trim(),
        place: _placeCtrl.text.trim(),
        reason: _reasonCtrl.text.trim(),
        startAt: DateTime(_date.year, _date.month, _date.day, _time!.hour, _time!.minute),
        remindMinutes: _reminders.toList()..sort(),
        isDone: widget.existing?.isDone ?? false,
        userId: widget.userId,
      ));
      if (mounted) Navigator.pop(context);
    } catch (e) {
      setState(() {
        _saving = false;
        _error = '$e';
      });
    }
  }

  InputDecoration _deco(String label, IconData icon) => InputDecoration(
        labelText: context.t(label),
        prefixIcon: Icon(icon, size: 20),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: kSurfaceColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: kPrimaryColor, width: 0.5)),
      title: Text(context.t(widget.existing == null ? 'appt_new' : 'appt_edit'),
          style: const TextStyle(fontWeight: FontWeight.bold, color: kPrimaryColor)),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(controller: _titleCtrl, autofocus: widget.existing == null, decoration: _deco('appt_field_title', Icons.person_rounded)),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(border: Border.all(color: Colors.white24), borderRadius: BorderRadius.circular(10)),
              child: Column(children: [
                ListTile(
                  leading: const Icon(Icons.calendar_today_outlined, size: 20, color: kPrimaryColor),
                  title: Text(_dayLabel(context, _date)),
                  trailing: const Icon(Icons.chevron_right, color: kSubtextColor),
                  onTap: _pickDate,
                ),
                const Divider(height: 1, color: Colors.white12),
                ListTile(
                  leading: const Icon(Icons.schedule_rounded, size: 20, color: kPrimaryColor),
                  title: Text(_time == null ? context.t('appt_pick_time') : formatTime12h(context, _time!),
                      style: TextStyle(color: _time == null ? kSubtextColor : kTextColor)),
                  trailing: const Icon(Icons.chevron_right, color: kSubtextColor),
                  onTap: _pickTime,
                ),
              ]),
            ),
            const SizedBox(height: 12),
            TextField(controller: _placeCtrl, decoration: _deco('appt_field_place', Icons.location_on_rounded)),
            const SizedBox(height: 12),
            TextField(controller: _reasonCtrl, maxLines: 2, decoration: _deco('appt_field_reason', Icons.notes_rounded)),
            const SizedBox(height: 16),
            Text(context.t('appt_remind_me'), style: const TextStyle(color: kSubtextColor, fontSize: 13, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final m in _reminderOptions)
                FilterChip(
                  label: Text(context.t(_reminderLabels[m]!)),
                  selected: _reminders.contains(m),
                  selectedColor: kPrimaryColor.withOpacity(0.25),
                  checkmarkColor: kPrimaryColor,
                  onSelected: (on) => setState(() => on ? _reminders.add(m) : _reminders.remove(m)),
                ),
            ]),
            const SizedBox(height: 8),
            Text(context.t('appt_telegram_note'), style: const TextStyle(color: kSubtextColor, fontSize: 11)),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
            ],
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Cancel'), style: const TextStyle(color: kSubtextColor))),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor, foregroundColor: Colors.black),
          onPressed: _saving ? null : _save,
          child: Text(context.t('Save')),
        ),
      ],
    );
  }
}
