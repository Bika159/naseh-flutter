import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/models.dart';
import '../providers/budget_provider.dart';
import '../providers/language_provider.dart';
import '../theme.dart';
import '../utils/ui_helper.dart';
import '../utils/logo_helper.dart';
import 'other_reason_field.dart';
import 'person_suggestions.dart';

/// One expense in the dialog. The dialog holds several so a whole day can be logged in one go.
class _ExpenseEntry {
  final amount = TextEditingController();
  final desc = TextEditingController();
  final reason = TextEditingController();
  String? walletId;
  String currency = 'EGP';
  String? category;
  // The monthly commitment this spending counts toward (e.g. fuel → the fuel budget). Guessed from the
  // description until the user picks one themselves.
  String? obligationId;
  bool obligationTouched = false;

  _ExpenseEntry({this.walletId, this.currency = 'EGP'});

  void dispose() {
    amount.dispose();
    desc.dispose();
    reason.dispose();
  }
}

class AddExpenseDialog extends StatefulWidget {
  const AddExpenseDialog({super.key});

  @override
  State<AddExpenseDialog> createState() => _AddExpenseDialogState();
}

class _AddExpenseDialogState extends State<AddExpenseDialog> {
  final _loanToPersonController = TextEditingController();
  final List<_ExpenseEntry> _entries = [_ExpenseEntry()];
  String? _error;
  String _selectedType = 'daily'; // 'daily' (personal, counts toward the daily limit), 'work', 'loan', 'investment'

  final List<String> _categories = [
    'Food', 'Transport', 'Shopping', 'Medical', 'Entertainment', 'Utilities', 'Other'
  ];

  @override
  void dispose() {
    _loanToPersonController.dispose();
    for (final e in _entries) {
      e.dispose();
    }
    super.dispose();
  }

  void _guessObligation(BudgetProvider provider, _ExpenseEntry e) {
    if (e.obligationTouched) return;
    final desc = BudgetProvider.normName(e.desc.text);
    final now = DateTime.now();
    final named = provider.obligations.where((o) =>
        !o.isSkippedIn(now) && BudgetProvider.normName(o.title).split(' ').any((w) => w.length > 2 && desc.contains(w)));
    e.obligationId = named.length == 1 ? named.first.id : null;
  }

  /// The currency a wallet is normally spent in (USD/SAR/USDT for multi-asset wallets).
  String _defaultCurrency(Wallet wallet) {
    final multi = wallet.multiAssets;
    if (multi != null && multi.isNotEmpty) {
      for (final c in ['USD', 'SAR', 'USDT']) {
        if (multi.containsKey(c)) return c;
      }
      return multi.keys.first;
    }
    return wallet.currency.toUpperCase();
  }

  List<String> _currenciesOf(Wallet? w) {
    if (w == null) return ['EGP'];
    final available = [w.currency.toUpperCase()];
    for (final k in w.multiAssets?.keys ?? const <String>[]) {
      if (!available.contains(k.toUpperCase())) available.add(k.toUpperCase());
    }
    return available;
  }

  /// "+ مصروف تاني": a new empty entry on the same wallet as the last one.
  void _addEntry() {
    final last = _entries.last;
    setState(() {
      _entries.add(_ExpenseEntry(walletId: last.walletId, currency: last.currency));
      _error = null;
    });
  }

