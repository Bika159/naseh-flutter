import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../widgets/person_suggestions.dart';
import '../providers/budget_provider.dart';
import '../providers/language_provider.dart';
import '../theme.dart';
import '../utils/ui_helper.dart';
import '../widgets/transaction_loading_dialog.dart';
import '../services/export_service.dart';
import '../widgets/animated_widgets.dart';
import '../widgets/settle_debt_dialog.dart';
import 'debt_ledger_screen.dart';

enum _SortMode { newestFirst, oldestFirst, highestAmount, lowestAmount }

class PersonStatementScreen extends StatefulWidget {
  final String personName;
  final String debtType;

  const PersonStatementScreen({
    super.key,
    required this.personName,
    required this.debtType,
  });

  /// The statement currently on screen, so the app-wide "+" button can add a record for this person.
  static PersonStatementScreen? current;

  @override
  State<PersonStatementScreen> createState() => _PersonStatementScreenState();
}

class _PersonStatementScreenState extends State<PersonStatementScreen> {
  bool get isReceivable => widget.debtType == 'receivable';

  // ── Filter State ─────────────────────────────────────────────────────────────
  bool _filtersExpanded = false;
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _minAmountCtrl = TextEditingController();
  final TextEditingController _maxAmountCtrl = TextEditingController();
  DateTime? _fromDate;
  DateTime? _toDate;
  _SortMode _sortMode = _SortMode.newestFirst;
  String _searchText = '';
  final Set<String> _selectedIds = {};
  final Set<String> _hiddenIds = {};
  int _maxCount = 15;

  @override
  void initState() {
    super.initState();
    PersonStatementScreen.current = widget;
    _searchCtrl.addListener(() => setState(() => _searchText = _searchCtrl.text.toLowerCase().trim()));
  }

  @override
  void dispose() {
    if (PersonStatementScreen.current == widget) PersonStatementScreen.current = null;
    _searchCtrl.dispose();
    _minAmountCtrl.dispose();
    _maxAmountCtrl.dispose();
    super.dispose();
  }

  int get _activeFilterCount {
    int count = 0;
    if (_searchText.isNotEmpty) count++;
    if (_minAmountCtrl.text.isNotEmpty) count++;
    if (_maxAmountCtrl.text.isNotEmpty) count++;
    if (_fromDate != null) count++;
    if (_toDate != null) count++;
    return count;
  }

  void _clearFilters() {
    setState(() {
      _searchCtrl.clear();
      _minAmountCtrl.clear();
      _maxAmountCtrl.clear();
      _fromDate = null;
      _toDate = null;
      _searchText = '';
      _selectedIds.clear();
      _hiddenIds.clear();
    });
  }

  List<Debt> _applyFilters(List<Debt> records) {
    List<Debt> result = List.from(records);

    result = result.where((d) => !_hiddenIds.contains(d.id)).toList();

    if (_searchText.isNotEmpty) {
      result = result.where((d) => (d.note ?? '').toLowerCase().contains(_searchText)).toList();
    }

    final minAmt = double.tryParse(_minAmountCtrl.text);
    final maxAmt = double.tryParse(_maxAmountCtrl.text);
    if (minAmt != null) result = result.where((d) => d.amount >= minAmt).toList();
    if (maxAmt != null) result = result.where((d) => d.amount <= maxAmt).toList();

    if (_fromDate != null) {
      result = result.where((d) => !d.createdAt.isBefore(DateTime(_fromDate!.year, _fromDate!.month, _fromDate!.day))).toList();
    }
    if (_toDate != null) {
      result = result.where((d) => d.createdAt.isBefore(DateTime(_toDate!.year, _toDate!.month, _toDate!.day + 1))).toList();
    }

    switch (_sortMode) {
      case _SortMode.newestFirst:
        result.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        break;
      case _SortMode.oldestFirst:
        result.sort((a, b) => a.createdAt.compareTo(b.createdAt));
        break;
      case _SortMode.highestAmount:
        result.sort((a, b) => b.amount.compareTo(a.amount));
        break;
      case _SortMode.lowestAmount:
        result.sort((a, b) => a.amount.compareTo(b.amount));
        break;
    }

    return result;
  }

  bool _isOverdue(String dueDate) {
    if (dueDate == 'Flexible' || dueDate.isEmpty) return false;
    final due = DateTime.tryParse(dueDate);
    if (due == null) return false;
    return due.isBefore(DateTime.now());
  }

