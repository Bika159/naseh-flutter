import 'package:flutter/material.dart';

import '../providers/language_provider.dart';
import '../theme.dart';

/// 12-hour time picker with an explicit AM/PM choice. Flutter's own picker hides
/// the AM/PM switch in its typing mode, so users entering "7" couldn't say evening.
Future<TimeOfDay?> showTime12hPicker(BuildContext context, {TimeOfDay? initial}) {
  return showDialog<TimeOfDay>(context: context, builder: (_) => _Time12hDialog(initial: initial ?? const TimeOfDay(hour: 12, minute: 0)));
}

/// "7:25 م" / "7:25 PM".
String formatTime12h(BuildContext context, TimeOfDay t) {
  final h = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
  return '$h:${t.minute.toString().padLeft(2, '0')} ${context.t(t.period == DayPeriod.pm ? 'time_pm_short' : 'time_am_short')}';
}

class _Time12hDialog extends StatefulWidget {
  final TimeOfDay initial;
  const _Time12hDialog({required this.initial});

  @override
  State<_Time12hDialog> createState() => _Time12hDialogState();
}

class _Time12hDialogState extends State<_Time12hDialog> {
  late int _hour = widget.initial.hourOfPeriod == 0 ? 12 : widget.initial.hourOfPeriod; // 1..12
  late int _minute = widget.initial.minute;
  late bool _pm = widget.initial.period == DayPeriod.pm;

  TimeOfDay get _value => TimeOfDay(hour: (_hour % 12) + (_pm ? 12 : 0), minute: _minute);

  Widget _box<T>(T value, List<T> items, String Function(T) label, ValueChanged<T> onChanged) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: kPrimaryColor.withOpacity(0.4)),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<T>(
            value: value,
            dropdownColor: kSurfaceColor,
            menuMaxHeight: 320,
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Colors.white),
            items: [for (final i in items) DropdownMenuItem(value: i, child: Text(label(i)))],
            onChanged: (v) => v == null ? null : onChanged(v),
          ),
        ),
      );

  Widget _period(bool pm) {
    final selected = _pm == pm;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _pm = pm),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: selected ? kPrimaryColor : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: selected ? kPrimaryColor : Colors.white24),
          ),
          alignment: Alignment.center,
          child: Text(
            context.t(pm ? 'time_pm' : 'time_am'),
            style: TextStyle(fontWeight: FontWeight.w800, color: selected ? Colors.black : kSubtextColor),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: kSurfaceColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: kPrimaryColor, width: 0.5)),
      title: Text(context.t('appt_pick_time'), style: const TextStyle(fontWeight: FontWeight.bold, color: kPrimaryColor)),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        // Hours and minutes always read left to right, also in Arabic.
        Directionality(
          textDirection: TextDirection.ltr,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _box<int>(_hour, List.generate(12, (i) => i + 1), (h) => '$h', (h) => setState(() => _hour = h)),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Text(':', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
            ),
            _box<int>(_minute, List.generate(60, (i) => i), (m) => m.toString().padLeft(2, '0'), (m) => setState(() => _minute = m)),
          ]),
        ),
        const SizedBox(height: 16),
        Row(children: [_period(false), const SizedBox(width: 10), _period(true)]),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Cancel'), style: const TextStyle(color: kSubtextColor))),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor, foregroundColor: Colors.black),
          onPressed: () => Navigator.pop(context, _value),
          child: Text(context.t('OK')),
        ),
      ],
    );
  }
}
