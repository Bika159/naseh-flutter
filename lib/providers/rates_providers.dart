import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/exchange_rates.dart';
import '../services/rates_api.dart';

/// Riverpod state for the exchange-rates feature.
/// (The rest of Naseh predates this feature and uses provider/ChangeNotifier; see README.)

final ratesApiProvider = Provider<RatesApi>((ref) {
  final api = RatesApi();
  ref.onDispose(api.close);
  return api;
});

/// The base currency the user picked, saved with shared_preferences so it survives restarts.
class BaseCurrencyNotifier extends AsyncNotifier<String> {
  static const _prefsKey = 'rates_base_currency';

  @override
  Future<String> build() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefsKey);
    return kBaseCurrencies.contains(saved) ? saved! : 'USD';
  }

  Future<void> select(String code) async {
    state = AsyncData(code);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, code);
  }
}

final baseCurrencyProvider = AsyncNotifierProvider<BaseCurrencyNotifier, String>(BaseCurrencyNotifier.new);

/// Latest rates for the selected base. `ref.invalidate(ratesProvider)` refetches (Retry / refresh).
final ratesProvider = FutureProvider<ExchangeRates>((ref) async {
  final base = await ref.watch(baseCurrencyProvider.future);
  return ref.watch(ratesApiProvider).latest(base);
});
