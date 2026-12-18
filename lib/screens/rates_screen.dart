import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;

import '../l10n/app_translations.dart';
import '../models/exchange_rates.dart';
import '../providers/rates_providers.dart';
import '../services/rates_api.dart';
import '../theme.dart';
import '../widgets/state_views.dart';

/// Live exchange rates (dio + Riverpod). Tapping a currency opens /rates/:code.
class RatesScreen extends ConsumerStatefulWidget {
  const RatesScreen({super.key});

  @override
  ConsumerState<RatesScreen> createState() => _RatesScreenState();
}

class _RatesScreenState extends ConsumerState<RatesScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _retry() => ref.invalidate(ratesProvider);

  @override
  Widget build(BuildContext context) {
    final rates = ref.watch(ratesProvider);
    final base = ref.watch(baseCurrencyProvider).valueOrNull ?? 'USD';

    return Scaffold(
      backgroundColor: kBgColor,
      appBar: AppBar(
        backgroundColor: kBgColor,
        foregroundColor: kTextColor,
        title: Text(context.t('rates_title'), style: const TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            tooltip: context.t('rates_refresh'),
            onPressed: _retry,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _BaseCurrencyBar(
              selected: base,
              onSelected: (code) => ref.read(baseCurrencyProvider.notifier).select(code),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _query = v),
                style: const TextStyle(color: kTextColor),
                decoration: InputDecoration(
                  hintText: context.t('rates_search_hint'),
                  hintStyle: const TextStyle(color: kSubtextColor),
                  prefixIcon: const Icon(Icons.search_rounded, color: kSubtextColor),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close_rounded, color: kSubtextColor),
                          onPressed: () => setState(() {
                            _searchCtrl.clear();
                            _query = '';
                          }),
                        ),
                  filled: true,
                  fillColor: kSurfaceColor,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                ),
              ),
            ),
            Expanded(
              child: rates.when(
                skipLoadingOnRefresh: false,
                loading: () => LoadingView(message: context.t('rates_loading')),
                error: (e, _) => ErrorView(message: context.t(RatesApi.messageKey(e)), onRetry: _retry),
                data: (data) {
                  final items = data.search(_query);
                  if (items.isEmpty) {
                    return EmptyView(message: context.t(_query.isEmpty ? 'rates_empty' : 'rates_no_match'));
                  }
                  return RefreshIndicator(
                    color: kPrimaryColor,
                    onRefresh: () => ref.refresh(ratesProvider.future),
                    child: _RatesGrid(data: data, items: items),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BaseCurrencyBar extends StatelessWidget {
  const _BaseCurrencyBar({required this.selected, required this.onSelected});

  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        children: [
          Center(child: Text('${context.t('rates_base')}  ', style: const TextStyle(color: kSubtextColor))),
          for (final code in kBaseCurrencies)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: Material(
                color: code == selected ? kPrimaryColor : kSurfaceColor,
                shape: StadiumBorder(side: BorderSide(color: code == selected ? kPrimaryColor : Colors.white24)),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => onSelected(code),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Center(
                      child: Text(code,
                          style: TextStyle(
                            color: code == selected ? Colors.black : kTextColor,
                            fontWeight: FontWeight.w600,
                          )),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RatesGrid extends StatelessWidget {
  const _RatesGrid({required this.data, required this.items});

  final ExchangeRates data;
  final List<RateEntry> items;

  @override
  Widget build(BuildContext context) {
    final updated = DateFormat('d MMM yyyy, HH:mm').format(data.updatedAt);
    return LayoutBuilder(
      builder: (context, constraints) {
        // Responsive: 1 column on phones, up to 4 on wide screens.
        final columns = (constraints.maxWidth / 280).floor().clamp(1, 4);
        return CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: '${context.t('rates_updated')} '),
                    // Keep the English date left-to-right inside Arabic text.
                    TextSpan(text: '\u2066$updated\u2069'),
                  ]),
                  style: const TextStyle(color: kSubtextColor, fontSize: 12),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisExtent: 76,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, i) => RateTile(
                    base: data.base,
                    entry: items[i],
                    onTap: () => context.push(
                      '/rates/${items[i].code}',
                      extra: RateDetailArgs(base: data.base, entry: items[i], updatedAt: data.updatedAt),
                    ),
                  ),
                  childCount: items.length,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// One currency row; reused by the list and the detail header.
class RateTile extends StatelessWidget {
  const RateTile({super.key, required this.base, required this.entry, this.onTap});

  final String base;
  final RateEntry entry;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: kSurfaceColor,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: kPrimaryColor.withValues(alpha: 0.15),
                child: Text(entry.code, style: const TextStyle(color: kPrimaryColor, fontSize: 11, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(entry.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: kTextColor, fontWeight: FontWeight.w600)),
                    Text('1 $base', style: const TextStyle(color: kSubtextColor, fontSize: 12)),
                  ],
                ),
              ),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text('${formatRate(entry.value)} ${entry.code}',
                    style: const TextStyle(color: kTextColor, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String formatRate(double v) {
  if (v >= 1000) return NumberFormat('#,##0.00').format(v);
  if (v >= 1) return NumberFormat('#,##0.####').format(v);
  return NumberFormat('0.######').format(v);
}
