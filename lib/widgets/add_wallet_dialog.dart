import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import '../widgets/shaking_widget.dart';
import '../services/exchange_sync_service.dart';
import '../models/models.dart';
import '../providers/budget_provider.dart';
import '../providers/language_provider.dart';
import '../theme.dart';
import '../utils/ui_helper.dart';
import '../utils/secure_storage.dart';
import '../utils/logo_helper.dart';

class PredefinedAsset {
  final String name;
  final String type;
  final Color color;
  final IconData icon;
  final String? logoUrl;
  PredefinedAsset(this.name, this.type, this.color, this.icon, {this.logoUrl});
}

final List<PredefinedAsset> _egyptAssets = [
  PredefinedAsset('CIB', 'Bank', Colors.blue, Icons.account_balance),
  PredefinedAsset('QNB', 'Bank', Colors.indigo, Icons.account_balance),
  PredefinedAsset('National Bank of Egypt (NBE)', 'Bank', Colors.green, Icons.account_balance),
  PredefinedAsset('Banque Misr', 'Bank', Colors.red, Icons.account_balance),
  PredefinedAsset('Alex Bank', 'Bank', Colors.teal, Icons.account_balance),
  PredefinedAsset('Banque du Caire', 'Bank', Colors.green, Icons.account_balance),
  PredefinedAsset('AAIB', 'Bank', Colors.indigo, Icons.account_balance),
  PredefinedAsset('HSBC', 'Bank', Colors.red, Icons.account_balance),
  PredefinedAsset('Faisal Islamic Bank', 'Bank', Colors.green, Icons.account_balance),
  PredefinedAsset('Vodafone Cash', 'Digital Wallet', Colors.redAccent, Icons.phone_android),
  PredefinedAsset('Orange Cash', 'Digital Wallet', Colors.orange, Icons.phone_android),
  PredefinedAsset('e& Cash', 'Digital Wallet', Colors.red, Icons.phone_android),
  PredefinedAsset('WE Pay', 'Digital Wallet', Colors.deepPurple, Icons.phone_android),
  PredefinedAsset('InstaPay', 'Digital Wallet', Colors.deepPurple, Icons.send_to_mobile),
  PredefinedAsset('Telda', 'Digital Wallet', Colors.yellow.shade700, Icons.credit_card),
  PredefinedAsset('Fawry', 'Digital Wallet', Colors.lightBlue, Icons.point_of_sale),
  PredefinedAsset('valU', 'Digital Wallet', Colors.teal, Icons.credit_card),
  PredefinedAsset('PayPal', 'Digital Wallet', Colors.blue, Icons.public),
  PredefinedAsset('Payoneer', 'Digital Wallet', Colors.deepOrange, Icons.public),
  PredefinedAsset('Binance', 'Crypto Platform', Colors.orange, Icons.currency_bitcoin),
  PredefinedAsset('Bybit', 'Crypto Platform', Colors.amber, Icons.currency_bitcoin),
  PredefinedAsset('OKX', 'Crypto Platform', Colors.grey, Icons.currency_bitcoin),
  PredefinedAsset('نقدي', 'Cash', Colors.greenAccent, Icons.payments),
];

class AddWalletDialog extends StatefulWidget {
  final Wallet? existingWallet; // if edit
  const AddWalletDialog({super.key, this.existingWallet});

  @override
  State<AddWalletDialog> createState() => _AddWalletDialogState();
}

class _AddWalletDialogState extends State<AddWalletDialog> {
  final _searchCtrl = TextEditingController();
  final _balanceCtrl = TextEditingController();
  final _accountCtrl = TextEditingController();
  final _noteCtrl   = TextEditingController();
  final _apiKeyCtrl = TextEditingController();
  final _secretKeyCtrl = TextEditingController();
  
  String _selectedCategory = 'All';
  String _selectedCurrency = 'EGP';
  bool _enableApiSync = false;
  bool _obscureApiKeys = true;
  bool _isLoadingVerified = false;
  int _balanceShake = 0;
  int _searchShake = 0;
  int _apiKeysShake = 0;
  bool _balanceErr = false;
  bool _searchErr = false;
  bool _apiErr = false;
  PredefinedAsset? _selectedAsset;

