import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/budget_provider.dart';
import '../providers/language_provider.dart';
import '../theme.dart';
import '../utils/ui_helper.dart';
import '../utils/wallet_transfer.dart';

/// Move money between two of the user's own wallets or cards, across currencies,
/// with the InstaPay / Vodafone Cash fee added automatically.
class TransferDialog extends StatefulWidget {
  final Wallet? from;
  const TransferDialog({super.key, this.from});

  @override
  State<TransferDialog> createState() => _TransferDialogState();
}

class _TransferDialogState extends State<TransferDialog> {
  final _amount = TextEditingController();
  final _received = TextEditingController();
  final _note = TextEditingController();
  String? _fromId;
  String? _toId;
  String _fromCur = 'EGP';
  String _toCur = 'EGP';
  bool _receivedEdited = false;
  bool _chargeFee = true;

  @override
  void initState() {
    super.initState();
    _fromId = widget.from?.id;
    if (widget.from != null) _fromCur = _defaultSendCurrency(widget.from!);
  }

  @override
  void dispose() {
    _amount.dispose();
    _received.dispose();
    _note.dispose();
    super.dispose();
  }

  String _defaultSendCurrency(Wallet w) {
    final held = WalletAssets.holdings(w);
    return held.containsKey('EGP') ? 'EGP' : (held.keys.isEmpty ? w.currency.toUpperCase() : held.keys.first);
  }

  Wallet? _find(List<Wallet> wallets, String? id) {
    for (final w in wallets) {
      if (w.id == id) return w;
    }
    return null;
  }

  double get _amountValue => double.tryParse(_amount.text.trim()) ?? 0;

  /// Keeps the "received" field in step with the amount until the user types their own value.
  void _syncReceived(BudgetProvider p) {
    if (_receivedEdited) return;
    final converted = p.convertCurrency(_amountValue, _fromCur, _toCur);
    final sameDollar = {'USD', 'USDT'}.containsAll({_fromCur, _toCur});
    final value = sameDollar ? _amountValue : converted;
    _received.text = value <= 0 ? '' : _fmt(value, _toCur);
  }

  static String _fmt(double v, String cur) {
    final digits = cur == 'BTC' ? 8 : 2;
    var s = v.toStringAsFixed(digits);
    if (s.contains('.')) s = s.replaceFirst(RegExp(r'\.?0+$'), '');
    return s;
  }

