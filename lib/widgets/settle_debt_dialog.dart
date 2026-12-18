import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/budget_provider.dart';
import '../providers/language_provider.dart';
import '../theme.dart';
import '../utils/ui_helper.dart';
import '../utils/logo_helper.dart';
import 'transaction_loading_dialog.dart';

class SettleDebtDialog extends StatelessWidget {
  final List<Debt> debts;
  final bool isReceivable;

  const SettleDebtDialog({
    super.key,
    required this.debts,
    required this.isReceivable,
  });

  static Future<void> show(BuildContext context, {required List<Debt> debts, required bool isReceivable}) async {
    return showDialog(
      context: context,
      builder: (_) => SettleDebtDialog(debts: debts, isReceivable: isReceivable),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<BudgetProvider>(context);
    final totalAmount = debts.fold(0.0, (sum, d) => sum + d.amount);
    final wallets = provider.wallets;

    return AlertDialog(
      backgroundColor: kSurfaceColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Column(
        children: [
          Icon(
            isReceivable ? Icons.download_done_rounded : Icons.upload_file_rounded,
            color: isReceivable ? kPrimaryColor : Colors.orangeAccent,
            size: 48,
          ),
          const SizedBox(height: 16),
          Text(
            isReceivable ? context.t('Settle Money Coming In') : context.t('Settle Money Going Out'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
          ),
        ],
      ),
      content: SizedBox(
        width: 450,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Summary Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.05),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(context.t('Total Amount'), style: const TextStyle(color: kSubtextColor, fontSize: 12)),
                      Text('${totalAmount.toStringAsFixed(2)} EGP', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: isReceivable ? kPrimaryColor : Colors.orangeAccent)),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(context.t('Records'), style: const TextStyle(color: kSubtextColor, fontSize: 12)),
                      Text('${debts.length}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Text(
              isReceivable 
                ? context.t('Where should this be deposited?') 
                : context.t('Which account did you pay from?'),
              style: const TextStyle(fontWeight: FontWeight.bold, color: kSubtextColor),
            ),
            const SizedBox(height: 16),
            
            if (wallets.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Text(context.t('No wallets added yet.'), style: const TextStyle(color: Colors.redAccent)),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 300),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: wallets.length,
                  itemBuilder: (context, index) {
                    final wallet = wallets[index];
                    return _WalletTile(
                      wallet: wallet,
                      isReceivable: isReceivable,
                      onTap: () => _handleSettle(context, provider, wallet),
                    );
                  },
                ),
              ),
            
            const SizedBox(height: 12),
            // Default "Cash/Physical" option
            _WalletTile(
              wallet: Wallet(name: 'نقدي', icon: 'money', balance: 0, currency: 'EGP', assetType: 'Cash'),
              isReceivable: isReceivable,
              onTap: () => _handleSettle(context, provider, null),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.t('Cancel'), style: const TextStyle(color: Colors.white70)),
        ),
      ],
    );
  }

  Future<void> _handleSettle(BuildContext context, BudgetProvider provider, Wallet? wallet) async {
    final totalAmount = debts.fold(0.0, (sum, d) => sum + d.amount);
    
    final result = await TransactionLoadingDialog.show<String>(
      context,
      provider.repayMultipleDebts(debts, targetWalletId: wallet?.id, isReceivable: isReceivable),
      subMessage: '${context.t('Settling')} ${debts.length} ${context.t('records')} (${totalAmount.toStringAsFixed(2)} EGP) → ${wallet?.name ?? 'نقدي'}',
    );

    if (context.mounted) {
      if (result == null) {
        Navigator.pop(context); // Close settlement dialog
        UIHelper.showSimplePopup(context, isSuccess: true, messageKey: 'Settled Successfully');
      } else {
        UIHelper.showSimplePopup(context, isSuccess: false, messageKey: result);
      }
    }
  }
}

class _WalletTile extends StatelessWidget {
  final Wallet wallet;
  final bool isReceivable;
  final VoidCallback onTap;

  const _WalletTile({required this.wallet, required this.isReceivable, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isCrypto = wallet.assetType == 'Crypto Platform';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      child: ListTile(
        onTap: onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        leading: LogoHelper.brandLogo(
          name: wallet.name,
          fallbackIcon: isCrypto ? Icons.currency_bitcoin : Icons.account_balance_wallet,
          assetType: wallet.assetType,
          customUrl: wallet.logoUrl,
          size: 36,
        ),
        title: Text(wallet.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        subtitle: wallet.id == null 
          ? null 
          : Text('${wallet.balance.toStringAsFixed(2)} ${wallet.currency}', style: const TextStyle(fontSize: 12, color: kSubtextColor)),
        trailing: const Icon(Icons.chevron_right, color: Colors.white24, size: 18),
      ),
    );
  }
}
