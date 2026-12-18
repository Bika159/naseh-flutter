import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_translations.dart';
import '../models/exchange_rates.dart';
import '../providers/rates_providers.dart';
import '../services/rates_api.dart';
import '../theme.dart';
import '../widgets/state_views.dart';
import 'rates_screen.dart';

/// /rates/:code — receives the currency code as a path parameter and the rate itself as go_router `extra`.
/// Opened directly (refresh or deep link, so no `extra`), it looks the code up in the rates provider.
class RateDetailScreen extends ConsumerWidget {
  const RateDetailScreen({super.key, required this.code, this.args});

  final String code;
  final RateDetailArgs? args;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final passed = args;
    Widget body;
    if (passed != null) {
      body = _DetailBody(args: passed);
    } else {
      body = ref.watch(ratesProvider).when(
            loading: () => LoadingView(message: context.t('rates_loading')),
            error: (e, _) => ErrorView(message: context.t(RatesApi.messageKey(e)), onRetry: () => ref.invalidate(ratesProvider)),
            data: (data) {
              final entry = data.byCode(code);
              if (entry == null) return EmptyView(message: context.t('rates_unknown_code'));
              return _DetailBody(args: RateDetailArgs(base: data.base, entry: entry, updatedAt: data.updatedAt));
            },
          );
    }
    return Scaffold(
      backgroundColor: kBgColor,
      appBar: AppBar(
        backgroundColor: kBgColor,
        foregroundColor: kTextColor,
        title: Text('${context.t('rates_convert_title')} · $code'),
      ),
      body: SafeArea(child: body),
    );
  }
}

class _DetailBody extends StatelessWidget {
  const _DetailBody({required this.args});

  final RateDetailArgs args;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        // Responsive: full width on phones, a centred column on tablets and desktop.
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            RateTile(base: args.base, entry: args.entry),
            const SizedBox(height: 8),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                '1 ${args.entry.code} = ${formatRate(1 / args.entry.value)} ${args.base}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: kSubtextColor),
              ),
            ),
            const SizedBox(height: 20),
            ConverterForm(args: args),
          ],
        ),
      ),
    );
  }
}

/// Validated form: Form + TextFormField + GlobalKey<FormState>.
class ConverterForm extends StatefulWidget {
  const ConverterForm({super.key, required this.args});

  final RateDetailArgs args;

  @override
  State<ConverterForm> createState() => _ConverterFormState();
}

class _ConverterFormState extends State<ConverterForm> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  bool _fromBase = true;
  double? _result;

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  static double? _parse(String? v) => double.tryParse((v ?? '').trim().replaceAll(',', ''));

  String? _validateAmount(String? v) {
    if (v == null || v.trim().isEmpty) return context.t('rates_amount_required');
    final n = _parse(v);
    if (n == null) return context.t('rates_amount_invalid');
    if (n <= 0) return context.t('rates_amount_positive');
    if (n > 1e12) return context.t('rates_amount_too_big');
    return null;
  }

  void _submit() {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) {
      setState(() => _result = null);
      return;
    }
    final amount = _parse(_amountCtrl.text)!;
    final rate = widget.args.entry.value;
    setState(() => _result = _fromBase ? amount * rate : amount / rate);
  }

  @override
  Widget build(BuildContext context) {
    final from = _fromBase ? widget.args.base : widget.args.entry.code;
    final to = _fromBase ? widget.args.entry.code : widget.args.base;
    return Form(
      key: _formKey,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: kSurfaceColor, borderRadius: BorderRadius.circular(16)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text('$from  →  $to',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: kTextColor, fontSize: 18, fontWeight: FontWeight.bold)),
                  ),
                ),
                IconButton(
                  tooltip: context.t('rates_swap'),
                  onPressed: () => setState(() {
                    _fromBase = !_fromBase;
                    _result = null;
                  }),
                  icon: const Icon(Icons.swap_horiz_rounded, color: kPrimaryColor),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,\-]'))],
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              autovalidateMode: AutovalidateMode.onUserInteraction,
              validator: _validateAmount,
              style: const TextStyle(color: kTextColor, fontSize: 18),
              decoration: InputDecoration(
                labelText: '${context.t('rates_amount')} ($from)',
                labelStyle: const TextStyle(color: kSubtextColor),
                filled: true,
                fillColor: kBgColor,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: kPrimaryColor,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: Text(context.t('rates_convert'), style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
            if (_result != null) ...[
              const SizedBox(height: 16),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text('${formatRate(_result!)} $to',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: kPrimaryColor, fontSize: 26, fontWeight: FontWeight.bold)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
