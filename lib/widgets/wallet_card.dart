import 'transfer_dialog.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/budget_provider.dart';
import '../providers/language_provider.dart';
import '../screens/dashboard_screen.dart' show AnimatedCounter;
import '../screens/wallet_details_screen.dart';
import '../theme.dart';
import '../utils/logo_helper.dart';
import '../utils/ui_helper.dart';
import 'add_wallet_dialog.dart';

class WalletCard extends StatefulWidget {
  final Wallet wallet;
  const WalletCard({super.key, required this.wallet});

  @override
  State<WalletCard> createState() => _WalletCardState();
}

class _WalletCardState extends State<WalletCard> {
  bool _hovered = false;
  bool _pressed = false;
  bool _locallyHidden = false;

  Wallet get w => widget.wallet;
  String get _privacyId => 'wallet_card_${w.id ?? w.name}';

  void _openDetails() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => WalletDetailsScreen(wallet: w)));
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<BudgetProvider>(context);
    final accent = LogoHelper.accentColor(name: w.name, assetType: w.assetType);
    final hidden = provider.isGlobalHide ? provider.shouldHide(_privacyId) : _locallyHidden;
    final lift = _pressed ? 0.0 : (_hovered ? -4.0 : 0.0);

    return AnimatedScale(
      scale: _pressed ? 0.97 : 1.0,
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(0, lift, 0),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.alphaBlend(accent.withOpacity(_hovered ? 0.20 : 0.14), kSurfaceColor),
              kSurfaceColor,
              Color.alphaBlend(Colors.black.withOpacity(0.15), kSurfaceColor),
            ],
            stops: const [0.0, 0.55, 1.0],
          ),
          border: Border.all(color: accent.withOpacity(_hovered ? 0.55 : 0.18), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: accent.withOpacity(_hovered ? 0.22 : 0.0),
              blurRadius: 28,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: _openDetails,
            onHover: (v) => setState(() => _hovered = v),
            onHighlightChanged: (v) => setState(() => _pressed = v),
            splashColor: accent.withOpacity(0.10),
            highlightColor: Colors.transparent,
            hoverColor: Colors.transparent,
            child: Stack(
              children: [
                PositionedDirectional(
                  end: -50,
                  top: -50,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    width: 150,
                    height: 150,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accent.withOpacity(_hovered ? 0.12 : 0.07),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 8, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _header(provider, accent, hidden),
                      const Spacer(),
                      _balance(provider, hidden),
                      const SizedBox(height: 10),
                      _footer(provider, accent, hidden),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(BudgetProvider provider, Color accent, bool hidden) {
    return Row(
      children: [
        LogoHelper.brandLogo(name: w.name, assetType: w.assetType, customUrl: w.logoUrl, size: 46),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.t(w.name),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.manrope(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white),
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  Flexible(
                    child: Text(
                      context.t(w.assetType),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: kSubtextColor, fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (w.isSynced) ...[
                    const SizedBox(width: 6),
                    const Icon(Icons.sync_rounded, size: 12, color: Colors.greenAccent),
                    const SizedBox(width: 2),
                    Text(context.t('Synced'), style: const TextStyle(fontSize: 11, color: Colors.greenAccent, fontWeight: FontWeight.w700)),
                  ],
                ],
              ),
            ],
          ),
        ),
        _iconButton(
          hidden ? Icons.visibility_off_rounded : Icons.visibility_rounded,
          () => provider.isGlobalHide ? provider.toggleIndividualPrivacy(_privacyId) : setState(() => _locallyHidden = !_locallyHidden),
          tooltip: context.t('Show / hide'),
        ),
        _menu(provider),
      ],
    );
  }

  Widget _balance(BudgetProvider provider, bool hidden) {
    final usdRate = provider.rates['USD_EGP'] ?? 55.3;
    final egp = provider.getWalletEgpValue(w);
    final hasMulti = w.multiAssets != null && w.multiAssets!.isNotEmpty;
    final mainStyle = GoogleFonts.manrope(fontSize: 26, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: -0.5);
    final subStyle = GoogleFonts.manrope(fontSize: 12, fontWeight: FontWeight.w700, color: kSubtextColor);

    Widget main;
    String? sub;
    if (hasMulti) {
      main = AnimatedCounter(targetValue: egp / usdRate, prefix: '\$', decimals: 2, style: mainStyle);
      sub = '≈ ${_fmt(egp, 0)} EGP';
    } else if (w.currency == 'BTC') {
      main = AnimatedCounter(targetValue: w.balance, suffix: ' BTC', decimals: 6, style: mainStyle);
      sub = '≈ \$${_fmt(egp / usdRate, 2)}';
    } else {
      final decimals = w.balance == w.balance.roundToDouble() ? 0 : 2;
      main = AnimatedCounter(targetValue: w.balance, suffix: ' ${w.currency}', decimals: decimals, style: mainStyle);
      sub = w.currency == 'EGP' ? '≈ \$${_fmt(egp / usdRate, 2)}' : '≈ ${_fmt(egp, 0)} EGP';
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.15), end: Offset.zero).animate(anim),
          child: child,
        ),
      ),
      child: hidden
          ? Column(
              key: const ValueKey('hidden'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('• • • • • •', style: mainStyle.copyWith(color: Colors.white38, letterSpacing: 2)),
                const SizedBox(height: 2),
                Text('≈ • • • •', style: subStyle.copyWith(color: Colors.white24)),
              ],
            )
          : Column(
              key: const ValueKey('shown'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: main),
                const SizedBox(height: 2),
                Text(sub, style: subStyle),
              ],
            ),
    );
  }

  Widget _footer(BudgetProvider provider, Color accent, bool hidden) {
    final assets = (w.multiAssets ?? {}).entries.where((e) => e.value > 0).toList();
    return SizedBox(
      height: 26,
      child: Row(
        children: [
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: assets.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (_, i) {
                final e = assets[i];
                return _chip(
                  '${e.key}  ${hidden ? '•••' : _fmt(e.value, e.key == 'BTC' ? 5 : 2)}',
                  accent,
                );
              },
            ),
          ),
          const SizedBox(width: 10),
        ],
      ),
    );
  }

  Widget _chip(String label, Color color, {IconData? icon}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 11, color: color), const SizedBox(width: 4)],
          Text(label, style: GoogleFonts.manrope(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white.withOpacity(0.85))),
        ],
      ),
    );
  }

  Widget _iconButton(IconData icon, VoidCallback onTap, {String? tooltip}) {
    return IconButton(
      onPressed: onTap,
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      splashRadius: 18,
      icon: Icon(icon, size: 18, color: Colors.white54),
    );
  }

  Widget _menu(BudgetProvider provider) {
    return PopupMenuButton<String>(
      tooltip: '',
      color: kSurfaceColor,
      icon: const Icon(Icons.more_vert_rounded, size: 20, color: Colors.white54),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Colors.white10)),
      onSelected: (v) {
        switch (v) {
          case 'view':
            _openDetails();
          case 'sync':
            UIHelper.runProcessingAction(
              context,
              action: () async {
                await provider.syncExchangeWallet(w);
                return null;
              },
              successKey: 'Wallet Synced',
              shouldPopParent: false,
            );
          case 'transfer':
            UIHelper.showAnimatedDialog(context: context, builder: (_) => TransferDialog(from: w));
          case 'edit':
            UIHelper.showAnimatedDialog(context: context, builder: (_) => AddWalletDialog(existingWallet: w));
          case 'delete':
            _confirmDelete(provider);
        }
      },
      itemBuilder: (_) => [
        _menuItem('view', Icons.open_in_new_rounded, context.t('View Details'), Colors.white),
        if (w.isSynced) _menuItem('sync', Icons.sync_rounded, context.t('Sync Now'), Colors.greenAccent),
        _menuItem('transfer', Icons.swap_horiz_rounded, context.t('Transfer'), kPrimaryColor),
        _menuItem('edit', Icons.edit_rounded, context.t('Edit'), Colors.lightBlueAccent),
        const PopupMenuDivider(height: 8),
        _menuItem('delete', Icons.delete_rounded, context.t('Delete'), Colors.redAccent),
      ],
    );
  }

  PopupMenuItem<String> _menuItem(String value, IconData icon, String label, Color color) {
    return PopupMenuItem(
      value: value,
      height: 42,
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 12),
          Text(label, style: TextStyle(color: color == Colors.white ? Colors.white : color, fontSize: 14)),
        ],
      ),
    );
  }

  void _confirmDelete(BudgetProvider provider) {
    if (w.id == null) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kSurfaceColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(context.t('Confirm Delete'), style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
        content: Text('${context.t('Are you sure you want to delete')} "${w.name}"?', style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.t('Cancel'), style: const TextStyle(color: kSubtextColor)),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              provider.deleteWallet(w.id!);
            },
            child: Text(context.t('Delete'), style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  static String _fmt(double v, int decimals) {
    final pattern = decimals == 0 ? '#,##0' : '#,##0.${'0' * decimals}';
    return NumberFormat(pattern, 'en_US').format(v);
  }
}