  // Multi-account handling
  bool _isCreatingNew = true;
  Wallet? _topUpTarget;
  String _selectedCryptoAsset = 'USDT';
  bool _isResetMode = false; // "Add Funds" vs "Sync/Set Balance"

  @override
  void initState() {
    super.initState();
    if (widget.existingWallet != null) {
      _searchCtrl.text = widget.existingWallet!.name;
      _balanceCtrl.text = widget.existingWallet!.balance.toString();
      _accountCtrl.text = widget.existingWallet!.accountNumber ?? '';
      _selectedCurrency = widget.existingWallet!.currency;
      _enableApiSync = widget.existingWallet!.isSynced;
      
      if (_enableApiSync) {
        _apiKeyCtrl.text = EncryptionUtils.decrypt(widget.existingWallet!.encryptedApiKey ?? '');
        _secretKeyCtrl.text = EncryptionUtils.decrypt(widget.existingWallet!.encryptedSecretKey ?? '');
      }
      
      try {
        _selectedAsset = _egyptAssets.firstWhere((a) => a.name == widget.existingWallet!.name);
      } catch (e) {
        _selectedAsset = PredefinedAsset(widget.existingWallet!.name, widget.existingWallet!.assetType, kPrimaryColor, Icons.account_balance);
      }
    }
  }

  void _submit() async {
    // RESET ERRORS
    setState(() {
      _searchErr = _searchCtrl.text.isEmpty;
      _balanceErr = !_enableApiSync && _balanceCtrl.text.isEmpty;
      _apiErr = _enableApiSync && (_apiKeyCtrl.text.isEmpty || _secretKeyCtrl.text.isEmpty);
    });

    if (_searchErr) setState(() => _searchShake++);
    if (_balanceErr) setState(() => _balanceShake++);
    if (_apiErr) setState(() => _apiKeysShake++);

    if (_searchErr || _balanceErr || _apiErr) {
       UIHelper.showSimplePopup(context, isSuccess: false, messageKey: 'error_validation');
       return;
    }

    final budgetProvider = Provider.of<BudgetProvider>(context, listen: false);
    final finalType = _selectedAsset?.type ?? 'Other';
    final amt = double.tryParse(_balanceCtrl.text) ?? 0.0;
    final note = _noteCtrl.text.isNotEmpty ? _noteCtrl.text : 'Unknown/غير معروف';

    UIHelper.runProcessingAction(
      context, 
      action: () async {
        if (_enableApiSync) {
          // Extra delay for API verification as requested before
          await Future.delayed(const Duration(seconds: 1)); 
        }

        if (!_isCreatingNew && _topUpTarget != null) {
          budgetProvider.updateWalletWithNote(
            _topUpTarget!,
            note: note,
            addedAmount: amt,
            assetSymbol: _selectedCurrency != 'EGP' ? _selectedCurrency : null,
            isReset: _isResetMode,
          );
        } else {
          final wallet = Wallet(
            id: widget.existingWallet?.id,
            name: _selectedAsset?.name ?? _searchCtrl.text,
            icon: 'account_balance',
            assetType: finalType,
            balance: amt,
            currency: _selectedCurrency,
            accountNumber: _accountCtrl.text.isNotEmpty ? _accountCtrl.text : null,
            isSynced: _enableApiSync,
            lastSynced: _enableApiSync ? (widget.existingWallet?.lastSynced ?? DateTime.now()) : null,
            encryptedApiKey: _enableApiSync ? EncryptionUtils.encrypt(_apiKeyCtrl.text.trim()) : null,
            encryptedSecretKey: _enableApiSync ? EncryptionUtils.encrypt(_secretKeyCtrl.text.trim()) : null,
            multiAssets: (amt > 0 && _selectedCurrency != 'EGP') ? {_selectedCurrency: amt} : widget.existingWallet?.multiAssets,
            logoUrl: _selectedAsset?.logoUrl,
          );

          if (widget.existingWallet == null) {
            budgetProvider.addWallet(wallet, note: note);
          } else {
            budgetProvider.updateWallet(wallet);
          }
        }
        return null; // No custom error key
      }, 
      successKey: (!_isCreatingNew && _topUpTarget != null) 
        ? 'Wallet Updated' 
        : (widget.existingWallet == null ? 'Wallet Added' : 'Wallet Updated')
    );
  }