  // ── Date Picker ──────────────────────────────────────────────────────────────
  Future<DateTime?> _pickDate(BuildContext context, {DateTime? initial}) async {
    return showDatePicker(
      context: context,
      initialDate: initial ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.dark(
            primary: kPrimaryColor,
            onPrimary: Colors.black,
            surface: kSurfaceColor,
          ),
        ),
        child: child!,
      ),
    );
  }

  // ── Edit Record Dialog ────────────────────────────────────────────────────────
  void _showEditDialog(BuildContext context, Debt debt) {
    final isAr = context.locale == 'ar';
    final amountCtrl = TextEditingController(text: debt.amount.toStringAsFixed(2));
    final noteCtrl = TextEditingController(text: debt.note ?? '');
    DateTime? selectedDueDate;
    bool isFlexible = false;

    if (debt.dueDate == 'Flexible' || debt.dueDate.isEmpty) {
      isFlexible = true;
    } else {
      selectedDueDate = DateTime.tryParse(debt.dueDate);
    }

    String fmt(DateTime? dt) {
      if (dt == null) return '';
      return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    }

    showDialog(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (_, setS) => AlertDialog(
          backgroundColor: kSurfaceColor,
          title: Row(
            children: [
              const Icon(Icons.edit_note_rounded, color: kPrimaryColor, size: 22),
              const SizedBox(width: 10),
              Text(context.t('Edit Record')),
            ],
          ),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Amount
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                    labelText: context.t('Amount (EGP)'),
                    prefixIcon: const Icon(Icons.monetization_on_outlined, size: 20),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 14),
                // Due Date
                Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.white24),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.calendar_today_outlined, size: 20, color: kPrimaryColor),
                        title: Text(
                          isFlexible ? context.t('Flexible') : (selectedDueDate != null ? fmt(selectedDueDate) : context.t('Select due date')),
                          style: TextStyle(color: selectedDueDate != null || isFlexible ? kTextColor : kSubtextColor),
                        ),
                        trailing: const Icon(Icons.chevron_right, color: kSubtextColor),
                        onTap: () async {
                          final picked = await _pickDate(context, initial: selectedDueDate);
                          if (picked != null) setS(() { selectedDueDate = picked; isFlexible = false; });
                        },
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      const Divider(height: 1, color: Colors.white12),
                      SwitchListTile(
                        value: isFlexible,
                        activeColor: kPrimaryColor,
                        title: Text(context.t('Flexible'), style: const TextStyle(fontSize: 14, color: kSubtextColor)),
                        onChanged: (val) => setS(() { isFlexible = val; if (val) selectedDueDate = null; }),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                // Note
                TextField(
                  controller: noteCtrl,
                  maxLines: 2,
                  textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
                  decoration: InputDecoration(
                    labelText: context.t('Reason / Note (Optional)'),
                    prefixIcon: const Icon(Icons.notes_outlined, size: 20),
                    hintText: context.t('e.g. for rent, school fees...'),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx),
              child: Text(context.t('Cancel'), style: const TextStyle(color: Colors.white)),
            ),
            ElevatedButton.icon(
              icon: const Icon(Icons.check_rounded, size: 18),
              label: Text(context.t('Save')),
              style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor, foregroundColor: Colors.black),
              onPressed: () {
                final amount = double.tryParse(amountCtrl.text);
                if (amount == null || amount <= 0) return;
                final updated = Debt(
                  id: debt.id,
                  person: debt.person,
                  amount: amount,
                  dueDate: isFlexible ? 'Flexible' : (selectedDueDate != null ? fmt(selectedDueDate) : 'Flexible'),
                  dueTime: debt.dueTime,
                  type: debt.type,
                  isPaid: debt.isPaid,
                  note: noteCtrl.text.isNotEmpty ? noteCtrl.text : null,
                  createdAt: debt.createdAt,
                );
                Provider.of<BudgetProvider>(context, listen: false).updateDebt(updated);
                Navigator.pop(dCtx);
                UIHelper.showSimplePopup(
                  context, 
                  isSuccess: true, 
                  messageKey: 'Record updated successfully'
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  // ── Delete Confirm ────────────────────────────────────────────────────────────
  void _showDeleteConfirm(BuildContext context, Debt debt) {
    showDialog(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: kSurfaceColor,
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 22),
            const SizedBox(width: 10),
            Text(context.t('Confirm Delete')),
          ],
        ),
        content: Text(context.t('Are you sure you want to delete this record?'),
            style: const TextStyle(fontSize: 15)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx),
            child: Text(context.t('Cancel'), style: const TextStyle(color: Colors.white)),
          ),
          ElevatedButton.icon(
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label: Text(context.t('Delete')),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            onPressed: () {
              Navigator.pop(dCtx);
              UIHelper.runProcessingAction(
                context,
                action: () async {
                  if (debt.id != null) {
                    await Provider.of<BudgetProvider>(context, listen: false).deleteDebt(debt.id!);
                  }
                  return null;
                },
                successKey: 'Record deleted',
                shouldPopParent: false,
              );
              if (debt.id != null && _selectedIds.contains(debt.id)) {
                setState(() => _selectedIds.remove(debt.id));
              }
            },
          ),
        ],
      ),
    );
  }

  void _showBulkDeleteConfirm(BuildContext context, BudgetProvider provider) {
    showDialog(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: kSurfaceColor,
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 22),
            const SizedBox(width: 10),
            Text(context.t('Confirm Delete')),
          ],
        ),
        content: Text(
          '${context.t('Are you sure you want to delete')} ${_selectedIds.length} ${context.t('records')}?',
          style: const TextStyle(fontSize: 15),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx),
            child: Text(context.t('Cancel'), style: const TextStyle(color: Colors.white)),
          ),
          ElevatedButton.icon(
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label: Text(context.t('Delete')),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            onPressed: () async {
              Navigator.pop(dCtx);
              final idsToDelete = _selectedIds.toList();
              setState(() => _selectedIds.clear());
              await provider.deleteMultipleDebts(idsToDelete);
              if (mounted) {
                UIHelper.showSimplePopup(
                  context, 
                  isSuccess: true, 
                  messageKey: 'Records deleted'
                );
              }
            },
          ),
        ],
      ),
    );
  }

  // ── Settle Debt ─────────────────────────────────────────────────────────────
  void _settleDebts(BuildContext context, List<Debt> debts) {
    SettleDebtDialog.show(context, debts: debts, isReceivable: isReceivable);
  }

  // ── Settle All ──────────────────────────────────────────────────────────────
  void _showBulkSettleConfirm(BuildContext context, BudgetProvider provider) {
    final all = provider.debtsByPerson(widget.debtType)[widget.personName] ?? [];
    final toSettle = all.where((d) => _selectedIds.contains(d.id)).toList();
    if (toSettle.isNotEmpty) {
      _settleDebts(context, toSettle);
      setState(() => _selectedIds.clear());
    }
  }


  Future<void> _settleAll(BuildContext context, BudgetProvider provider, List<Debt> debts) async {
    _settleDebts(context, debts);
  }

  // ── Export Sheet ─────────────────────────────────────────────────────────────
  void _showExportOptions(BuildContext context, List<Debt> records, double total, bool isAr) {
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
                      ExportService.exportToPDF(
                        personName: widget.personName,
                        debts: records,
                        total: total,
                        type: isReceivable ? context.t('Owed to Me') : context.t('Money I Owe'),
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
                      ExportService.exportToExcel(
                        personName: widget.personName,
                        debts: records,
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
  Widget _buildFilterPanel(BuildContext context, bool isAr) {
    const border = OutlineInputBorder(borderSide: BorderSide(color: Colors.white24));
    const focusBorder = OutlineInputBorder(borderSide: BorderSide(color: kPrimaryColor));

    Widget dateBox(String label, DateTime? date, VoidCallback onTap, {required IconData icon, required Color color}) {
      return Expanded(
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                border: Border.all(color: date != null ? color.withOpacity(0.6) : Colors.white24),
                borderRadius: BorderRadius.circular(10),
                color: date != null ? color.withOpacity(0.08) : Colors.transparent,
              ),
              child: Row(
                children: [
                  Icon(icon, size: 17, color: date != null ? color : kSubtextColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      date != null ? '${date.day}/${date.month}/${date.year}' : label,
                      style: TextStyle(fontSize: 13, color: date != null ? kTextColor : kSubtextColor),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (date != null)
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: () => setState(() => date == _fromDate ? _fromDate = null : _toDate = null),
                        child: const Icon(Icons.close_rounded, size: 14, color: kSubtextColor),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1A2E14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kPrimaryColor.withOpacity(0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Search
          TextField(
            controller: _searchCtrl,
            textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
            decoration: InputDecoration(
              hintText: context.t('Search by note...'),
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: _searchText.isNotEmpty
                  ? IconButton(icon: const Icon(Icons.close_rounded, size: 16), onPressed: () => _searchCtrl.clear())
                  : null,
              border: border,
              enabledBorder: border,
              focusedBorder: focusBorder,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              isDense: true,
            ),
          ),
          const SizedBox(height: 12),
          // Amount range
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _minAmountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textDirection: TextDirection.ltr,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: context.t('Min Amount'),
                    prefixIcon: const Icon(Icons.south_rounded, size: 17, color: kPrimaryColor),
                    border: border,
                    enabledBorder: border,
                    focusedBorder: focusBorder,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
                    isDense: true,
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10),
                child: Text('—', style: TextStyle(color: kSubtextColor, fontSize: 16)),
              ),
              Expanded(
                child: TextField(
                  controller: _maxAmountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textDirection: TextDirection.ltr,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: context.t('Max Amount'),
                    prefixIcon: const Icon(Icons.north_rounded, size: 17, color: Colors.orangeAccent),
                    border: border,
                    enabledBorder: border,
                    focusedBorder: focusBorder,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Date range
          Row(
            children: [
              dateBox(context.t('From Date'), _fromDate, () async {
                final d = await _pickDate(context, initial: _fromDate);
                if (d != null) setState(() => _fromDate = d);
              }, icon: Icons.calendar_month_outlined, color: kPrimaryColor),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10),
                child: Icon(Icons.arrow_forward_rounded, size: 16, color: kSubtextColor),
              ),
              dateBox(context.t('To Date'), _toDate, () async {
                final d = await _pickDate(context, initial: _toDate);
                if (d != null) setState(() => _toDate = d);
              }, icon: Icons.calendar_month_outlined, color: Colors.orangeAccent),
            ],
          ),
          // Clear button
          if (_activeFilterCount > 0) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.clear_all_rounded, size: 18),
                label: Text(context.t('Clear Filters')),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.redAccent,
                  side: const BorderSide(color: Colors.redAccent),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                ),
                onPressed: _clearFilters,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Sort Dropdown ─────────────────────────────────────────────────────────────
  Widget _buildSortButton(BuildContext context) {
    final labels = {
      _SortMode.newestFirst: context.t('Newest First'),
      _SortMode.oldestFirst: context.t('Oldest First'),
      _SortMode.highestAmount: context.t('Highest Amount'),
      _SortMode.lowestAmount: context.t('Lowest Amount'),
    };
    return PopupMenuButton<_SortMode>(
      color: kSurfaceColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onSelected: (mode) => setState(() => _sortMode = mode),
      itemBuilder: (_) => labels.entries.map((e) => PopupMenuItem(value: e.key, child: Text(e.value))).toList(),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.07),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.white12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.sort_rounded, size: 18, color: kSubtextColor),
            const SizedBox(width: 6),
            Text(labels[_sortMode]!, style: const TextStyle(fontSize: 13, color: kTextColor)),
            const SizedBox(width: 4),
            const Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: kSubtextColor),
          ],
        ),
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final isAr = context.locale == 'ar';
    final textDir = isAr ? TextDirection.rtl : TextDirection.ltr;
    final accent = isReceivable ? kPrimaryColor : Colors.orangeAccent;

    return Consumer<BudgetProvider>(
      builder: (context, provider, _) {
        final allDebts = provider.debtsByPerson(widget.debtType);
        final allRecords = allDebts[widget.personName] ?? [];
        final filtered = _applyFilters(allRecords);
        final grandTotal = allRecords.fold(0.0, (s, d) => s + d.amount);
        final filteredTotal = filtered.fold(0.0, (s, d) => s + d.amount);
        final overdueCount = allRecords.where((d) => _isOverdue(d.dueDate)).length;

        return Directionality(
          textDirection: textDir,
          child: Scaffold(
            backgroundColor: kBgColor,
            appBar: AppBar(
              backgroundColor: kSurfaceColor,
              elevation: 0,
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.personName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                  Text(
                    provider.aliasesOf(widget.personName).isEmpty
                        ? context.t('Statement')
                        : '${context.t('Statement')} · ${context.t('people_aka')} ${provider.aliasesOf(widget.personName).join('، ')}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: kSubtextColor),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  icon: const Icon(Icons.receipt_long_rounded, color: kPrimaryColor),
                  tooltip: isAr ? 'كشف حساب كامل (بالمسدد)' : 'Full statement (incl. settled)',
                  onPressed: () => DebtLedgerScreen.open(context, widget.personName),
                ),
                IconButton(
                  icon: const Icon(Icons.link_rounded, color: kSubtextColor),
                  tooltip: context.t('people_other_names'),
                  onPressed: () => showDialog(context: context, builder: (_) => _OtherNamesDialog(person: widget.personName)),
                ),
                if (_selectedIds.isNotEmpty) ...[
                  IconButton(
                    icon: const Icon(Icons.check_circle_outline_rounded, color: Colors.greenAccent),
                    onPressed: () => _showBulkSettleConfirm(context, provider),
                    tooltip: context.t('Settle Selected'),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                    onPressed: () => _showBulkDeleteConfirm(context, provider),
                    tooltip: context.t('Delete Selected'),
                  ),
                  const VerticalDivider(width: 1, indent: 15, endIndent: 15, color: Colors.white10),
                ],
                if (allRecords.isNotEmpty) ...[
                  IconButton(
                    icon: const Icon(Icons.share_rounded, color: kPrimaryColor),
                    tooltip: context.t('Export'),
                    onPressed: () => _showExportOptions(context, allRecords, grandTotal, isAr),
                  ),
                  MediaQuery.of(context).size.width < 700
                    ? IconButton(
                        icon: Icon(Icons.done_all_rounded, color: accent),
                        tooltip: context.t('Settle All'),
                        onPressed: () => _settleAll(context, provider, allRecords),
                      )
                    : Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: ElevatedButton.icon(
                          icon: const Icon(Icons.done_all_rounded, size: 18),
                          label: Text(context.t('Settle All')),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: accent,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                          ),
                          onPressed: () => _settleAll(context, provider, allRecords),
                        ),
                      ),
                ],
              ],
            ),
            body: allRecords.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check_circle_outline, size: 64, color: accent.withOpacity(0.4)),
                        const SizedBox(height: 12),
                        Text(context.t('No active debts for this person.'),
                            style: const TextStyle(color: kSubtextColor, fontSize: 16)),
                      ],
                    ),
                  )
                : Column(
                    children: [
                      // ── Grand Total Banner ────────────────────────────────
                      Container(
                        margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: isReceivable
                                ? [const Color(0xFF1A3A14), const Color(0xFF0D2409)]
                                : [const Color(0xFF3A1A14), const Color(0xFF240D09)],
                          ),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: accent.withOpacity(0.4)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(context.t('Grand Total'),
                                      style: const TextStyle(color: kSubtextColor, fontSize: 13)),
                                  const SizedBox(height: 4),
                                  AnimatedNumberText(
                                    grandTotal,
                                    format: 'EGP',
                                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: accent),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                _StatChip(label: '${allRecords.length} ${context.t('records')}', color: accent),
                                if (overdueCount > 0) ...[
                                  const SizedBox(height: 4),
                                  _StatChip(label: '$overdueCount ${context.t('Overdue')}', color: Colors.redAccent),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),

                      // ── Toolbar ───────────────────────────────────────────
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                        child: Row(
                          children: [
                            // Filter toggle button
                            MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                onTap: () => setState(() => _filtersExpanded = !_filtersExpanded),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: _filtersExpanded || _activeFilterCount > 0
                                        ? kPrimaryColor.withOpacity(0.15)
                                        : Colors.white.withOpacity(0.07),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: _activeFilterCount > 0 ? kPrimaryColor.withOpacity(0.5) : Colors.white12,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.tune_rounded, size: 18,
                                          color: _activeFilterCount > 0 ? kPrimaryColor : kSubtextColor),
                                      const SizedBox(width: 6),
                                      Text(
                                        _activeFilterCount > 0
                                            ? '${context.t('Filters')} ($_activeFilterCount)'
                                            : context.t('Filters'),
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: _activeFilterCount > 0 ? kPrimaryColor : kTextColor,
                                          fontWeight: _activeFilterCount > 0 ? FontWeight.bold : FontWeight.normal,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(
                                        _filtersExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                                        size: 16, color: kSubtextColor,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            _buildSortButton(context),
                            const Spacer(),
                            // Filtered total
                            if (_activeFilterCount > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.06),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text('${filtered.length}/${allRecords.length}  •  ', style: const TextStyle(fontSize: 12, color: kSubtextColor)),
                                    AnimatedNumberText(
                                      filteredTotal,
                                      format: 'EGP',
                                      style: const TextStyle(fontSize: 12, color: kSubtextColor),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),

                      // ── Filter Panel ──────────────────────────────────────
                      if (_filtersExpanded) ...[
                        const SizedBox(height: 6),
                        _buildFilterPanel(context, isAr),
                      ],
                      const SizedBox(height: 8),

                      // ── Table Header ──────────────────────────────────────
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 16),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                        decoration: BoxDecoration(
                          color: kSurfaceColor,
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(12),
                            topRight: Radius.circular(12),
                          ),
                        ),
                        child: _TableHeader(
                          isAr: isAr, 
                          context: context,
                          allSelected: filtered.isNotEmpty && filtered.every((d) => _selectedIds.contains(d.id)),
                          onSelectAll: (val) {
                            setState(() {
                              if (val == true) {
                                _selectedIds.addAll(filtered.map((d) => d.id!));
                              } else {
                                for (final d in filtered) {
                                  _selectedIds.remove(d.id);
                                }
                              }
                            });
                          },
                        ),
                      ),

                      if (_hiddenIds.isNotEmpty)
                        Container(
                          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.05),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(context.t('Show Hidden Records').replaceAll('{0}', '${_hiddenIds.length}'), 
                                style: const TextStyle(color: Colors.white70)),
                              TextButton(
                                onPressed: () => setState(() => _hiddenIds.clear()),
                                child: Text(context.t('Refresh'), style: const TextStyle(color: kPrimaryColor)),
                              ),
                            ],
                          ),
                        ),

                      // ── Rows ──────────────────────────────────────────────
                      Expanded(
                        child: filtered.isEmpty
                            ? Center(
                                child: Text(
                                  context.t('No records match your filters'),
                                  style: const TextStyle(color: kSubtextColor, fontSize: 15),
                                ),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.only(left: 16, right: 16, bottom: 24),
                                itemCount: filtered.take(_maxCount).length + (filtered.length > _maxCount ? 1 : 0),
                                separatorBuilder: (_, __) => const Divider(height: 1, color: Colors.white10),
                                itemBuilder: (_, i) {
                                  if (i == filtered.take(_maxCount).length) {
                                    return Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 20),
                                      child: Center(
                                        child: TextButton(
                                          onPressed: () => setState(() => _maxCount += 30),
                                          child: Text(context.t('Read More'), style: const TextStyle(color: kPrimaryColor, fontWeight: FontWeight.bold)),
                                        ),
                                      ),
                                    );
                                  }
                                  final debt = filtered[i];
                                  return AnimatedEntry(
                                    delay: Duration(milliseconds: i * 50),
                                    child: _RecordRow(
                                      debt: debt,
                                      rowNumber: i + 1,
                                      isAr: isAr,
                                      isReceivable: isReceivable,
                                      isOverdue: _isOverdue(debt.dueDate),
                                      isSelected: _selectedIds.contains(debt.id),
                                      onSelectChanged: (val) {
                                        setState(() {
                                          if (val == true) {
                                            _selectedIds.add(debt.id!);
                                          } else {
                                            _selectedIds.remove(debt.id);
                                          }
                                        });
                                      },
                                      onSettle: () => _settleDebts(context, [debt]),
                                      onEdit: () => _showEditDialog(context, debt),
                                      onDelete: () => _showDeleteConfirm(context, debt),
                                      onHide: () => setState(() => _hiddenIds.add(debt.id!)),
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
          ),
        );
      },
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

