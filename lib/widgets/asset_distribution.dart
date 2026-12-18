import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../providers/budget_provider.dart';
import '../providers/language_provider.dart';
import '../theme.dart';

/// Single-series bar per asset type (one hue; identity comes from the row label).
/// Validated against the dark surface #1C2E17: lightness band, chroma and >=3:1 contrast.
const _barColor = Color(0xFF35A866);

class _Bucket {
  final String labelKey;
  final IconData icon;
  double value = 0;
  _Bucket(this.labelKey, this.icon);
}

class AssetDistribution extends StatelessWidget {
  const AssetDistribution({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<BudgetProvider>(context);
    final buckets = {
      'Cash': _Bucket('Cash', Icons.payments_rounded),
      'Bank': _Bucket('Bank', Icons.account_balance_rounded),
      'Digital': _Bucket('Digital Wallet', Icons.phone_iphone_rounded),
      'Crypto': _Bucket('Crypto Platform', Icons.currency_bitcoin_rounded),
    };
    for (final w in provider.wallets) {
      final key = switch (w.assetType) {
        'Cash' || 'Other' => 'Cash',
        'Crypto Platform' => 'Crypto',
        'Digital Wallet' => 'Digital',
        _ => 'Bank',
      };
      buckets[key]!.value += provider.getWalletEgpValue(w);
    }
    final rows = buckets.values.where((b) => b.value > 0).toList()..sort((a, b) => b.value.compareTo(a.value));
    final total = rows.fold(0.0, (s, b) => s + b.value);
    final hide = provider.isGlobalHide;
    final money = NumberFormat('#,##0', 'en_US');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
      decoration: BoxDecoration(
        color: kSurfaceColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(context.t('Asset Distribution'),
                  style: GoogleFonts.manrope(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white)),
              const Spacer(),
              Text(hide ? '•••• EGP' : '${money.format(total)} EGP',
                  style: GoogleFonts.manrope(fontSize: 14, fontWeight: FontWeight.w800, color: kSubtextColor)),
            ],
          ),
          const SizedBox(height: 18),
          for (var i = 0; i < rows.length; i++)
            _Row(
              key: ValueKey(rows[i].labelKey),
              bucket: rows[i],
              share: total > 0 ? rows[i].value / total : 0,
              amountText: hide ? '••••' : '${money.format(rows[i].value)} EGP',
              delay: Duration(milliseconds: 120 * i),
            ),
        ],
      ),
    );
  }
}

class _Row extends StatefulWidget {
  final _Bucket bucket;
  final double share;
  final String amountText;
  final Duration delay;
  const _Row({super.key, required this.bucket, required this.share, required this.amountText, required this.delay});

  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
  bool _hovered = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(widget.delay, () {
      if (mounted) setState(() => _started = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final pctLabel = widget.share >= 0.995
        ? '100%'
        : widget.share < 0.01
            ? '<1%'
            : '${(widget.share * 100).round()}%';

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: _hovered ? Colors.white.withOpacity(0.04) : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(color: Colors.white.withOpacity(0.06), borderRadius: BorderRadius.circular(9)),
                  child: Icon(widget.bucket.icon, size: 17, color: kSubtextColor),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(context.t(widget.bucket.labelKey),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
                ),
                Text(widget.amountText, style: GoogleFonts.manrope(color: kSubtextColor, fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(width: 12),
                SizedBox(
                  width: 44,
                  child: Text(pctLabel,
                      textAlign: TextAlign.end,
                      style: GoogleFonts.manrope(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox(
                height: 8,
                child: Stack(
                  children: [
                    Container(color: Colors.white.withOpacity(0.06)),
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: _started ? widget.share : 0),
                      duration: const Duration(milliseconds: 1100),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, __) => FractionallySizedBox(
                        alignment: AlignmentDirectional.centerStart,
                        widthFactor: v.clamp(0.0, 1.0),
                        child: Container(
                          decoration: BoxDecoration(
                            color: _barColor.withOpacity(_hovered ? 1 : 0.9),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