  @override
  Widget build(BuildContext context) {
    List<PredefinedAsset> options = _egyptAssets.where((a) {
      if (_selectedCategory != 'All' && a.type != _selectedCategory) return false;
      final q = _searchCtrl.text.toLowerCase();
      if (q.isNotEmpty && !a.name.toLowerCase().contains(q) && !context.t(a.name).toLowerCase().contains(q)) return false;
      return true;
    }).toList();

    // Find any existing accounts for the selected bank/asset
    List<Wallet> existingMatches = [];
    if (_selectedAsset != null && widget.existingWallet == null) {
       final budgetProvider = Provider.of<BudgetProvider>(context, listen: false);
       existingMatches = budgetProvider.wallets.where((w) => w.name == _selectedAsset!.name).toList();
    }

    final bool isCash = _selectedAsset?.type == 'Cash';

    return AlertDialog(
      backgroundColor: kSurfaceColor,
      title: Text(widget.existingWallet == null ? context.t('Add New Asset') : context.t('Edit Asset')),
      content: SizedBox(
        width: 400, 
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_selectedAsset == null && widget.existingWallet == null) ...[
                DropdownButton<String>(
                  value: _selectedCategory,
                  dropdownColor: kBgColor,
                  isExpanded: true,
                  style: const TextStyle(color: Colors.white),
                  items: ['All', 'Bank', 'Digital Wallet', 'Crypto Platform', 'Cash'].map((c) => DropdownMenuItem(value: c, child: Text(context.t(c)))).toList(),
                  onChanged: (val) {
                    setState(() { _selectedCategory = val!; });
                  },
                ),
                const SizedBox(height: 10),
              ],
              
              ShakingWidget(
                shakeCount: _searchShake,
                child: TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    labelText: context.t('Search / Enter Custom Name'), 
                    hintText: 'e.g. CIB, Vodafone Cash',
                    enabledBorder: _searchErr ? OutlineInputBorder(borderSide: const BorderSide(color: Colors.redAccent), borderRadius: BorderRadius.circular(12)) : null,
                  ),
                  onChanged: (v) {
                    setState((){ 
                      _selectedAsset = null; _searchErr = false;
                      if (v.toLowerCase().contains('binance') || v.toLowerCase().contains('bybit') || v.toLowerCase().contains('crypto')) {
                        _selectedCurrency = 'USDT';
                      }
                    });
                  },
                ),
              ),
              