  @override
  Widget build(BuildContext context) {
    final p = Provider.of<BudgetProvider>(context);
    final wallets = p.wallets.where((w) => w.id != null).toList();
    final from = _find(wallets, _fromId);
    final to = _find(wallets, _toId);
    final fromHeld = from == null ? const <String, double>{} : WalletAssets.holdings(from);
    final toCurrencies = to == null ? <String>[] : {...WalletAssets.holdings(to).keys, WalletAssets.incomingCurrency(to, _fromCur)}.toList();
    final crossCurrency = to != null && _toCur != _fromCur;
    final feeProvider = from == null ? null : TransferFees.provider(from);
    final fee = (from != null && _fromCur == 'EGP' && _chargeFee) ? TransferFees.feeFor(from, _amountValue) : 0.0;
    final available = fromHeld[_fromCur] ?? 0;
    final total = _amountValue + fee;

    return AlertDialog(
      backgroundColor: kSurfaceColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: kPrimaryColor, width: 0.5)),
      title: Row(
        children: [
          const Icon(Icons.swap_horiz_rounded, color: kPrimaryColor),
          const SizedBox(width: 10),
          Text(context.t('Transfer Between Wallets'), style: const TextStyle(fontWeight: FontWeight.bold, color: kPrimaryColor, fontSize: 18)),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _walletPicker(
                label: context.t('From wallet'),
                icon: Icons.north_east_rounded,
                wallets: wallets,
                value: _fromId,
                onChanged: (id) => setState(() {
                  _fromId = id;
                  if (_toId == id) _toId = null;
                  _fromCur = _defaultSendCurrency(_find(wallets, id)!);
                  final t = _find(wallets, _toId);
                  if (t != null) _toCur = WalletAssets.incomingCurrency(t, _fromCur);
                  _syncReceived(p);
                }),
              ),
              if (fromHeld.length > 1) ...[
                const SizedBox(height: 8),
                _currencyChips(fromHeld.keys.toList(), _fromCur, (c) => setState(() {
                  _fromCur = c;
                  if (to != null) _toCur = WalletAssets.incomingCurrency(to, c);
                  _syncReceived(p);
                })),
              ],
              const SizedBox(height: 14),
              _walletPicker(
                label: context.t('To wallet'),
                icon: Icons.south_west_rounded,
                wallets: wallets.where((w) => w.id != _fromId).toList(),
                value: _toId,
                onChanged: (id) => setState(() {
                  _toId = id;
                  _toCur = WalletAssets.incomingCurrency(_find(wallets, id)!, _fromCur);
                  _syncReceived(p);
                }),
              ),
              if (toCurrencies.length > 1) ...[
                const SizedBox(height: 8),
                _currencyChips(toCurrencies, _toCur, (c) => setState(() {
                  _toCur = c;
                  _syncReceived(p);
                })),
              ],
              const SizedBox(height: 18),
              TextField(
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
                decoration: UIHelper.inputDecoration('${context.t('Amount sent')} ($_fromCur)', Icons.payments_outlined),
                onChanged: (_) => setState(() => _syncReceived(p)),
              ),
              if (crossCurrency) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _received,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
                  decoration: UIHelper.inputDecoration('${context.t('Amount received')} ($_toCur)', Icons.call_received_rounded),
                  onChanged: (_) => setState(() => _receivedEdited = true),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 6, right: 4, left: 4),
                  child: Text(context.t('received_hint'), style: const TextStyle(color: kSubtextColor, fontSize: 11.5)),
                ),
              ],
              if (feeProvider != null && _fromCur == 'EGP') ...[
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  activeColor: kPrimaryColor,
                  value: _chargeFee,
                  onChanged: (v) => setState(() => _chargeFee = v),
                  title: Text('${context.t('Transfer fee')} $feeProvider', style: const TextStyle(color: Colors.white, fontSize: 14)),
                  subtitle: Text(_chargeFee ? '${_fmt(fee, 'EGP')} ${context.t('EGP_SMALL')}' : context.t('No fee'),
                      style: const TextStyle(color: kSubtextColor, fontSize: 12)),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _note,
                style: const TextStyle(color: Colors.white),
                decoration: UIHelper.inputDecoration(context.t('Note (optional)'), Icons.notes_rounded),
              ),
              if (from != null && _amountValue > 0) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: (total > available ? Colors.redAccent : kPrimaryColor).withOpacity(0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    total > available
                        ? context.t('transfer_low_balance').replaceAll('{0}', '${_fmt(available, _fromCur)} $_fromCur')
                        : context.t('transfer_summary')
                            .replaceAll('{0}', '${_fmt(total, _fromCur)} $_fromCur')
                            .replaceAll('{1}', from.name)
                            .replaceAll('{2}', '${_fmt(available - total, _fromCur)} $_fromCur'),
                    style: TextStyle(color: total > available ? Colors.redAccent : kTextColor, fontSize: 13, height: 1.5),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Cancel'), style: const TextStyle(color: kSubtextColor))),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor, foregroundColor: Colors.black),
          icon: const Icon(Icons.swap_horiz_rounded, size: 18),
          label: Text(context.t('Transfer'), style: const TextStyle(fontWeight: FontWeight.bold)),
          onPressed: () {
            final received = crossCurrency ? (double.tryParse(_received.text.trim()) ?? 0) : _amountValue;
            String? error;
            if (from == null || to == null) {
              error = context.t('transfer_pick_wallets');
            } else if (_amountValue <= 0 || received <= 0) {
              error = context.t('transfer_invalid_amount');
            } else if (total > available + 1e-9) {
              error = context.t('error_low_balance');
            }
            if (error != null) {
              UIHelper.showSimplePopup(context, isSuccess: false, message: error);
              return;
            }
            UIHelper.runProcessingAction(
              context,
              action: () => p.transferBetweenWallets(
                from: from!,
                fromCurrency: _fromCur,
                amount: _amountValue,
                to: to!,
                toCurrency: _toCur,
                received: received,
                fee: fee,
                note: _note.text,
              ),
              successKey: 'transfer_success',
            );
          },
        ),
      ],
    );
  }

  Widget _walletPicker({
    required String label,
    required IconData icon,
    required List<Wallet> wallets,
    required String? value,
    required ValueChanged<String> onChanged,
  }) {
    return DropdownButtonFormField<String>(
      value: wallets.any((w) => w.id == value) ? value : null,
      isExpanded: true,
      dropdownColor: kSurfaceColor,
      decoration: UIHelper.inputDecoration(label, icon),
      items: wallets
          .map((w) => DropdownMenuItem(
                value: w.id,
                child: Text(
                  '${w.name}  ·  ${WalletAssets.holdings(w).entries.map((e) => '${_fmt(e.value, e.key)} ${e.key}').join(' / ')}',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                ),
              ))
          .toList(),
      onChanged: (id) {
        if (id != null) onChanged(id);
      },
    );
  }

  Widget _currencyChips(List<String> currencies, String selected, ValueChanged<String> onSelect) {
    return Wrap(
      spacing: 8,
      children: currencies
          .map((c) => ChoiceChip(
                label: Text(c),
                selected: c == selected,
                onSelected: (_) => onSelect(c),
                selectedColor: kPrimaryColor.withOpacity(0.25),
                backgroundColor: Colors.white.withOpacity(0.05),
                labelStyle: TextStyle(color: c == selected ? kPrimaryColor : Colors.white70, fontWeight: FontWeight.w700, fontSize: 12),
                side: BorderSide(color: c == selected ? kPrimaryColor : Colors.white12),
              ))
          .toList(),
    );
  }
}
