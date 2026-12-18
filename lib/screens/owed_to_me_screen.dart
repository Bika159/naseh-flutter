import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../theme.dart';
import '../providers/budget_provider.dart';
import '../providers/language_provider.dart';
import '../widgets/add_debt_dialog.dart';
import '../widgets/settle_debt_dialog.dart';
import '../widgets/animated_widgets.dart';
import '../utils/ui_helper.dart';
import '../models/models.dart';
import '../services/export_service.dart';
import 'person_statement_screen.dart';
import 'debt_ledger_screen.dart';
import '../widgets/settled_history_section.dart';

class OwedToMeScreen extends StatelessWidget {
  const OwedToMeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isAr = context.locale == 'ar';
    final budgetProvider = Provider.of<BudgetProvider>(context);
    final grouped = budgetProvider.debtsByPerson('receivable');
    final people = grouped.keys.toList();
    final isMobile = MediaQuery.of(context).size.width < 800;

    return Directionality(
      textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
      child: Padding(
        padding: EdgeInsets.all(isMobile ? 16.0 : 32.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.t('Owed to Me'),
                    style: TextStyle(fontSize: isMobile ? 20 : 28, fontWeight: FontWeight.bold),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (!isMobile) ...[
                  ElevatedButton.icon(
                    icon: const Icon(Icons.add_rounded),
                    label: Text(context.t('Add Debt')),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kPrimaryColor,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    ),
                    onPressed: () => showDialog(
                      context: context,
                      builder: (_) => const AddDebtDialog(debtType: 'receivable'),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                IconButton(
                  icon: const Icon(Icons.share_rounded, color: kPrimaryColor),
                  tooltip: context.t('Export'),
                  onPressed: () => _showExportOptions(context, grouped, budgetProvider.activeReceivables, isAr),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Summary strip
            if (people.isNotEmpty) ...[
              Row(
                children: [
                  Text(
                    '${people.length} ${context.t('records')} · ',
                    style: const TextStyle(color: kSubtextColor, fontSize: 13),
                  ),
                  PrivacyValue(
                    id: 'total_receivable_strip',
                    value: '${budgetProvider.activeReceivables.toStringAsFixed(2)} EGP',
                    style: const TextStyle(color: kSubtextColor, fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    ' ${context.t('total outstanding')}',
                    style: const TextStyle(color: kSubtextColor, fontSize: 13),
                  ),
                ],
              ),
              const SizedBox(height: 20),
            ] else
              const SizedBox(height: 8),
            // List
            Expanded(
              child: people.isEmpty && budgetProvider.settledDebtsByPerson('receivable').isEmpty
                  ? EmptyStateWidget(
                      icon: Icons.sentiment_very_satisfied,
                      title: context.t('No one owes you money!'),
                      subtitle: context.t('Add a debt when someone borrows from you.'),
                      action: AnimatedButton(
                        onPressed: () => showDialog(
                          context: context,
                          builder: (_) => const AddDebtDialog(debtType: 'receivable'),
                        ),
                        child: ElevatedButton.icon(
                          onPressed: () => showDialog(
                            context: context,
                            builder: (_) => const AddDebtDialog(debtType: 'receivable'),
                          ),
                          icon: const Icon(Icons.add_rounded),
                          label: Text(context.t('Add Debt')),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: kPrimaryColor,
                            foregroundColor: Colors.black,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: people.length + 1,
                      itemBuilder: (context, index) {
                        if (index == people.length) return const SettledHistorySection(debtType: 'receivable');
                        final name = people[index];
                        final records = grouped[name]!;
                        final total =
                            records.fold(0.0, (s, d) => s + d.amount);
                        final count = records.length;

                        return AnimatedEntry(
                          delay: Duration(milliseconds: 50 + index * 60),
                          child: _PersonCard(
                          name: name,
                          total: total,
                          recordCount: count,
                          records: records,
                          isReceivable: true,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => PersonStatementScreen(
                                personName: name,
                                debtType: 'receivable',
                              ),
                            ),
                          ),
                          onAddRecord: () => showDialog(
                            context: context,
                            builder: (_) => AddDebtDialog(
                              debtType: 'receivable',
                              existingDebt: null,
                            ),
                          ),
                        ));
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  void _showExportOptions(BuildContext context, Map<String, List<Debt>> grouped, double total, bool isAr) {
    showModalBottomSheet(
      context: context,
      backgroundColor: kSurfaceColor,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: Colors.white12, borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(height: 20),
            Text(context.t('Export Statement'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 24),
            Row(
              children: [
                // PDF
                Expanded(
                  child: _ExportButton(
                    icon: Icons.picture_as_pdf_rounded,
                    label: 'PDF',
                    color: Colors.redAccent,
                    onTap: () {
                      Navigator.pop(ctx);
                      ExportService.exportAggregateSummaryPDF(
                        title: context.t('Owed to Me'),
                        groupedData: grouped,
                        totalOutstanding: total,
                        isAr: isAr,
                      );
                    },
                  ),
                ),
                const SizedBox(width: 16),
                // Excel
                Expanded(
                  child: _ExportButton(
                    icon: Icons.table_chart_rounded,
                    label: 'Excel',
                    color: Colors.greenAccent,
                    onTap: () {
                      Navigator.pop(ctx);
                      ExportService.exportAggregateSummaryExcel(
                        title: context.t('Owed to Me'),
                        groupedData: grouped,
                        isAr: isAr,
                      );
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

// ── Export Button ─────────────────────────────────────────────────────────────
class _ExportButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ExportButton({required this.icon, required this.label, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withOpacity(0.1),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 20),
          decoration: BoxDecoration(
            border: Border.all(color: color.withOpacity(0.3)),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Icon(icon, color: color, size: 32),
              const SizedBox(height: 8),
              Text(label, style: TextStyle(fontWeight: FontWeight.bold, color: color)),
            ],
          ),
        ),
      ),
    );
  }
}

class _PersonCard extends StatelessWidget {
  final String name;
  final double total;
  final int recordCount;
  final List<Debt> records;
  final bool isReceivable;
  final VoidCallback onTap;
  final VoidCallback onAddRecord;

  const _PersonCard({
    required this.name,
    required this.total,
    required this.recordCount,
    required this.records,
    required this.isReceivable,
    required this.onTap,
    required this.onAddRecord,
  });

  @override
  Widget build(BuildContext context) {
    final accent = isReceivable ? kPrimaryColor : Colors.orangeAccent;
    final initial = name.isNotEmpty ? name[0].toUpperCase() : '?';

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: kSurfaceColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withOpacity(0.2)),
      ),
      child: PressableCard(
        onTap: onTap,
        padding: const EdgeInsets.all(18),
        borderRadius: BorderRadius.circular(16),
        color: Colors.transparent,
        child: Row(
              children: [
                // Avatar
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [
                        accent.withOpacity(0.4),
                        accent.withOpacity(0.15)
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Center(
                    child: Text(
                      initial,
                      style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: accent),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                // Info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 17),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$recordCount ${context.t('records')}',
                        style: const TextStyle(
                            color: kSubtextColor, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                // Total + Actions
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    PrivacyValue(
                      id: 'debt_p_${name}',
                      value: '${total.toStringAsFixed(2)} EGP',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: accent,
                      ),
                      alignment: MainAxisAlignment.end,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Full statement (all records incl. settled, by date)
                        _ActionIcon(
                          icon: Icons.receipt_long_rounded,
                          color: kSubtextColor,
                          tooltip: context.locale == 'ar' ? 'كشف حساب' : 'Statement',
                          onTap: () => DebtLedgerScreen.open(context, name),
                        ),
                        const SizedBox(width: 8),
                        // Add Record Button
                        _ActionIcon(
                          icon: Icons.add_circle_outline_rounded,
                          color: kPrimaryColor,
                          tooltip: context.t('Add Record'),
                          onTap: () => showDialog(
                            context: context,
                            builder: (_) => AddDebtDialog(
                              debtType: 'receivable',
                              initialPerson: name,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Settle Button
                        _ActionIcon(
                          icon: Icons.check_circle_outline,
                          color: Colors.green,
                          tooltip: context.t('Settle All'),
                          onTap: () => _showSettleConfirm(context, name, records),
                        ),
                        const SizedBox(width: 8),
                        // Delete Button
                        _ActionIcon(
                          icon: Icons.delete_outline,
                          color: Colors.redAccent,
                          tooltip: context.t('Delete All'),
                          onTap: () => _showDeleteConfirm(context, name, records),
                        ),
                        const SizedBox(width: 8),
                        Icon(Icons.arrow_forward_ios_rounded,
                            size: 14, color: accent.withOpacity(0.5)),
                      ],
                    ),
                  ],
                ),
              ],
            ),
        ),
    );
  }

  void _showSettleConfirm(BuildContext context, String name, List<Debt> debts) {
    SettleDebtDialog.show(context, debts: debts, isReceivable: true);
  }

  void _showDeleteConfirm(BuildContext context, String name, List<Debt> debts) {
    final provider = Provider.of<BudgetProvider>(context, listen: false);
    showDialog(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: kSurfaceColor,
        title: Text(context.t('Delete All')),
        content: Text('${context.t('Delete all records for')} $name?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dCtx), child: Text(context.t('Cancel'))),
          TextButton(
            onPressed: () {
              Navigator.pop(dCtx);
              UIHelper.runProcessingAction(
                context,
                action: () async {
                  for (var d in debts) {
                    if (d.id != null) await provider.deleteDebt(d.id!);
                  }
                  return null;
                },
                successKey: 'Deleted Successfully',
                shouldPopParent: false,
              );
            },
            child: Text(context.t('Delete'), style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}

class _ActionIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;

  const _ActionIcon({required this.icon, required this.color, required this.tooltip, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: color, size: 18),
        ),
      ),
    );
  }
}