  double _toEgp(BudgetProvider provider, double amount, String currency) {
    final r = provider.rates;
    switch (currency) {
      case 'USD':
        return amount * (r['USD_EGP'] ?? 55.3);
      case 'USDT':
        return amount * (r['USDT_EGP'] ?? 55.3);
      case 'SAR':
        return amount * (r['SAR_EGP'] ?? 14.74);
      case 'BTC':
        return amount * (r['BTC_USDT'] ?? 80000.0) * (r['USDT_EGP'] ?? 55.3);
    }
    return amount;
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<BudgetProvider>(context);
    final wallets = provider.wallets;
    final many = _entries.length > 1;
    final total = _entries.fold<double>(0, (s, e) => s + _toEgp(provider, double.tryParse(e.amount.text) ?? 0, e.currency));

    return AlertDialog(
      backgroundColor: kSurfaceColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: kPrimaryColor, width: 0.5)),
      title: Text(context.t('Add Expense'), style: GoogleFonts.cairo(fontWeight: FontWeight.bold, color: kPrimaryColor)),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // --- Type Selection (applies to every entry) ---
              Text(context.t('Expense Nature'), style: const TextStyle(color: kSubtextColor, fontSize: 12, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    _buildTypeOption('daily', Icons.shopping_bag_outlined, 'Personal'),
                    _buildTypeOption('work', Icons.work_outline_rounded, 'Work'),
                    // A loan is to one person, so it stays a single entry.
                    if (!many) _buildTypeOption('loan', Icons.handshake_outlined, 'Loan'),
                    _buildTypeOption('investment', Icons.trending_up_rounded, 'Investment'),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              if (_selectedType == 'loan') ...[
                TextField(
                  controller: _loanToPersonController,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: context.t('Who did you lend to?'),
                    labelStyle: const TextStyle(color: kPrimaryColor, fontSize: 13),
                    prefixIcon: const Icon(Icons.person_outline, size: 20, color: kPrimaryColor),
                    enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: kPrimaryColor)),
                  ),
                  style: const TextStyle(color: Colors.white),
                ),
                PersonSuggestions(
                  query: _loanToPersonController.text,
                  onPick: (name) => setState(() => _loanToPersonController.text = name),
                ),
                const SizedBox(height: 16),
              ],

              for (var i = 0; i < _entries.length; i++) _entryCard(provider, wallets, i),

              if (_selectedType != 'loan')
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: kPrimaryColor,
                    side: BorderSide(color: kPrimaryColor.withOpacity(0.5)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _addEntry,
                  icon: const Icon(Icons.add_rounded),
                  label: Text(context.t('exp_add_another')),
                ),

              if (many && total > 0) ...[
                const SizedBox(height: 14),
                Text(
                  '${context.t('exp_total')}: ${provider.formatValue(total)} (${_entries.length} ${context.t('exp_items')})',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.cairo(color: kPrimaryColor, fontWeight: FontWeight.bold),
                ),
              ],
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Row(children: [
                    const Icon(Icons.error_outline_rounded, color: Colors.redAccent, size: 18),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_error!, style: const TextStyle(color: Colors.redAccent, fontSize: 13, fontWeight: FontWeight.w600))),
                  ]),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Cancel'), style: const TextStyle(color: kSubtextColor))),
        ElevatedButton(
          onPressed: () => _save(provider, wallets),
          style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor, foregroundColor: Colors.black),
          child: Text(many ? '${context.t('Save')} (${_entries.length})' : context.t('Save'), style: const TextStyle(fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }

  Widget _entryCard(BudgetProvider provider, List<Wallet> wallets, int i) {
    final e = _entries[i];
    final wallet = wallets.where((w) => w.id == e.walletId).firstOrNull;
    final many = _entries.length > 1;
    final active = provider.obligations.where((o) => !o.isSkippedIn(DateTime.now())).toList();
    final linked = active.where((o) => o.id == e.obligationId).firstOrNull;
    const underline = UnderlineInputBorder(borderSide: BorderSide(color: kSubtextColor));

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: EdgeInsets.fromLTRB(14, many ? 6 : 10, 14, 14),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(many ? 0.04 : 0),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: many ? Colors.white12 : Colors.transparent),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (many)
          Row(children: [
            Text('${context.t('exp_item')} ${i + 1}', style: const TextStyle(color: kPrimaryColor, fontWeight: FontWeight.w800, fontSize: 12)),
            const Spacer(),
            IconButton(
              tooltip: context.t('Delete'),
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close_rounded, size: 18, color: kSubtextColor),
              onPressed: () => setState(() {
                _entries.removeAt(i).dispose();
                _error = null;
              }),
            ),
          ]),
        // Amount first, then where it was paid from.
        Row(children: [
          Expanded(
            flex: 2,
            child: TextField(
              controller: e.amount,
              autofocus: i == _entries.length - 1,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: context.t('Amount'), labelStyle: const TextStyle(color: kSubtextColor), enabledBorder: underline),
              style: const TextStyle(color: Colors.white),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: DropdownButtonFormField<String>(
              value: e.currency,
              dropdownColor: kSurfaceColor,
              decoration: const InputDecoration(enabledBorder: underline),
              items: _currenciesOf(wallet)
                  .map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(color: Colors.white, fontSize: 13))))
                  .toList(),
              onChanged: (v) => setState(() => e.currency = v!),
            ),
          ),
        ]),
        if (e.currency != 'EGP' && e.amount.text.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '≈ ${_toEgp(provider, double.tryParse(e.amount.text) ?? 0, e.currency).toStringAsFixed(2)} EGP',
              style: GoogleFonts.cairo(color: kPrimaryColor, fontWeight: FontWeight.bold, fontSize: 12),
            ),
          ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: e.walletId,
          dropdownColor: kSurfaceColor,
          isExpanded: true,
          decoration: InputDecoration(labelText: context.t('Select Wallet'), labelStyle: const TextStyle(color: kSubtextColor), enabledBorder: underline),
          items: wallets.map((w) => DropdownMenuItem(
                value: w.id,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(child: Text(context.t(w.name), overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 13))),
                    if (w.multiAssets != null && w.multiAssets!.isNotEmpty)
                      Text(context.t('assets_count').replaceAll('{0}', '${w.multiAssets!.length}'),
                          style: const TextStyle(color: Colors.blueAccent, fontSize: 11, fontWeight: FontWeight.bold))
                    else
                      Text('${w.balance.toStringAsFixed(0)} ${w.currency}',
                          style: const TextStyle(color: kPrimaryColor, fontSize: 11, fontWeight: FontWeight.bold)),
                  ],
                ),
              )).toList(),
          onChanged: (val) => setState(() {
            e.walletId = val;
            if (val != null) e.currency = _defaultCurrency(wallets.firstWhere((w) => w.id == val));
          }),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: e.desc,
          onChanged: (_) => setState(() => _guessObligation(provider, e)),
          decoration: InputDecoration(labelText: context.t('Expense Description'), labelStyle: const TextStyle(color: kSubtextColor), enabledBorder: underline),
          style: const TextStyle(color: Colors.white),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: e.category,
          dropdownColor: kSurfaceColor,
          decoration: InputDecoration(labelText: context.t('Select Category'), labelStyle: const TextStyle(color: kSubtextColor), enabledBorder: underline),
          items: _categories.map((c) => DropdownMenuItem(value: c, child: Text(context.t(c), style: const TextStyle(color: Colors.white)))).toList(),
          onChanged: (val) => setState(() {
            e.category = val;
            _error = null;
          }),
        ),
        OtherReasonField(visible: e.category == 'Other', controller: e.reason),
        if (_selectedType != 'loan' && active.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(context.t('exp_commitment'), style: const TextStyle(color: kSubtextColor, fontSize: 12, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final o in active)
              ChoiceChip(
                avatar: LogoHelper.brandLogo(name: o.title, size: 18),
                label: Text(o.title),
                selected: linked?.id == o.id,
                onSelected: (on) => setState(() {
                  e.obligationTouched = true;
                  e.obligationId = on ? o.id : null;
                }),
                selectedColor: kPrimaryColor.withOpacity(0.18),
                backgroundColor: Colors.transparent,
                side: BorderSide(color: linked?.id == o.id ? kPrimaryColor.withOpacity(0.6) : Colors.white12),
                labelStyle: TextStyle(color: linked?.id == o.id ? kPrimaryColor : kSubtextColor, fontSize: 12),
                showCheckmark: false,
              ),
          ]),
        ],
      ]),
    );
  }

  void _save(BudgetProvider provider, List<Wallet> wallets) {
    final many = _entries.length > 1;
    // Check everything first, so nothing is saved while one entry is still missing a field.
    for (var i = 0; i < _entries.length; i++) {
      final e = _entries[i];
      final amount = double.tryParse(e.amount.text) ?? 0;
      String? error;
      if (_selectedType == 'loan' && _loanToPersonController.text.trim().isEmpty) {
        error = context.t('Enter who you lent to');
      } else if (amount <= 0) {
        error = context.t('Enter the amount');
      } else if (e.walletId == null) {
        error = context.t('Choose a wallet');
      } else if (e.category == null) {
        error = context.t('Choose a category');
      } else if (e.category == 'Other' && e.reason.text.trim().isEmpty) {
        error = context.t('Write the reason for this expense');
      }
      if (error != null) {
        setState(() => _error = many ? '${context.t('exp_item')} ${i + 1}: $error' : error);
        return;
      }
    }

    final expenses = _entries.map((e) {
      final amount = double.parse(e.amount.text);
      final wallet = wallets.firstWhere((w) => w.id == e.walletId);
      // Paying a monthly bill is an 'obligation' expense (kept out of the daily limit); spending from a budget keeps its type.
      final linked = _selectedType == 'loan' ? null : provider.obligations.where((o) => o.id == e.obligationId).firstOrNull;
      final type = linked != null && !linked.isBudget ? 'obligation' : _selectedType;
      return (
        currency: e.currency,
        expense: Expense(
          description: e.desc.text,
          amount: amount,
          originalAmount: amount,
          originalCurrency: e.currency,
          walletId: e.walletId!,
          walletName: wallet.name,
          category: e.category!,
          timestamp: DateTime.now(),
          type: type,
          note: e.category == 'Other' ? e.reason.text.trim() : null,
          obligationId: linked?.id,
        ),
      );
    }).toList();

    final loanTo = _selectedType == 'loan' ? _loanToPersonController.text : null;
    final failedAt = context.t('exp_failed_at');
    UIHelper.runProcessingAction(
      context,
      action: () async {
        for (var i = 0; i < expenses.length; i++) {
          try {
            await provider.addExpense(expenses[i].expense, currency: expenses[i].currency, loanToPerson: loanTo);
          } catch (e) {
            // Earlier entries are already saved; say which one stopped (usually not enough balance).
            return expenses.length == 1 ? 'error_low_balance' : failedAt.replaceAll('{0}', '${i + 1}').replaceAll('{1}', '$i');
          }
        }
        return null;
      },
      successKey: 'Success',
    );
  }

  Widget _buildTypeOption(String type, IconData icon, String label) {
    final isSelected = _selectedType == type;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedType = type),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? kPrimaryColor : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            children: [
              Icon(icon, size: 20, color: isSelected ? Colors.black : kSubtextColor),
              const SizedBox(height: 4),
              Text(context.t(label), style: TextStyle(fontSize: 10, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal, color: isSelected ? Colors.black : kSubtextColor)),
            ],
          ),
        ),
      ),
    );
  }
}
