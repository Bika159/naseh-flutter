import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../theme.dart';
import '../models/models.dart';
import '../providers/budget_provider.dart';
import '../providers/language_provider.dart';
import '../widgets/animated_widgets.dart';
import '../widgets/wallet_card.dart';
import '../widgets/asset_distribution.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _entranceCtrl;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  @override
  void initState() {
    super.initState();
    _entranceCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..forward();

    _fadeAnim = CurvedAnimation(parent: _entranceCtrl, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _entranceCtrl, curve: Curves.easeOutExpo));
  }

  @override
  void dispose() {
    _entranceCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final budgetProvider = Provider.of<BudgetProvider>(context);

    // Responsive grids
    return LayoutBuilder(
      builder: (context, constraints) {
        if (budgetProvider.isInitialDataLoading && budgetProvider.currentUser != null) {
          return Scaffold(
            backgroundColor: kBgColor,
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                   const CircularProgressIndicator(
                     valueColor: AlwaysStoppedAnimation<Color>(kPrimaryColor),
                     strokeWidth: 3,
                   ),
                   const SizedBox(height: 24),
                   Text(
                     context.t('Syncing your financial data...'),
                     style: const TextStyle(color: kSubtextColor, fontSize: 16, fontWeight: FontWeight.w500),
                   ),
                ],
              ),
            ),
          );
        }

        return Scaffold(
          backgroundColor: Colors.transparent,
          body: SingleChildScrollView(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: constraints.maxWidth < 700 ? 12.0 : 32.0,
                vertical: 24.0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.t('Financial Summary'),
                      style: TextStyle(fontSize: constraints.maxWidth < 700 ? 22 : 28, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 20),

                  // ── Animated summary card entrance ──────────────────────
                  FadeTransition(
                    opacity: _fadeAnim,
                    child: SlideTransition(
                      position: _slideAnim,
                      child: _summaryCard(context, budgetProvider),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // ── Animated market cards entrance (delayed slightly) ───
                  FadeTransition(
                    opacity: _fadeAnim,
                    child: SlideTransition(
                      position: _slideAnim,
                      child: _buildMarketRates(context, budgetProvider, constraints),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // ── Animated spending card entrance ─────────────────────
                  FadeTransition(
                    opacity: _fadeAnim,
                    child: SlideTransition(
                      position: _slideAnim,
                      child: _spendingSummary(context, budgetProvider),
                    ),
                  ),
                  const SizedBox(height: 20),

                  if (budgetProvider.totalCryptoUsd > 0) ...[
                    // ── Animated crypto card entrance ─────────────────────
                    FadeTransition(
                      opacity: _fadeAnim,
                      child: SlideTransition(
                        position: _slideAnim,
                        child: _hardCurrencyBar(context, budgetProvider),
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // ── Animated smart reminders entrance ───────────────────
                  FadeTransition(
                    opacity: _fadeAnim,
                    child: SlideTransition(
                      position: _slideAnim,
                      child: _buildSmartReminders(context, budgetProvider),
                    ),
                  ),
                  const SizedBox(height: 40),
                  if (budgetProvider.wallets.any((w) => budgetProvider.getWalletEgpValue(w) > 0))
                    FadeTransition(
                      opacity: _fadeAnim,
                      child: const AssetDistribution(),
                    ),
                  const SizedBox(height: 40),
                  _buildCategorizedWallets(context, budgetProvider),
                  const SizedBox(height: 100),
                ],
              ),
            ),
          ),
        );
      }
    );
  }



  Widget _buildMarketRates(BuildContext context, BudgetProvider provider, BoxConstraints constraints) {
    final btcUsd = provider.rates["BTC_USDT"] ?? 80000.0;
    final btcEgp = btcUsd * (provider.rates["USD_EGP"] ?? 55.3);
    final usdEgp = provider.rates["USD_EGP"] ?? 55.3;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(context.t('Live Markets'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white70)),
            provider.ratesAreFallback
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.wifi_off, color: Colors.orangeAccent, size: 14),
                      const SizedBox(width: 6),
                      Text(context.t('rates_stale_warning'), style: const TextStyle(color: Colors.orangeAccent, fontSize: 11, fontWeight: FontWeight.bold)),
                    ],
                  )
                : const _LivePulseIndicator(),
          ],
        ),
        const SizedBox(height: 12),
        if (constraints.maxWidth < 500)
          Column(
            children: [
              _marketCard(
                context, 
                'USD / EGP', 
                usdEgp, 
                1.0,
                Icons.currency_exchange, 
                provider,
                mainPrefix: '',
                mainSuffix: ' EGP',
                subPrefix: '',
                subSuffix: ' USD',
                mainDecimals: 2,
              ),
              const SizedBox(height: 12),
              _marketCard(
                context, 
                'BTC / USD', 
                btcUsd, 
                btcEgp,
                Icons.currency_bitcoin, 
                provider,
                mainPrefix: '\$',
                subPrefix: '≈ ',
                subSuffix: ' EGP',
                mainDecimals: 0,
              ),
            ],
          )
        else
          Row(
            children: [
              Expanded(
                child: _marketCard(
                  context, 
                  'USD / EGP', 
                  usdEgp, 
                  1.0,
                  Icons.currency_exchange, 
                  provider,
                  mainPrefix: '',
                  mainSuffix: ' EGP',
                  subPrefix: '',
                  subSuffix: ' USD',
                  mainDecimals: 2,
                )
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _marketCard(
                  context, 
                  'BTC / USD', 
                  btcUsd, 
                  btcEgp,
                  Icons.currency_bitcoin, 
                  provider,
                  mainPrefix: '\$',
                  subPrefix: '≈ ',
                  subSuffix: ' EGP',
                  mainDecimals: 0,
                )
              ),
            ],
          ),
      ],
    );
  }

  Widget _marketCard(
    BuildContext context, 
    String title, 
    double mainVal, 
    double subVal, 
    IconData icon, 
    BudgetProvider provider, {
    String mainPrefix = '',
    String mainSuffix = '',
    String subPrefix = '',
    String subSuffix = '',
    int mainDecimals = 0,
    int subDecimals = 0,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kSurfaceColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: kPrimaryColor, size: 20),
              const SizedBox(width: 8),
              Text(title, style: const TextStyle(color: kSubtextColor, fontSize: 13, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedCounter(
                targetValue: mainVal,
                prefix: mainPrefix,
                suffix: mainSuffix,
                decimals: mainDecimals,
                style: GoogleFonts.manrope(fontSize: 20, fontWeight: FontWeight.w900, color: Colors.white)
              ),
              AnimatedCounter(
                targetValue: subVal,
                prefix: subPrefix,
                suffix: subSuffix,
                decimals: subDecimals,
                style: const TextStyle(color: kSubtextColor, fontSize: 11),
              ),
            ],
          ),
        ],
      ),
    );
  }


  Widget _buildCategorizedWallets(BuildContext context, BudgetProvider provider) {
    final cryptoExchanges = provider.wallets.where((w) => w.assetType == 'Crypto Platform').toList();
    final localWallets = provider.wallets.where((w) => w.assetType != 'Crypto Platform').toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (localWallets.isNotEmpty) _categorySection(context, context.t('Local Wallets (EGP)'), localWallets),
        if (cryptoExchanges.isNotEmpty) _categorySection(context, context.t('Crypto Exchanges (Global)'), cryptoExchanges),
        if (provider.wallets.isEmpty)
          EmptyStateWidget(
            icon: Icons.account_balance_wallet_outlined,
            title: context.t('No assets yet. Add some!'),
            subtitle: context.t('Track your wallets, cash, and investments.'),
          ),
      ],
    );
  }

  Widget _categorySection(BuildContext context, String title, List<Wallet> wallets) {
    final provider = Provider.of<BudgetProvider>(context, listen: false);
    double totalEgp = wallets.fold(0.0, (sum, w) => sum + provider.getWalletEgpValue(w));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(title,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.manrope(fontSize: 19, fontWeight: FontWeight.w800, color: Colors.white)),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: Colors.white.withOpacity(0.07), borderRadius: BorderRadius.circular(10)),
              child: Text('${wallets.length}', style: const TextStyle(color: kSubtextColor, fontSize: 12, fontWeight: FontWeight.w700)),
            ),
            const Spacer(),
            Consumer<BudgetProvider>(
              builder: (_, p, __) => p.isGlobalHide
                  ? Text('•••• EGP', style: GoogleFonts.manrope(fontSize: 16, fontWeight: FontWeight.w900, color: kPrimaryColor))
                  : AnimatedCounter(
                      targetValue: totalEgp,
                      suffix: ' EGP',
                      style: GoogleFonts.manrope(fontSize: 16, fontWeight: FontWeight.w900, color: kPrimaryColor),
                    ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 380,
            mainAxisExtent: MediaQuery.of(context).size.width < 500 ? 176 : 196,
            crossAxisSpacing: 16,
            mainAxisSpacing: 14,
          ),
          itemCount: wallets.length,
          itemBuilder: (ctx, idx) => AnimatedEntry(
            delay: Duration(milliseconds: 80 + idx * 80),
            duration: const Duration(milliseconds: 550),
            slideOffset: 12,
            child: WalletCard(key: ValueKey(wallets[idx].id ?? wallets[idx].name), wallet: wallets[idx]),
          ),
        ),
        const SizedBox(height: 32),
      ],
    );
  }


  Widget _hardCurrencyBar(BuildContext context, BudgetProvider provider) {
    return Column(
      children: [
        // Total Assets in USD Card
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Colors.blueAccent.withOpacity(0.1), Colors.blueAccent.withOpacity(0.05)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.blueAccent.withOpacity(0.3)),
          ),
          child: Row(
            children: [
              const Icon(Icons.account_balance_wallet, color: Colors.blueAccent, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.t('total_assets_usd'), style: const TextStyle(color: kSubtextColor, fontSize: 12, fontWeight: FontWeight.bold)),
                    Consumer<BudgetProvider>(
                      builder: (_, p, __) {
                        if (p.isGlobalHide) return Text('••••', style: GoogleFonts.manrope(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white));
                        return AnimatedCounter(
                          targetValue: p.totalAssetsUsd,
                          prefix: '\$',
                          decimals: 2,
                          style: GoogleFonts.manrope(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Crypto Portfolio Card
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Colors.orangeAccent.withOpacity(0.1), Colors.orangeAccent.withOpacity(0.05)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.orangeAccent.withOpacity(0.3)),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  const Icon(Icons.currency_bitcoin, color: Colors.orangeAccent, size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(context.t('Crypto Portfolio'), style: const TextStyle(color: kSubtextColor, fontSize: 12, fontWeight: FontWeight.bold)),
                        Consumer<BudgetProvider>(
                          builder: (_, p, __) {
                            if (p.isGlobalHide) return Text('••••', style: GoogleFonts.manrope(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white));
                            return AnimatedCounter(
                              targetValue: p.totalCryptoUsd,
                              prefix: '\$',
                              decimals: 2,
                              style: GoogleFonts.manrope(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(color: Colors.white10, height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(context.t('Equivalent Value'), style: const TextStyle(color: kSubtextColor, fontSize: 12, fontWeight: FontWeight.bold)),
                  Consumer<BudgetProvider>(
                    builder: (_, p, __) {
                      if (p.isGlobalHide) return Text('•••• EGP', style: GoogleFonts.cairo(fontSize: 18, fontWeight: FontWeight.bold, color: kPrimaryColor));
                      return AnimatedCounter(
                        targetValue: p.totalCryptoEgp,
                        suffix: ' EGP',
                        style: GoogleFonts.cairo(fontSize: 18, fontWeight: FontWeight.bold, color: kPrimaryColor),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _spendingSummary(BuildContext context, BudgetProvider provider) {
    final spentToday = provider.totalSpentToday;
    final limit = provider.dailyBudgetLimit;
    final isOver = spentToday > limit;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: kSurfaceColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: isOver ? Colors.redAccent.withOpacity(0.3) : kPrimaryColor.withOpacity(0.1)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.t('Spent Today'), style: const TextStyle(color: kSubtextColor, fontSize: 12, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Consumer<BudgetProvider>(
                      builder: (_, p, __) {
                        if (p.isGlobalHide) return Text('••••', style: GoogleFonts.manrope(fontSize: 20, fontWeight: FontWeight.w900, color: isOver ? Colors.redAccent : Colors.white));
                        return AnimatedCounter(
                          targetValue: spentToday,
                          suffix: ' EGP',
                          style: GoogleFonts.manrope(
                            fontSize: 20, 
                            fontWeight: FontWeight.w900, 
                            color: isOver ? Colors.redAccent : Colors.white
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(context.t('Limit'), style: const TextStyle(color: kSubtextColor, fontSize: 12, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Consumer<BudgetProvider>(
                      builder: (_, p, __) {
                        if (p.isGlobalHide) return Text('••••', style: GoogleFonts.manrope(fontSize: 18, fontWeight: FontWeight.bold, color: kPrimaryColor));
                        return AnimatedCounter(
                          targetValue: limit,
                          suffix: ' EGP',
                          style: GoogleFonts.manrope(fontSize: 18, fontWeight: FontWeight.bold, color: kPrimaryColor),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (isOver) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(color: Colors.redAccent.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
              child: Text(
                context.t('You are over budget!'),
                style: const TextStyle(color: Colors.redAccent, fontSize: 11, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _summaryCard(BuildContext context, BudgetProvider provider) {
    final isSmall = MediaQuery.of(context).size.width < 450;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(isSmall ? 24 : 40),
      decoration: BoxDecoration(
        color: kSurfaceColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: kPrimaryColor.withOpacity(0.3)),
      ),
      child: Column(
        children: [
          Text(context.t('Total Net Worth'),
              style: const TextStyle(color: kSubtextColor, fontSize: 12)),
          const SizedBox(height: 10),

          // ── Big Net Worth — animated counter ─────────────────────────
          Consumer<BudgetProvider>(
            builder: (_, p, __) {
              final hide = p.isGlobalHide;
              double dispVal = p.isUsdPreferred
                  ? p.netWorth / (p.rates['USD_EGP'] ?? 55.3)
                  : p.netWorth;
              return hide
                  ? Text('••••••',
                      style: GoogleFonts.manrope(
                          fontSize: isSmall ? 32 : 48,
                          fontWeight: FontWeight.w900,
                          color: kPrimaryColor))
                  : AnimatedCounter(
                      key: ValueKey('nw_${p.netWorth.toStringAsFixed(0)}'),
                      targetValue: dispVal,
                      prefix: p.isUsdPreferred ? '\$' : '',
                      suffix: p.isUsdPreferred ? '' : ' EGP',
                      style: GoogleFonts.manrope(
                          fontSize: isSmall ? 32 : 48,
                          fontWeight: FontWeight.w900,
                          color: kPrimaryColor),
                    );
            },
          ),

          const SizedBox(height: 24),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: isSmall ? 16 : 30,
            runSpacing: 16,
            children: [
              _subStatAnimated(context.t('Assets'),    provider.totalAssets,         provider, isSmall: isSmall),
              _subStatAnimated(context.t('Receivables'),     provider.activeReceivables,    provider, isSmall: isSmall),
              _subStatAnimated(context.t('Payables'),        provider.activePayables,       provider, isNegative: true, isSmall: isSmall),
              _subStatPercent(context.t('Debt'),       provider.debtRatio,
                  isSmall: isSmall,
                  color: provider.isDebtRatioHealthy
                      ? kPrimaryColor
                      : (provider.debtRatio > 50 ? Colors.redAccent : Colors.orangeAccent)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _subStatAnimated(String label, double amount, BudgetProvider provider,
      {bool isNegative = false, bool isSmall = false}) {
    final color = isNegative ? Colors.redAccent : kPrimaryColor;
    return Column(
      children: [
        Text(label, style: TextStyle(color: kSubtextColor, fontSize: isSmall ? 11 : 13)),
        Consumer<BudgetProvider>(
          builder: (_, p, __) {
            if (p.isGlobalHide) {
              return Text('••••', style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: isSmall ? 15 : 17));
            }
            final dv = p.isUsdPreferred ? amount / (p.rates['USD_EGP'] ?? 55.3) : amount;
            return AnimatedCounter(
              key: ValueKey('sub_${label}_${amount.toStringAsFixed(0)}'),
              targetValue: dv,
              prefix: p.isUsdPreferred ? '\$' : '',
              suffix: p.isUsdPreferred ? '' : ' EGP',
              style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: isSmall ? 15 : 17),
            );
          },
        ),
      ],
    );
  }

  Widget _subStatPercent(String label, double pct, {required Color color, bool isSmall = false}) {
    return Column(
      children: [
        Text(label, style: TextStyle(color: kSubtextColor, fontSize: isSmall ? 11 : 13)),
        Consumer<BudgetProvider>(
          builder: (_, p, __) {
            if (p.isGlobalHide) return Text('••%', style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: isSmall ? 15 : 17));
            return AnimatedCounter(
              key: ValueKey('pct_${pct.toStringAsFixed(1)}'),
              targetValue: pct,
              suffix: '%',
              decimals: 1,
              style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: isSmall ? 15 : 17),
            );
          },
        ),
      ],
    );
  }


  Widget _buildSmartReminders(BuildContext context, BudgetProvider provider) {
    final tips = <_Tip>[];

    if (provider.rateAlert != null) {
      tips.add(_Tip(_TipLevel.info, Icons.currency_bitcoin_rounded, context.t('btc_volatility_alert').replaceAll('{0}', provider.rateAlert!)));
    }

    // Spending limit
    final spentToday = provider.totalSpentToday;
    if (spentToday > provider.dailyBudgetLimit) {
      tips.add(_Tip(_TipLevel.danger, Icons.local_fire_department_rounded,
          context.t('expense_limit_exceeded').replaceAll('{0}', (spentToday - provider.dailyBudgetLimit).toStringAsFixed(0))));
    } else if (spentToday > provider.dailyBudgetLimit * 0.8) {
      tips.add(_Tip(_TipLevel.warn, Icons.speed_rounded,
          context.t('expense_limit_warning').replaceAll('{0}', (spentToday / provider.dailyBudgetLimit * 100).toStringAsFixed(0))));
    }

    // Category spikes (> 70% of today's spending in one area)
    if (spentToday > 100) {
      provider.categorySpendingToday.forEach((cat, amount) {
        if (amount > spentToday * 0.7) {
          tips.add(_Tip(_TipLevel.warn, Icons.pie_chart_outline_rounded, context.t('category_spike_warning').replaceAll('{0}', context.t(cat))));
        }
      });
    }

    // Low balance wallets based on EGP value
    for (var wallet in provider.wallets) {
      double egpValue = 0;
      if (wallet.assetType == 'Crypto Platform' && wallet.multiAssets != null && wallet.multiAssets!.isNotEmpty) {
        wallet.multiAssets!.forEach((symbol, amount) {
          if (symbol == 'BTC') {
            egpValue += amount * (provider.rates['BTC_USDT'] ?? 80000.0) * (provider.rates['USDT_EGP'] ?? 55.3);
          } else if (symbol == 'USDT' || symbol == 'USD') {
            egpValue += amount * (provider.rates['USD_EGP'] ?? 55.3);
          } else if (symbol == 'EGP') {
            egpValue += amount;
          }
        });
      } else {
        egpValue = wallet.balance;
        if (wallet.currency == 'USD') egpValue *= provider.rates['USD_EGP'] ?? 55.3;
        else if (wallet.currency == 'USDT') egpValue *= provider.rates['USDT_EGP'] ?? 55.3;
        else if (wallet.currency == 'BTC') egpValue *= (provider.rates['BTC_USDT'] ?? 80000.0) * (provider.rates['USDT_EGP'] ?? 55.3);
      }

      if (egpValue > 0 && egpValue < 100) {
        tips.add(_Tip(_TipLevel.warn, Icons.account_balance_wallet_outlined,
            context.t('low_balance_warning').replaceAll('{0}', wallet.name).replaceAll('{1}', egpValue.toStringAsFixed(0))));
      }
    }

    // Debts
    if (provider.debtRatio > 50) {
      tips.add(_Tip(_TipLevel.danger, Icons.warning_amber_rounded, context.t('high_debt_warning')));
    } else if (provider.activePayables > 0) {
      tips.add(_Tip(_TipLevel.info, Icons.event_note_rounded,
          context.t('active_debt_reminder').replaceAll('{0}', provider.activePayables.toStringAsFixed(0))));
    }

    if (tips.isEmpty) {
      tips.add(_Tip(_TipLevel.ok, Icons.verified_rounded, context.t('stable_financial_status')));
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
      decoration: BoxDecoration(
        color: kSurfaceColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(colors: [kPrimaryColor.withOpacity(0.35), kPrimaryColor.withOpacity(0.1)]),
                ),
                child: const Icon(Icons.auto_awesome_rounded, color: kPrimaryColor, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.t('Naseh'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: kTextColor)),
                    Text(context.t('naseh_today_notes'), style: const TextStyle(fontSize: 12, color: kSubtextColor)),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: () => context.go('/ai-advisor'),
                style: TextButton.styleFrom(foregroundColor: kPrimaryColor, padding: const EdgeInsets.symmetric(horizontal: 10)),
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                label: Text(context.t('ask_naseh'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < tips.length; i++) ...[
            if (i > 0) Divider(height: 1, color: Colors.white.withOpacity(0.05)),
            _TipRow(tip: tips[i]),
          ],
        ],
      ),
    );
  }

}

enum _TipLevel { danger, warn, info, ok }

class _Tip {
  final _TipLevel level;
  final IconData icon;
  final String text;
  const _Tip(this.level, this.icon, this.text);

  Color get color => switch (level) {
        _TipLevel.danger => const Color(0xFFFF6B6B),
        _TipLevel.warn => const Color(0xFFFFB547),
        _TipLevel.info => const Color(0xFF5AB3FF),
        _TipLevel.ok => kPrimaryColor,
      };
}

class _TipRow extends StatelessWidget {
  final _Tip tip;
  const _TipRow({required this.tip});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(color: tip.color.withOpacity(0.14), borderRadius: BorderRadius.circular(10)),
            child: Icon(tip.icon, color: tip.color, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(tip.text, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500, color: kTextColor, height: 1.55)),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Animated Counter Widget ──────────────────────────────────────────────────
/// Counts from 0 to [targetValue] in [duration] with [curve].
/// Preserves [prefix], [suffix], decimal [decimals], and thousand separators.
class AnimatedCounter extends StatefulWidget {
  final double targetValue;
  final String prefix;
  final String suffix;
  final int decimals;
  final TextStyle? style;
  final Duration duration;
  final Curve curve;

  const AnimatedCounter({
    super.key,
    required this.targetValue,
    this.prefix = '',
    this.suffix = '',
    this.decimals = 0,
    this.style,
    this.duration = const Duration(milliseconds: 1600),
    this.curve = Curves.easeOutExpo,
  });

  @override
  State<AnimatedCounter> createState() => _AnimatedCounterState();
}

class _AnimatedCounterState extends State<AnimatedCounter>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;
  double _previousTarget = 0;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: widget.duration);
    _anim = Tween<double>(begin: 0, end: widget.targetValue)
        .animate(CurvedAnimation(parent: _ctrl, curve: widget.curve));
    _ctrl.forward();
  }

  @override
  void didUpdateWidget(AnimatedCounter old) {
    super.didUpdateWidget(old);
    if (old.targetValue != widget.targetValue) {
      // Animate from current displayed value to new target
      _previousTarget = _anim.value;
      _anim = Tween<double>(begin: _previousTarget, end: widget.targetValue)
          .animate(CurvedAnimation(parent: _ctrl, curve: widget.curve));
      _ctrl
        ..reset()
        ..forward();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  String _format(double value) {
    // Thousands separator + decimals
    final absVal = value.abs();
    final sign = value < 0 ? '-' : '';
    if (widget.decimals == 0) {
      final intVal = absVal.toInt();
      // Simple thousands separator
      final formatted = _addThousandSep(intVal.toString());
      return '$sign${widget.prefix}$formatted${widget.suffix}';
    } else {
      final fixed = absVal.toStringAsFixed(widget.decimals);
      final parts = fixed.split('.');
      final formatted = _addThousandSep(parts[0]);
      return '$sign${widget.prefix}$formatted.${parts[1]}${widget.suffix}';
    }
  }

  String _addThousandSep(String s) {
    final result = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) result.write(',');
      result.write(s[i]);
    }
    return result.toString();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (_, __) => Text(_format(_anim.value), style: widget.style),
    );
  }
}

class _LivePulseIndicator extends StatefulWidget {
  const _LivePulseIndicator();

  @override
  State<_LivePulseIndicator> createState() => _LivePulseIndicatorState();
}

class _LivePulseIndicatorState extends State<_LivePulseIndicator> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ScaleTransition(
          scale: Tween(begin: 0.8, end: 1.2).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut)),
          child: Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(color: Colors.greenAccent, shape: BoxShape.circle),
          ),
        ),
        const SizedBox(width: 8),
        Text('LIVE', style: GoogleFonts.manrope(color: Colors.greenAccent, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
      ],
    );
  }
}
