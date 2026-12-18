import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/models.dart';
import '../providers/budget_provider.dart';
import '../providers/language_provider.dart';
import '../theme.dart';
import '../utils/date_helper.dart';
import '../widgets/animated_widgets.dart';
import '../utils/ui_helper.dart';
import '../utils/logo_helper.dart';

class WalletDetailsScreen extends StatelessWidget {
  final Wallet wallet;

  const WalletDetailsScreen({super.key, required this.wallet});

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<BudgetProvider>(context);
    // Re-resolve from the provider so edits/top-ups show without reopening the screen.
    final wallet = provider.wallets.firstWhere((w) => w.id != null && w.id == this.wallet.id, orElse: () => this.wallet);
    final walletTransactions = provider.transactions.where((t) => t.walletSource == wallet.name).toList();
    walletTransactions.sort((a, b) => b.timestamp.compareTo(a.timestamp));

    double egpValue = provider.getWalletEgpValue(wallet);
    double usdValue = egpValue / (provider.rates['USD_EGP'] ?? 55.3);

    return Scaffold(
      backgroundColor: kBgColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(context.t(wallet.name), style: GoogleFonts.manrope(fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: Column(
        children: [
          // Header Card with entrance animation
          AnimatedEntry(
           duration: const Duration(milliseconds: 500),
           child: Container(
            margin: const EdgeInsets.all(24),
            padding: const EdgeInsets.all(32),
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [kSurfaceColor, kSurfaceColor.withOpacity(0.8)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: kPrimaryColor.withOpacity(0.2)),
            ),
            child: Column(
              children: [
                LogoHelper.brandLogo(
                  name: wallet.name,
                  assetType: wallet.assetType,
                  customUrl: wallet.logoUrl,
                  size: 64,
                ),
                const SizedBox(height: 20),
                
                // --- All Assets Breakdown ---
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 24,
                  runSpacing: 16,
                  children: [
                    // For Crypto Platforms, we ONLY show multiAssets
                    if (wallet.assetType == 'Crypto Platform') ...[
                      if (wallet.multiAssets != null)
                        ...wallet.multiAssets!.entries.map((e) => _buildAssetItem(e.key, e.value, provider)),
                    ] else ...[
                      // For other wallets, show base balance only if NOT in multiAssets
                      if (wallet.balance > 0 && !(wallet.multiAssets?.containsKey(wallet.currency.toUpperCase()) ?? false))
                        _buildAssetItem(wallet.currency, wallet.balance, provider),
                      
                      // Plus all other multi-assets
                      if (wallet.multiAssets != null)
                        ...wallet.multiAssets!.entries.map((e) => _buildAssetItem(e.key, e.value, provider)),
                    ],
                    
                    // Fallback if everything is 0
                    if (wallet.balance == 0 && (wallet.multiAssets?.isEmpty ?? true))
                       _buildAssetItem(wallet.currency, 0, provider),
                  ],
                ),

                const Divider(height: 40, color: Colors.white10, thickness: 1),
                
                // --- Totals ---
                Column(
                  children: [
                    PrivacyValue(
                      id: 'wallet_total_usd_${wallet.id}',
                      value: provider.formatValue(usdValue, sourceCurrency: 'USD', forceUsd: true),
                      style: GoogleFonts.manrope(fontSize: 32, fontWeight: FontWeight.w900, color: Colors.blueAccent),
                      alignment: MainAxisAlignment.center,
                    ),
                    const SizedBox(height: 8),
                    PrivacyValue(
                      id: 'wallet_total_egp_${wallet.id}',
                      value: '≈ ${provider.formatValue(egpValue, sourceCurrency: 'EGP', forceEgp: true)}',
                      style: GoogleFonts.cairo(fontSize: 22, color: kPrimaryColor, fontWeight: FontWeight.bold),
                      alignment: MainAxisAlignment.center,
                    ),
                  ],
                ),
              ],
            ),
          ),
          ),  // closes AnimatedEntry

          AnimatedEntry(
            delay: const Duration(milliseconds: 200),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                children: [
                  const Icon(Icons.history, color: kSubtextColor, size: 20),
                  const SizedBox(width: 8),
                  Text(context.t('Wallet History'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white70)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          Expanded(
            child: walletTransactions.isEmpty
                ? EmptyStateWidget(
                    icon: Icons.history_outlined,
                    title: context.t('No transactions for this wallet.'),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    itemCount: walletTransactions.length,
                    itemBuilder: (context, index) {
                      final tx = walletTransactions[index];
                      return AnimatedEntry(
                        delay: Duration(milliseconds: 30 + index * 40),
                        child: Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: kSurfaceColor,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(context.t(tx.action), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                                Text(
                                  '${formatDate(tx.timestamp)} ${tx.timestamp.hour}:${tx.timestamp.minute.toString().padLeft(2, '0')}',
                                  style: const TextStyle(color: kSubtextColor, fontSize: 12),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(tx.entityName, style: const TextStyle(color: Colors.white70, fontSize: 13)),
                            if (tx.note.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFD700).withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.notes, color: Color(0xFFFFD700), size: 14),
                                    const SizedBox(width: 6),
                                    Text(
                                      tx.note,
                                      style: GoogleFonts.cairo(
                                        color: const Color(0xFFFFD700),
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ));
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildAssetItem(String symbol, double amount, BudgetProvider provider) {
    if (amount == 0) return const SizedBox.shrink();
    return Column(
      children: [
        Text(
          '${amount.toStringAsFixed(symbol == 'BTC' ? 4 : 2)} $symbol', 
          style: GoogleFonts.manrope(fontSize: 18, fontWeight: FontWeight.w900, color: Colors.white)
        ),
        Text(
          '≈ ${provider.formatValue(_calcAssetEgp(symbol, amount, provider), sourceCurrency: 'EGP')}', 
          style: const TextStyle(color: kSubtextColor, fontSize: 12)
        ),
      ],
    );
  }

  double _calcAssetEgp(String symbol, double amount, BudgetProvider provider) {
    if (symbol == 'BTC') return amount * (provider.rates['BTC_USDT'] ?? 80000.0) * (provider.rates['USDT_EGP'] ?? 55.3);
    if (symbol == 'USDT' || symbol == 'USD') return amount * (provider.rates['USD_EGP'] ?? 55.3);
    if (symbol == 'SAR') return amount * (provider.rates['SAR_EGP'] ?? 14.74);
    if (symbol == 'EGP') return amount;
    return amount;
  }

  double _calcAssetUsd(String symbol, double amount, BudgetProvider provider) {
    if (symbol == 'BTC') return amount * (provider.rates['BTC_USDT'] ?? 80000.0);
    if (symbol == 'USDT' || symbol == 'USD') return amount;
    if (symbol == 'SAR') return (amount * (provider.rates['SAR_EGP'] ?? 14.74)) / (provider.rates['USD_EGP'] ?? 55.3);
    if (symbol == 'EGP') return amount / (provider.rates['USD_EGP'] ?? 55.3);
    return 0;
  }
}