// ── Stat Chip ─────────────────────────────────────────────────────────────────
class _StatChip extends StatelessWidget {
  final String label;
  final Color color;
  const _StatChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: color)),
    );
  }
}

class _TableHeader extends StatelessWidget {
  final bool isAr;
  final BuildContext context;
  final bool allSelected;
  final ValueChanged<bool?> onSelectAll;

  const _TableHeader({
    required this.isAr, 
    required this.context,
    required this.allSelected,
    required this.onSelectAll,
  });

  @override
  Widget build(BuildContext ctx) {
    // Hide table header on mobile — card view is used instead
    if (MediaQuery.of(ctx).size.width < 700) return const SizedBox.shrink();
    final style = TextStyle(
      fontFamily: isAr ? 'Cairo' : 'Inter',
      fontSize: 13,
      fontWeight: FontWeight.w700,
      color: kSubtextColor,
      letterSpacing: isAr ? 0 : 0.5,
    );
    return Row(
      children: [
        // Selection Checkbox
        SizedBox(
          width: 40,
          child: Checkbox(
            value: allSelected,
            onChanged: onSelectAll,
            activeColor: kPrimaryColor,
            side: const BorderSide(color: Colors.white24, width: 2),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(width: 36, child: Text('#', style: style, textAlign: TextAlign.center)),
        const SizedBox(width: 12),
        Expanded(flex: 3, child: Text(ctx.t('Created Date'), style: style)),
        const SizedBox(width: 8),
        Expanded(flex: 3, child: Text(ctx.t('Amount'), style: style, textAlign: TextAlign.center)),
        const SizedBox(width: 8),
        Expanded(flex: 3, child: Text(ctx.t('Due Date'), style: style, textAlign: TextAlign.center)),
        const SizedBox(width: 8),
        Expanded(flex: 4, child: Text(ctx.t('Reason / Note'), style: style)),
        // Actions column header
        const SizedBox(width: 170),
      ],
    );
  }
}

// ── Record Row ────────────────────────────────────────────────────────────────
class _RecordRow extends StatelessWidget {
  final Debt debt;
  final bool isAr;
  final bool isReceivable;
  final bool isOverdue;
  final VoidCallback onSettle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onHide;
  final int rowNumber;
  final bool isSelected;
  final ValueChanged<bool?> onSelectChanged;

  const _RecordRow({
    required this.debt,
    required this.isAr,
    required this.isReceivable,
    required this.isOverdue,
    required this.onSettle,
    required this.onEdit,
    required this.onDelete,
    required this.onHide,
    required this.rowNumber,
    required this.isSelected,
    required this.onSelectChanged,
  });

  String _formatDate(DateTime dt) {
    final ar = ['الإثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
    final en = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final dayName = isAr ? ar[dt.weekday - 1] : en[dt.weekday - 1];
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    return '$dayName $d/$mo\n$h:$m';
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 700;
    final accent = isReceivable ? kPrimaryColor : Colors.orangeAccent;
    final bodyFont = isAr ? 'Cairo' : 'Inter';
    final dueDateColor = isOverdue ? Colors.redAccent : accent;
    final rowBg = rowNumber.isOdd ? kSurfaceColor : const Color(0xFF172411);

    // ── Mobile Card Layout ────────────────────────────────────────────────────────
    if (isMobile) {
      return Container(
        margin: const EdgeInsets.only(bottom: 2),
        color: rowBg,
        padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Row 1: Checkbox + # + Amount + Due Date
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: 30,
                  height: 30,
                  child: Checkbox(
                    value: isSelected,
                    onChanged: onSelectChanged,
                    activeColor: accent,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    side: const BorderSide(color: Colors.white24, width: 2),
                    shape: const CircleBorder(),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  width: 26, height: 26,
                  decoration: BoxDecoration(
                    color: accent.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '$rowNumber',
                    style: const TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w800, fontSize: 13, color: kTextColor),
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      debt.amount.toStringAsFixed(2),
                      style: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w800, fontSize: 18, color: accent),
                    ),
                    Text(
                      'EGP',
                      style: TextStyle(fontFamily: 'Inter', fontSize: 10, color: accent.withOpacity(0.7), letterSpacing: 1.2),
                    ),
                  ],
                ),
                const Spacer(),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: dueDateColor.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: dueDateColor.withOpacity(0.35)),
                      ),
                      child: Text(
                        debt.dueDate,
                        style: TextStyle(fontFamily: bodyFont, fontSize: 11, fontWeight: FontWeight.w600, color: dueDateColor),
                      ),
                    ),
                    if (isOverdue) ...[
                      const SizedBox(height: 2),
                      Text(
                        isAr ? 'متأخر' : 'OVERDUE',
                        style: const TextStyle(fontSize: 9, color: Colors.redAccent, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ],
                ),
              ],
            ),
            // Note
            if (debt.note?.isNotEmpty == true) ...[
              const SizedBox(height: 6),
              Text(
                debt.note!,
                style: TextStyle(fontFamily: bodyFont, fontSize: 12, color: Colors.white70, height: 1.4),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            const SizedBox(height: 8),
            // Row 2: Date + Actions
            Row(
              children: [
                Text(
                  _formatDate(debt.createdAt).replaceAll('\n', ' '),
                  style: const TextStyle(fontFamily: 'Inter', fontSize: 11, color: kSubtextColor),
                ),
                const Spacer(),
                Material(
                  color: Colors.white.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(6),
                  child: InkWell(
                    onTap: onHide,
                    borderRadius: BorderRadius.circular(6),
                    child: const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.visibility_off_rounded, size: 14, color: Colors.white54)),
                  ),
                ),
                const SizedBox(width: 4),
                Material(
                  color: Colors.blueAccent.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(6),
                  child: InkWell(
                    onTap: onEdit,
                    borderRadius: BorderRadius.circular(6),
                    child: const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.edit_rounded, size: 14, color: Colors.blueAccent)),
                  ),
                ),
                const SizedBox(width: 4),
                Material(
                  color: Colors.redAccent.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(6),
                  child: InkWell(
                    onTap: onDelete,
                    borderRadius: BorderRadius.circular(6),
                    child: const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.delete_outline_rounded, size: 14, color: Colors.redAccent)),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 32,
                  child: ElevatedButton(
                    onPressed: onSettle,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      textStyle: TextStyle(fontFamily: bodyFont, fontSize: 12, fontWeight: FontWeight.w700),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      elevation: 0,
                    ),
                    child: Text(context.t('Settle')),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    // ── Desktop Table Row ─────────────────────────────────────────────────────────
    return Container(
      color: rowBg,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Selection Checkbox
          SizedBox(
            width: 40,
            child: Checkbox(
              value: isSelected,
              onChanged: onSelectChanged,
              activeColor: accent,
              side: const BorderSide(color: Colors.white24, width: 2),
              shape: const CircleBorder(),
            ),
          ),
          const SizedBox(width: 8),
          // # Number
          SizedBox(
            width: 36,
            child: Container(
              height: 32,
              decoration: BoxDecoration(
                color: accent.withOpacity(0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              alignment: Alignment.center,
              child: Text(
                '$rowNumber',
                style: const TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w800, fontSize: 15, color: kTextColor),
              ),
            ),
          ),
          const SizedBox(width: 12),

          // Created Date
          Expanded(
            flex: 3,
            child: Text(
              _formatDate(debt.createdAt),
              style: TextStyle(fontFamily: bodyFont, fontSize: 14, height: 1.55, color: kTextColor),
            ),
          ),
          const SizedBox(width: 8),

          // Amount
          Expanded(
            flex: 3,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  debt.amount.toStringAsFixed(2),
                  style: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w800, fontSize: 17, color: accent),
                  textAlign: TextAlign.center,
                ),
                Text(
                  'EGP',
                  style: TextStyle(fontFamily: 'Inter', fontSize: 11, color: accent.withOpacity(0.7), letterSpacing: 1.2),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),

          // Due Date
          Expanded(
            flex: 3,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: dueDateColor.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: dueDateColor.withOpacity(0.35)),
                    ),
                    child: Text(
                      debt.dueDate,
                      style: TextStyle(fontFamily: bodyFont, fontSize: 13, fontWeight: FontWeight.w600, color: dueDateColor),
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (isOverdue) ...[
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.redAccent.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        isAr ? 'متأخر' : 'OVERDUE',
                        style: const TextStyle(fontSize: 10, color: Colors.redAccent, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),

          // Reason / Note
          Expanded(
            flex: 4,
            child: Text(
              debt.note?.isNotEmpty == true ? debt.note! : '—',
              style: TextStyle(
                fontFamily: bodyFont,
                fontSize: 14,
                height: 1.5,
                color: debt.note?.isNotEmpty == true ? kTextColor : kSubtextColor,
                fontStyle: debt.note?.isNotEmpty == true ? FontStyle.normal : FontStyle.italic,
              ),
              overflow: TextOverflow.ellipsis,
              maxLines: 2,
            ),
          ),
          const SizedBox(width: 10),

          // Action buttons
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Hide
              Tooltip(
                message: context.t('Hide Record'),
                child: Material(
                  color: Colors.white.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(7),
                  child: InkWell(
                    onTap: onHide,
                    borderRadius: BorderRadius.circular(7),
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(Icons.visibility_off_rounded, size: 16, color: Colors.white54),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              // Edit
              Tooltip(
                message: isAr ? 'تعديل' : 'Edit',
                child: Material(
                  color: Colors.blueAccent.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(7),
                  child: InkWell(
                    onTap: onEdit,
                    borderRadius: BorderRadius.circular(7),
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(Icons.edit_rounded, size: 18, color: Colors.blueAccent),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              // Delete
              Tooltip(
                message: isAr ? 'حذف' : 'Delete',
                child: Material(
                  color: Colors.redAccent.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(7),
                  child: InkWell(
                    onTap: onDelete,
                    borderRadius: BorderRadius.circular(7),
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(Icons.delete_outline_rounded, size: 18, color: Colors.redAccent),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Settle
              SizedBox(
                width: 76,
                child: ElevatedButton(
                  onPressed: onSettle,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
                    textStyle: TextStyle(fontFamily: bodyFont, fontSize: 13, fontWeight: FontWeight.w700),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                    elevation: 0,
                  ),
                  child: Text(context.t('Settle')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The person's other names (their company, a nickname…). Adding one moves any records saved under it to this person,
/// and from then on the app and the Telegram bot count that name as them.
class _OtherNamesDialog extends StatefulWidget {
  final String person;
  const _OtherNamesDialog({required this.person});

  @override
  State<_OtherNamesDialog> createState() => _OtherNamesDialogState();
}

class _OtherNamesDialogState extends State<_OtherNamesDialog> {
  final _ctrl = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _add(BudgetProvider provider) async {
    final name = _ctrl.text.trim();
    if (name.isEmpty || _busy) return;
    setState(() => _busy = true);
    await provider.linkPersonName(widget.person, name);
    if (!mounted) return;
    _ctrl.clear();
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<BudgetProvider>(context);
    final aliases = provider.aliasesOf(widget.person);
    final moving = BudgetProvider.normName(_ctrl.text).isEmpty
        ? 0
        : provider.debts.where((d) => BudgetProvider.normName(d.person) == BudgetProvider.normName(_ctrl.text)).length;
    return AlertDialog(
      backgroundColor: kSurfaceColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: kPrimaryColor.withOpacity(0.3))),
      title: Row(children: [
        const Icon(Icons.link_rounded, color: kPrimaryColor),
        const SizedBox(width: 10),
        Expanded(child: Text(context.t('people_other_names_of').replaceAll('{0}', widget.person), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold))),
      ]),
      content: SizedBox(
        width: 420,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(context.t('people_other_names_hint'), style: const TextStyle(color: kSubtextColor, fontSize: 12, height: 1.6)),
          const SizedBox(height: 14),
          if (aliases.isNotEmpty) ...[
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final a in aliases)
                InputChip(
                  label: Text(a),
                  onDeleted: () => provider.removePersonAlias(widget.person, a),
                  backgroundColor: kPrimaryColor.withOpacity(0.08),
                  side: BorderSide(color: kPrimaryColor.withOpacity(0.3)),
                  labelStyle: const TextStyle(color: kTextColor, fontSize: 12),
                  deleteIconColor: kSubtextColor,
                ),
            ]),
            const SizedBox(height: 14),
          ],
          TextField(
            controller: _ctrl,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _add(provider),
            decoration: InputDecoration(
              hintText: context.t('people_alias_hint'),
              prefixIcon: const Icon(Icons.badge_outlined, size: 20),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          PersonSuggestions(query: _ctrl.text, onPick: (n) => setState(() => _ctrl.text = n)),
          if (moving > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(context.t('people_will_move').replaceAll('{0}', '$moving').replaceAll('{1}', widget.person),
                  style: const TextStyle(color: Colors.amber, fontSize: 12)),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Close'), style: const TextStyle(color: kSubtextColor))),
        ElevatedButton.icon(
          onPressed: _ctrl.text.trim().isEmpty || _busy ? null : () => _add(provider),
          icon: const Icon(Icons.add_link_rounded, size: 18),
          label: Text(context.t('people_link')),
          style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor, foregroundColor: Colors.black),
        ),
      ],
    );
  }
}
