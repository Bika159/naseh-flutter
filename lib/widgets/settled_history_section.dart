import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/budget_provider.dart';
import '../providers/language_provider.dart';
import '../screens/debt_ledger_screen.dart';
import '../theme.dart';
import '../utils/ui_helper.dart';

/// Collapsed list under a debts screen holding everything already settled — like the
/// finished tasks list. Each person opens their full statement (كشف حساب) with a date filter.
class SettledHistorySection extends StatefulWidget {
  final String debtType; // 'receivable' | 'payable'

  const SettledHistorySection({super.key, required this.debtType});

  @override
  State<SettledHistorySection> createState() => _SettledHistorySectionState();
}

class _SettledHistorySectionState extends State<SettledHistorySection> {
  bool _open = false;

  String _fmt(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final isAr = context.locale == 'ar';
    final p = Provider.of<BudgetProvider>(context);
    final grouped = p.settledDebtsByPerson(widget.debtType);
    if (grouped.isEmpty) return const SizedBox.shrink();
    final count = grouped.values.fold<int>(0, (s, l) => s + l.length);
    final accent = widget.debtType == 'receivable' ? kPrimaryColor : Colors.orangeAccent;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() => _open = !_open),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: Row(
              children: [
                AnimatedRotation(
                  turns: _open ? 0.25 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: Icon(isAr ? Icons.chevron_left_rounded : Icons.chevron_right_rounded, color: kSubtextColor),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.history_rounded, size: 18, color: kSubtextColor),
                const SizedBox(width: 6),
                Text(
                  isAr ? 'المسدَّد — سجل السداد ($count)' : 'Settled — payment history ($count)',
                  style: const TextStyle(color: kSubtextColor, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          alignment: Alignment.topCenter,
          child: !_open
              ? const SizedBox(width: double.infinity)
              : Column(
                  children: [
                    for (final e in grouped.entries) _personTile(context, p, e.key, e.value, accent, isAr),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _personTile(BuildContext context, BudgetProvider p, String name, List<Debt> settled, Color accent, bool isAr) {
    final total = settled.fold(0.0, (s, d) => s + d.amount);
    final dates = settled.map((d) => p.settledAt(d)).whereType<DateTime>().toList()..sort();
    final last = dates.isEmpty ? null : dates.last;
    final stillOpen = p.allDebtsWith(name).where((d) => !d.isPaid).length;

    return Opacity(
      opacity: 0.85,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: kSurfaceColor.withOpacity(0.6),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white10),
        ),
        child: ListTile(
          onTap: () => DebtLedgerScreen.open(context, name),
          leading: Icon(Icons.check_circle_rounded, color: accent.withOpacity(0.7)),
          title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(
            [
              '${settled.length} ${isAr ? 'سجل مسدد' : 'settled'}',
              if (last != null) '${isAr ? 'آخر سداد' : 'last'} ${_fmt(last)}',
              if (stillOpen > 0) isAr ? '$stillOpen لسه مفتوح' : '$stillOpen still open',
            ].join(' · '),
            style: const TextStyle(color: kSubtextColor, fontSize: 12),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              PrivacyValue(
                id: 'settled_${widget.debtType}_$name',
                value: '${total.toStringAsFixed(2)} EGP',
                style: const TextStyle(color: kSubtextColor, fontWeight: FontWeight.bold),
                alignment: MainAxisAlignment.end,
              ),
              const SizedBox(width: 6),
              const Icon(Icons.receipt_long_rounded, size: 18, color: kSubtextColor),
            ],
          ),
        ),
      ),
    );
  }
}