              if (options.isNotEmpty && _selectedAsset == null)
                Container(
                  constraints: const BoxConstraints(maxHeight: 280),
                  margin: const EdgeInsets.only(top: 8),
                  color: Colors.black12,
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: options.length,
                    itemBuilder: (ctx, i) => ListTile(
                      leading: LogoHelper.brandLogo(
                        name: options[i].name,
                        fallbackIcon: options[i].icon,
                        assetType: options[i].type,
                        size: 36,
                      ),
                      title: Text(context.t(options[i].name), style: const TextStyle(fontSize: 14)),
                      subtitle: Text(context.t(options[i].type), style: const TextStyle(fontSize: 12, color: kSubtextColor)),
                      onTap: () {
                        setState(() {
                          _selectedAsset = options[i];
                          _searchCtrl.text = options[i].name;

                          // Auto-select currency for Crypto
                          if (options[i].type == 'Crypto Platform' || options[i].name.toLowerCase().contains('binance') || options[i].name.toLowerCase().contains('bybit')) {
                            _selectedCurrency = 'USDT';
                          } else {
                            _selectedCurrency = 'EGP';
                          }

                          // Cash Auto-Merge Logic 
                          if (options[i].type == 'Cash') {
                              final existingCash = Provider.of<BudgetProvider>(context, listen: false).wallets.where((w) => w.assetType == 'Cash').toList();
                              if (existingCash.isNotEmpty) {
                                  _isCreatingNew = false;
                                  _topUpTarget = existingCash.first;
                              } else {
                                  _isCreatingNew = true;
                              }
                          }

                        });
                      },
                    )
                  ),
                ),
                
              if (_selectedAsset != null && existingMatches.isNotEmpty && widget.existingWallet == null && !isCash) ...[
                const SizedBox(height: 20),
                Text(context.t('You already have accounts here:'), style: const TextStyle(color: kPrimaryColor, fontWeight: FontWeight.bold)),
                ...existingMatches.map((w) => RadioListTile<Wallet>(
                  title: Text('${context.t("Top up Existing")} ${w.accountNumber ?? w.name}', style: const TextStyle(fontSize: 14)),
                  subtitle: Text(
                    w.multiAssets != null && w.multiAssets!.isNotEmpty 
                      ? w.multiAssets!.entries.map((e) => '${e.value} ${e.key}').join(', ') 
                      : '${context.t("Current Balance")} ${w.balance} ${w.currency}', 
                    style: const TextStyle(fontSize: 12, color: kSubtextColor)
                  ),
                  value: w,
                  groupValue: _isCreatingNew ? null : _topUpTarget,
                  activeColor: kPrimaryColor,
                  onChanged: (val) {
                    setState(() {
                      _isCreatingNew = false;
                      _topUpTarget = val;
                    });
                  },
                )),
                RadioListTile<bool>(
                  title: Text(context.t('Create a New Sub-Account'), style: const TextStyle(fontSize: 14)),
                  value: true,
                  groupValue: _isCreatingNew,
                  activeColor: kPrimaryColor,
                  onChanged: (val) {
                    setState(() {
                      _isCreatingNew = true;
                      _topUpTarget = null;
                    });
                  },
                ),
              ],
              
              const SizedBox(height: 10),

              if (!_isCreatingNew && _topUpTarget != null) ...[
                // Operation Type
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8.0),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => setState(() => _isResetMode = false),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: !_isResetMode ? kPrimaryColor.withOpacity(0.1) : null,
                            side: BorderSide(color: !_isResetMode ? kPrimaryColor : kSubtextColor),
                          ),
                          child: Text(context.t('Add Funds'), style: TextStyle(color: !_isResetMode ? kPrimaryColor : kSubtextColor)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => setState(() => _isResetMode = true),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: _isResetMode ? kPrimaryColor.withOpacity(0.1) : null,
                            side: BorderSide(color: _isResetMode ? kPrimaryColor : kSubtextColor),
                          ),
                          child: Text(context.t('Sync/Set Balance'), style: TextStyle(color: _isResetMode ? kPrimaryColor : kSubtextColor)),
                        ),
                      ),
                    ],
                  ),
                ),
                
                // Asset Selection for Top-up
                if (_topUpTarget!.multiAssets != null || _topUpTarget!.assetType == 'Crypto Platform')
                  DropdownButtonFormField<String>(
                    value: ['EGP', 'USD', 'SAR', 'USDT', 'BTC'].contains(_selectedCurrency) ? _selectedCurrency : 'EGP',
                    decoration: InputDecoration(labelText: context.t('Which currency are you adding?')),
                    items: ['EGP', 'USD', 'SAR', 'USDT', 'BTC'].map((k) => DropdownMenuItem(value: k, child: Text(k))).toList(),
                    onChanged: (v) {
                       setState(() {
                         _selectedCurrency = v!;
                       });
                    },
                  ),
                const SizedBox(height: 10),
              ],
              
              if (_isCreatingNew && !isCash)
                TextField(
                  controller: _accountCtrl, 
                  decoration: InputDecoration(labelText: context.t('Phone No. / Account Identifier (Optional)'), hintText: 'e.g. 010..., or ...1234'), 
                ),
                
              const SizedBox(height: 10),
              if (!_enableApiSync)
                ShakingWidget(
                  shakeCount: _balanceShake,
                  child: TextField(
                    controller: _balanceCtrl, 
                    decoration: InputDecoration(
                      labelText: !_isCreatingNew 
                        ? ( _selectedCurrency == 'EGP' ? context.t('Amount to Add (EGP)') : context.t('Refresh') )
                        : ( _selectedCurrency == 'EGP' ? context.t('Initial Balance (EGP)') : context.t('Initial Balance') ),
                      prefixIcon: const Icon(Icons.monetization_on_outlined, size: 20),
                      enabledBorder: _balanceErr ? OutlineInputBorder(borderSide: const BorderSide(color: Colors.redAccent), borderRadius: BorderRadius.circular(12)) : null,
                    ),
                    style: GoogleFonts.cairo(fontWeight: FontWeight.bold, fontSize: 18),
                    keyboardType: TextInputType.number
                  ),
                ),
              DropdownButtonFormField<String>(
                value: _selectedCurrency,
                decoration: InputDecoration(labelText: context.t('Currency'), prefixIcon: const Icon(Icons.currency_exchange)),
                items: ['EGP', 'USD', 'SAR', 'USDT', 'BTC'].map((c) => DropdownMenuItem(value: c, child: Text(context.t(c)))).toList(),
                onChanged: (v) {
                   setState(() {
                     _selectedCurrency = v!;
                   });
                },
              ),

              // Removed redundant crypto asset selection as it's merged into currency

              const SizedBox(height: 16),
              TextField(
                controller: _noteCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: context.t('Reason / Note (Optional)'),
                  prefixIcon: const Icon(Icons.notes, size: 20),
                  hintText: context.t('e.g. for rent, school fees...'),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),

              if (_selectedAsset?.type == 'Crypto Platform' || _selectedCategory == 'Crypto Platform') ...[
                const SizedBox(height: 20),
                SwitchListTile(
                  title: Text(context.t('Enable API Sync'), style: const TextStyle(fontSize: 14)),
                  value: _enableApiSync,
                  onChanged: (v) => setState(() => _enableApiSync = v),
                  activeColor: kPrimaryColor,
                ),
                if (_enableApiSync) ...[
                  const SizedBox(height: 10),
                  ShakingWidget(
                    shakeCount: _apiKeysShake,
                    child: Column(
                      children: [
                        TextField(
                          controller: _apiKeyCtrl,
                          decoration: InputDecoration(
                            labelText: context.t('API Key'),
                            enabledBorder: _apiErr ? const OutlineInputBorder(borderSide: BorderSide(color: Colors.redAccent)) : null,
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscureApiKeys ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                                color: kSubtextColor,
                                size: 20,
                              ),
                              onPressed: () => setState(() => _obscureApiKeys = !_obscureApiKeys),
                            ),
                          ),
                          obscureText: _obscureApiKeys,
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _secretKeyCtrl,
                          decoration: InputDecoration(
                            labelText: context.t('Secret Key'),
                            enabledBorder: _apiErr ? const OutlineInputBorder(borderSide: BorderSide(color: Colors.redAccent)) : null,
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscureApiKeys ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                                color: kSubtextColor,
                                size: 20,
                              ),
                              onPressed: () => setState(() => _obscureApiKeys = !_obscureApiKeys),
                            ),
                          ),
                          obscureText: _obscureApiKeys,
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (_selectedAsset != null && widget.existingWallet == null)
           TextButton(
             onPressed: () => setState(() { _selectedAsset = null; _searchCtrl.clear(); }), 
             child: Text(context.t('Change Bank'), style: const TextStyle(color: Colors.blueAccent))
           ),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Cancel'), style: const TextStyle(color: Colors.white))),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor, foregroundColor: Colors.black),
          onPressed: _isLoadingVerified ? null : _submit,
          child: _isLoadingVerified 
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.black, strokeWidth: 2))
            : Text(widget.existingWallet == null ? (!_isCreatingNew ? context.t('Top Up') : context.t('Add Asset')) : context.t('Save')),
        )
      ],
    );
  }
}
