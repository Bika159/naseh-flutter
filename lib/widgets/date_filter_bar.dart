import 'package:flutter/material.dart';
import '../theme.dart';
import '../providers/language_provider.dart';

/// Filter presets for date range selection.
enum DateFilterPreset { all, today, last7, last30, custom }

class DateFilterState {
  final DateFilterPreset preset;
  final DateTime? customFrom;
  final DateTime? customTo;

  const DateFilterState({
    this.preset = DateFilterPreset.all,
    this.customFrom,
    this.customTo,
  });

  /// Returns true if the given [date] falls within the filter range.
  bool matches(DateTime date) {
    final now = DateTime.now();
    switch (preset) {
      case DateFilterPreset.all:
        return true;
      case DateFilterPreset.today:
        return date.year == now.year &&
            date.month == now.month &&
            date.day == now.day;
      case DateFilterPreset.last7:
        final from = now.subtract(const Duration(days: 7));
        return date.isAfter(from);
      case DateFilterPreset.last30:
        final from = now.subtract(const Duration(days: 30));
        return date.isAfter(from);
      case DateFilterPreset.custom:
        final from = customFrom;
        final to = customTo;
        if (from != null && date.isBefore(from)) return false;
        if (to != null) {
          final endOfDay = DateTime(to.year, to.month, to.day, 23, 59, 59);
          if (date.isAfter(endOfDay)) return false;
        }
        return true;
    }
  }

  String label(BuildContext context) {
    switch (preset) {
      case DateFilterPreset.all:
        return context.t('All');
      case DateFilterPreset.today:
        return context.t('Today');
      case DateFilterPreset.last7:
        return context.t('Last 7 days');
      case DateFilterPreset.last30:
        return context.t('Last 30 days');
      case DateFilterPreset.custom:
        final f = customFrom;
        final t = customTo;
        if (f != null && t != null) {
          return '${f.day}/${f.month} → ${t.day}/${t.month}';
        }
        return context.t('Custom');
    }
  }
}

/// A compact horizontal filter bar with preset chips + custom date picker.
class DateFilterBar extends StatelessWidget {
  final DateFilterState filter;
  final ValueChanged<DateFilterState> onChanged;

  const DateFilterBar({
    super.key,
    required this.filter,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    const presets = [
      DateFilterPreset.all,
      DateFilterPreset.today,
      DateFilterPreset.last7,
      DateFilterPreset.last30,
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          ...presets.map((p) => _PresetChip(
                preset: p,
                isSelected: filter.preset == p,
                onTap: () => onChanged(DateFilterState(preset: p)),
              )),
          const SizedBox(width: 6),
          _CustomDateChip(
            isSelected: filter.preset == DateFilterPreset.custom,
            filter: filter,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _PresetChip extends StatelessWidget {
  final DateFilterPreset preset;
  final bool isSelected;
  final VoidCallback onTap;

  const _PresetChip({
    required this.preset,
    required this.isSelected,
    required this.onTap,
  });

  String _label(BuildContext context) {
    switch (preset) {
      case DateFilterPreset.all:    return context.t('All');
      case DateFilterPreset.today:  return context.t('Today');
      case DateFilterPreset.last7:  return context.t('Last 7 days');
      case DateFilterPreset.last30: return context.t('Last 30 days');
      default: return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: isSelected ? kPrimaryColor : Colors.white10,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isSelected ? kPrimaryColor : Colors.white24,
                width: 1,
              ),
            ),
            child: Text(
              _label(context),
              style: TextStyle(
                color: isSelected ? Colors.black : Colors.white70,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                fontSize: 13,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CustomDateChip extends StatelessWidget {
  final bool isSelected;
  final DateFilterState filter;
  final ValueChanged<DateFilterState> onChanged;

  const _CustomDateChip({
    required this.isSelected,
    required this.filter,
    required this.onChanged,
  });

  Future<void> _pickRange(BuildContext context) async {
    final now = DateTime.now();
    final initialRange = filter.preset == DateFilterPreset.custom &&
            filter.customFrom != null &&
            filter.customTo != null
        ? DateTimeRange(start: filter.customFrom!, end: filter.customTo!)
        : DateTimeRange(
            start: now.subtract(const Duration(days: 7)), end: now);

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now,
      initialDateRange: initialRange,
      builder: (ctx, child) => Theme(
        data: ThemeData.dark().copyWith(
          colorScheme: const ColorScheme.dark(
            primary: kPrimaryColor,
            onPrimary: Colors.black,
            surface: Color(0xFF1A2332),
          ),
        ),
        child: child!,
      ),
    );

    if (picked != null) {
      onChanged(DateFilterState(
        preset: DateFilterPreset.custom,
        customFrom: picked.start,
        customTo: picked.end,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => _pickRange(context),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: isSelected ? kPrimaryColor : Colors.white10,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isSelected ? kPrimaryColor : Colors.white24,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.date_range_rounded,
                size: 15,
                color: isSelected ? Colors.black : Colors.white70,
              ),
              const SizedBox(width: 6),
              Text(
                isSelected
                    ? filter.label(context)
                    : context.t('Custom'),
                style: TextStyle(
                  color: isSelected ? Colors.black : Colors.white70,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
