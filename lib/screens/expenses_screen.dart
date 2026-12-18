import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import '../theme.dart';
import '../models/models.dart';
import '../providers/budget_provider.dart';
import '../providers/language_provider.dart';
import '../widgets/add_expense_dialog.dart';
import '../widgets/commitments_section.dart';
import '../widgets/animated_widgets.dart';
import '../utils/ui_helper.dart';
import '../utils/csv_export_service.dart';
import '../widgets/date_filter_bar.dart';

class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key});

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  bool _isDialogOpen = false;
  DateFilterState _expFilter = const DateFilterState();
  int _maxExpensesCount = 15;

  void _safeOpenDialog(BuildContext context, Widget dialog) async {
    if (_isDialogOpen) {
      // Emergency reset if clicked too fast but dialog not showing
      setState(() { _isDialogOpen = false; });
      return;
    }
    setState(() { _isDialogOpen = true; });
    
    try {
      await showDialog(
        context: context, 
        barrierDismissible: true,
        builder: (ctx) => dialog
      );
    } catch (e) {
      debugPrint('Dialog showing error: $e');
    } finally {
      if (mounted) {
        setState(() { _isDialogOpen = false; });
      } else {
        _isDialogOpen = false;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<BudgetProvider>(context);
    final now = DateTime.now();
    final todayExpenses = provider.expenses.where((e) => 
      e.timestamp.year == now.year && e.timestamp.month == now.month && e.timestamp.day == now.day).toList();
    
    final isMobile = MediaQuery.of(context).size.width < 800;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SingleChildScrollView(
        padding: EdgeInsets.all(isMobile ? 16.0 : 24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.t('Spending'), style: TextStyle(fontSize: isMobile ? 22 : 28, fontWeight: FontWeight.bold)),
            const SizedBox(height: 30),
            
            // --- Visual Analytics ---
            _buildVisualAnalytics(context, provider),
            const SizedBox(height: 40),

            // --- Monthly Obligations ---
            const CommitmentsSection(),
            const SizedBox(height: 40),

            // --- Daily Expenses ---
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(Icons.today, color: kPrimaryColor, size: 20),
                    const SizedBox(width: 8),
                    Text(context.t('Daily Expenses'),
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  ],
                ),
                Row(
                  children: [
                    // Export expenses
                    TextButton.icon(
                      onPressed: () => _exportExpenses(provider),
                      icon: const Icon(Icons.download_rounded, size: 16, color: kPrimaryColor),
                      label: Text(context.t('Export'), style: const TextStyle(color: kPrimaryColor, fontSize: 13)),
                      style: TextButton.styleFrom(
                        backgroundColor: kPrimaryColor.withValues(alpha: 0.08),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: () => _safeOpenDialog(context, const AddExpenseDialog()),
                      icon: const Icon(Icons.add_circle_outline, color: kPrimaryColor),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            // Date filter for expenses
            DateFilterBar(
              filter: _expFilter,
              onChanged: (f) => setState(() { _expFilter = f; _maxExpensesCount = 15; }),
            ),
            const SizedBox(height: 16),
            if (provider.expenses.isEmpty)
              _emptyState(context, 'No spending recorded.')
            else
               ..._buildGroupedSpendingList(context, provider),

            const SizedBox(height: 100),
          ],
        ),
      ),
    );
  }

  Widget _buildVisualAnalytics(BuildContext context, BudgetProvider provider) {
    final double spent = provider.totalSpentToday;
    final double limit = provider.dailyBudgetLimit;
    final double progress = (spent / limit).clamp(0.0, 1.0);
    final bool isWarning = progress > 0.8;
    final bool isExceeded = spent > limit;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 500;
        final budgetStatus = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(context.t('Budget Status'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () => _showSetLimitDialog(context, provider),
                    child: Icon(Icons.settings, size: 18, color: kPrimaryColor.withOpacity(0.7)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: progress,
              backgroundColor: Colors.white10,
              valueColor: AlwaysStoppedAnimation<Color>(isExceeded ? Colors.redAccent : (isWarning ? Colors.orangeAccent : kPrimaryColor)),
              borderRadius: BorderRadius.circular(10),
              minHeight: 10,
            ),
            const SizedBox(height: 12),
            PrivacyValue(
              id: 'budget_status',
              value: '${spent.toStringAsFixed(0)} / ${limit.toStringAsFixed(0)} EGP',
              style: GoogleFonts.manrope(fontWeight: FontWeight.w900, fontSize: isMobile ? 15 : 18, color: isExceeded ? Colors.redAccent : Colors.white),
            ),
            Text(
              isExceeded ? context.t('expense_limit_exceeded').replaceAll('{0}', (spent - limit).toStringAsFixed(0)) : context.t('Daily Budget Limit'),
              style: const TextStyle(color: kSubtextColor, fontSize: 11),
            ),
            const SizedBox(height: 6),
            Text(context.t('personal_only_hint'), style: TextStyle(color: kSubtextColor.withOpacity(0.7), fontSize: 10.5, height: 1.4)),
          ],
        );

        final chartSize = isMobile ? 150.0 : 170.0;
        final pieChart = SizedBox(
          height: chartSize,
          width: chartSize,
          child: provider.categorySpendingToday.isEmpty
              ? _emptySpendingRing(context, chartSize)
              : Stack(
                  alignment: Alignment.center,
                  children: [
                    _buildSpendingPieChart(provider.categorySpendingToday),
                    Consumer<BudgetProvider>(
                      builder: (_, p, __) => Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(context.t('Today'), style: const TextStyle(color: kSubtextColor, fontSize: 11)),
                          Text(
                            p.isGlobalHide ? '••••' : spent.toStringAsFixed(0),
                            style: GoogleFonts.manrope(fontWeight: FontWeight.w900, fontSize: 20, color: Colors.white),
                          ),
                          const Text('EGP', style: TextStyle(color: kSubtextColor, fontSize: 10, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  ],
                ),
        );

        return Container(
          padding: EdgeInsets.all(isMobile ? 16 : 24),
          decoration: BoxDecoration(
            color: kSurfaceColor,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: kPrimaryColor.withOpacity(0.2)),
          ),
          child: isMobile
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  budgetStatus,
                  const SizedBox(height: 20),
                  Center(child: pieChart),
                ],
              )
            : Row(
                children: [
                  Expanded(flex: 2, child: Center(child: pieChart)),
                  const SizedBox(width: 24),
                  Expanded(flex: 3, child: budgetStatus),
                ],
              ),
        );
      },
    );
  }

  Widget _emptySpendingRing(BuildContext context, double size) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (_, t, __) => Stack(
        alignment: Alignment.center,
        children: [
          Transform.scale(
            scale: 0.85 + 0.15 * t,
            child: Container(
              width: size * 0.92,
              height: size * 0.92,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: kPrimaryColor.withOpacity(0.12 * t), width: 12),
              ),
            ),
          ),
          Opacity(
            opacity: t,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [kPrimaryColor.withOpacity(0.30), kPrimaryColor.withOpacity(0.08)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    border: Border.all(color: kPrimaryColor.withOpacity(0.35)),
                  ),
                  child: const Icon(Icons.savings_rounded, color: kPrimaryColor, size: 24),
                ),
                const SizedBox(height: 8),
                Text(context.t('No spending today'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSpendingPieChart(Map<String, double> data) {
    final colors = [kPrimaryColor, Colors.blueAccent, Colors.orangeAccent, Colors.purpleAccent, Colors.tealAccent, Colors.redAccent];
    int colorIdx = 0;

    return PieChart(
      PieChartData(
        sections: data.entries.map((e) {
          final s = PieChartSectionData(
            color: colors[colorIdx % colors.length],
            value: e.value,
            title: '', // Hide titles to keep it clean
            radius: 18,
          );
          colorIdx++;
          return s;
        }).toList(),
        centerSpaceRadius: 52,
        sectionsSpace: 2,
      )
    );
  }

  Widget _expenseTile(BuildContext context, Expense expense, BudgetProvider provider) {
    bool isCrypto = expense.originalCurrency != 'EGP';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: expense.isRefunded ? Colors.red.withOpacity(0.1) : kSurfaceColor, 
        borderRadius: BorderRadius.circular(16)
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: kPrimaryColor.withOpacity(0.1),
            child: Icon(_getCategoryIcon(expense.category), color: expense.isRefunded ? Colors.redAccent : kPrimaryColor, size: 18),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  expense.description,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    decoration: expense.isRefunded ? TextDecoration.lineThrough : null,
                  )
                ),
                if ((expense.note ?? '').isNotEmpty)
                  Text(
                    expense.note!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.amber, fontSize: 12),
                  ),
                Row(
                  children: [
                    Icon(_getWalletIconByName(expense.sourceIcon ?? ''), size: 10, color: kSubtextColor),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        '${context.t(expense.category)} • ${expense.walletName} • ${expense.timestamp.day}/${expense.timestamp.month}/${expense.timestamp.year}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: kSubtextColor, fontSize: 11),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              PrivacyValue(
                id: 'exp_${expense.id}',
                value: '${expense.isRefunded ? "+" : "-"}${expense.amount.toStringAsFixed(0)} EGP',
                style: GoogleFonts.manrope(
                  fontWeight: FontWeight.bold, 
                  color: expense.isRefunded ? Colors.green : Colors.orangeAccent, 
                  fontSize: 15
                ),
                alignment: MainAxisAlignment.end,
              ),
              if (isCrypto)
                PrivacyValue(
                  id: 'exp_crypto_${expense.id}',
                  value: '${expense.originalAmount?.toStringAsFixed(2)} ${expense.originalCurrency}',
                  style: const TextStyle(color: kSubtextColor, fontSize: 10),
                  alignment: MainAxisAlignment.end,
                ),
            ],
          ),
          if (!expense.isRefunded)
            IconButton(
              icon: const Icon(Icons.undo, size: 16, color: kSubtextColor),
              onPressed: () => _showRefundConfirm(context, expense, provider),
            ),
        ],
      ),
    );
  }

  IconData _getWalletIconByName(String iconName) {
    if (iconName.contains('bitcoin')) return Icons.currency_bitcoin;
    if (iconName.contains('phone')) return Icons.phone_android;
    if (iconName.contains('payments')) return Icons.payments;
    return Icons.account_balance_wallet;
  }

  Widget _emptyState(BuildContext context, String textKey, {IconData? actionIcon, VoidCallback? onActionTap}) {
    return EmptyStateWidget(
      icon: actionIcon ?? Icons.inbox_outlined,
      title: context.t(textKey),
      action: onActionTap != null
          ? AnimatedButton(
              onPressed: onActionTap,
              child: ElevatedButton.icon(
                onPressed: onActionTap,
                icon: const Icon(Icons.add_rounded),
                label: Text(context.t('Add')),
                style: ElevatedButton.styleFrom(
                  backgroundColor: kPrimaryColor,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            )
          : null,
    );
  }

  IconData _getCategoryIcon(String category) {
    switch (category) {
      case 'Food': return Icons.restaurant;
      case 'Transport': return Icons.directions_car;
      case 'Shopping': return Icons.shopping_bag;
      case 'Medical': return Icons.medical_services;
      case 'Utilities': return Icons.flash_on;
      case 'Rent': return Icons.home;
      case 'Subscription': return Icons.subscriptions;
      default: return Icons.category;
    }
  }

  void _showSetLimitDialog(BuildContext context, BudgetProvider provider) {
    final controller = TextEditingController(text: provider.dailyBudgetLimit.toStringAsFixed(0));
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: kSurfaceColor,
        title: Text(context.t('Daily Budget Limit')),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(suffixText: 'EGP'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Cancel'))),
          TextButton(onPressed: () {
            final limit = double.tryParse(controller.text) ?? 500.0;
            provider.setDailyLimit(limit);
            Navigator.pop(context);
          }, child: Text(context.t('Save'))),
        ],
      ),
    );
  }

  List<Widget> _buildGroupedSpendingList(BuildContext context, BudgetProvider provider) {
    final now = DateTime.now();
    // Apply date filter first
    final filtered = provider.expenses
        .where((e) => _expFilter.matches(e.timestamp))
        .toList();

    final totalCount = filtered.length;
    final displayed = filtered.take(_maxExpensesCount).toList();

    final today     = displayed.where((e) => _isSameDay(e.timestamp, now)).toList();
    final yesterday = displayed.where((e) => _isSameDay(e.timestamp, now.subtract(const Duration(days: 1)))).toList();
    final remaining = displayed.where((e) {
      final d = e.timestamp;
      return !(_isSameDay(d, now) || _isSameDay(d, now.subtract(const Duration(days: 1))));
    }).toList();

    if (filtered.isEmpty) {
      return [_emptyState(context, 'No spending recorded.')];
    }

    List<Widget> list = [];
    if (today.isNotEmpty) {
      list.add(_dateHeader(context.t('Today')));
      list.addAll(today.map((e) => _expenseTile(context, e, provider)));
    }
    if (yesterday.isNotEmpty) {
      list.add(const SizedBox(height: 20));
      list.add(_dateHeader(context.t('Yesterday')));
      list.addAll(yesterday.map((e) => _expenseTile(context, e, provider)));
    }
    if (remaining.isNotEmpty) {
      list.add(const SizedBox(height: 20));
      list.add(_dateHeader(context.t('Earlier')));
      list.addAll(remaining.map((e) => _expenseTile(context, e, provider)));
    }

    if (totalCount > _maxExpensesCount) {
      list.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Center(
            child: TextButton(
              onPressed: () => setState(() => _maxExpensesCount += 30),
              child: Text(context.t('Read More'), style: const TextStyle(color: kPrimaryColor, fontWeight: FontWeight.bold)),
            ),
          ),
        ),
      );
    }

    return list;
  }

  List<Expense> _expensesByDay(List<Expense> all, DateTime day) {
    return all.where((e) => _isSameDay(e.timestamp, day)).toList();
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  Widget _dateHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Text(title, style: const TextStyle(color: kSubtextColor, fontSize: 13, fontWeight: FontWeight.bold)),
    );
  }

  void _exportExpenses(BudgetProvider provider) {
    final filtered = provider.expenses.where((e) => _expFilter.matches(e.timestamp)).toList();
    CsvExportService.exportCsv(
      fileName: 'expenses_${DateTime.now().millisecondsSinceEpoch}',
      headers: ['Date', 'Description', 'Category', 'Amount (EGP)', 'Original Amount', 'Currency', 'Wallet', 'Refunded'],
      rows: filtered.map((e) => [
        e.timestamp.toLocal().toString().substring(0, 10),
        e.description,
        e.category,
        e.amount.toStringAsFixed(2),
        e.originalAmount?.toStringAsFixed(2) ?? '',
        e.originalCurrency ?? 'EGP',
        e.walletName,
        e.isRefunded ? 'Yes' : 'No',
      ]).toList(),
    );
    showExportSnackbar(context);
  }

  void _showRefundConfirm(BuildContext context, Expense expense, BudgetProvider provider) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: kSurfaceColor,
        title: Text(context.t('Refund Spending')),
        content: Text('${context.t('Are you sure you want to refund')} "${expense.description}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Cancel'))),
          TextButton(onPressed: () {
            UIHelper.runProcessingAction(
              context, 
              action: () async {
                await provider.refundExpense(expense);
                return null;
              }, 
              successKey: 'Refund Successful'
            );
          }, child: Text(context.t('Refund'), style: const TextStyle(color: Colors.redAccent))),
        ],
      ),
    );
  }

}
