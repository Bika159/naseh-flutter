import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ExchangeRateService {
  /// Only used on a device that has never fetched rates successfully (values as of Oct 2026).
  static const Map<String, double> _safeDefaults = {
    'USDT_EGP': 55.3,
    'BTC_USDT': 80000.0,
    'USD_EGP': 55.3,
    'SAR_EGP': 14.74,
  };
  static const _prefsKey = 'last_good_rates';

  /// True when the last fetch could not reach any source for BTC or EGP and fell back to saved values.
  bool lastWasFallback = false;

  Future<Map<String, double>> _baseline() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw != null) {
        final saved = (json.decode(raw) as Map<String, dynamic>).map((k, v) => MapEntry(k, (v as num).toDouble()));
        return {..._safeDefaults, ...saved};
      }
    } catch (e) {
      debugPrint('Saved rates unreadable: $e');
    }
    return Map.of(_safeDefaults);
  }

  Future<http.Response?> _fetch(String url) async {
    try {
      final res = await http
          .get(Uri.parse(url), headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) return res;
      debugPrint('HTTP ${res.statusCode} from $url');
      return null;
    } catch (e) {
      debugPrint('Fetch error [$url]: $e');
      return null;
    }
  }

  Future<Map<String, double>> fetchLiveRates() async {
    final Map<String, double> rates = await _baseline();

    // Run BTC and EGP fetches concurrently for speed
    final ok = await Future.wait([
      _fetchBtcPrice(rates),
      _fetchEgpRate(rates),
    ]);
    lastWasFallback = ok.contains(false);

    if (ok.contains(true)) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_prefsKey, json.encode(rates));
      } catch (e) {
        debugPrint('Could not save rates: $e');
      }
    }
    return rates;
  }

  // ─── BTC/USD ─────────────────────────────────────────────────────────────────

  Future<bool> _fetchBtcPrice(Map<String, double> rates) async {
    // Source 1: CoinGecko (most reliable free API, no key needed)
    try {
      final res = await _fetch(
        'https://api.coingecko.com/api/v3/simple/price?ids=bitcoin&vs_currencies=usd',
      );
      if (res != null) {
        final data = json.decode(res.body);
        final price = (data['bitcoin']?['usd'] as num?)?.toDouble();
        if (price != null && price > 0) {
          rates['BTC_USDT'] = price;
          debugPrint('✅ BTC/USD from CoinGecko: \$$price');
          return true;
        }
      }
    } catch (e) {
      debugPrint('❌ CoinGecko BTC failed: $e');
    }

    // Source 2: CoinCap (no key, very reliable)
    try {
      final res = await _fetch('https://api.coincap.io/v2/assets/bitcoin');
      if (res != null) {
        final data = json.decode(res.body);
        final price = double.tryParse(data['data']?['priceUsd'] ?? '');
        if (price != null && price > 0) {
          rates['BTC_USDT'] = price;
          debugPrint('✅ BTC/USD from CoinCap: \$$price');
          return true;
        }
      }
    } catch (e) {
      debugPrint('❌ CoinCap BTC failed: $e');
    }

    // Source 3: Kraken (no key needed)
    try {
      final res = await _fetch('https://api.kraken.com/0/public/Ticker?pair=XBTUSD');
      if (res != null) {
        final data = json.decode(res.body);
        final errors = data['error'] as List?;
        if (errors != null && errors.isEmpty) {
          final price = double.tryParse(data['result']?['XXBTZUSD']?['c']?[0] ?? '');
          if (price != null && price > 0) {
            rates['BTC_USDT'] = price;
            debugPrint('✅ BTC/USD from Kraken: \$$price');
            return true;
          }
        }
      }
    } catch (e) {
      debugPrint('❌ Kraken BTC failed: $e');
    }

    // Source 4: Binance (global endpoint)
    try {
      final res = await _fetch(
        'https://api.binance.com/api/v3/ticker/price?symbol=BTCUSDT',
      );
      if (res != null) {
        final data = json.decode(res.body);
        final price = double.tryParse(data['price'] ?? '');
        if (price != null && price > 0) {
          rates['BTC_USDT'] = price;
          debugPrint('✅ BTC/USD from Binance: \$$price');
          return true;
        }
      }
    } catch (e) {
      debugPrint('❌ Binance BTC failed: $e');
    }

    debugPrint('⚠️ All BTC sources failed, using fallback: \$${rates['BTC_USDT']}');
    return false;
  }

  // ─── USD/EGP & SAR/EGP ────────────────────────────────────────────────────────

  Future<bool> _fetchEgpRate(Map<String, double> rates) async {
    // Source 1: open.er-api.com (free tier, updates daily)
    try {
      final res = await _fetch('https://open.er-api.com/v6/latest/USD');
      if (res != null) {
        final data = json.decode(res.body);
        if (data['result'] == 'success') {
          final egpRate = (data['rates']?['EGP'] as num?)?.toDouble();
          final sarRate = (data['rates']?['SAR'] as num?)?.toDouble();
          if (egpRate != null && egpRate > 0) {
            rates['USD_EGP'] = egpRate;
            rates['USDT_EGP'] = egpRate;
            if (sarRate != null && sarRate > 0) {
              // 1 USD = egpRate EGP
              // 1 USD = sarRate SAR
              // 1 SAR = egpRate / sarRate EGP
              rates['SAR_EGP'] = egpRate / sarRate;
              debugPrint('✅ SAR/EGP from open.er-api: ${rates['SAR_EGP']}');
            }
            debugPrint('✅ USD/EGP from open.er-api: $egpRate');
            return true;
          }
        }
      }
    } catch (e) {
      debugPrint('❌ open.er-api EGP failed: $e');
    }

    // Source 2: exchangerate-api.com (free, no key)
    try {
      final res = await _fetch('https://api.exchangerate-api.com/v4/latest/USD');
      if (res != null) {
        final data = json.decode(res.body);
        final egpRate = (data['rates']?['EGP'] as num?)?.toDouble();
        final sarRate = (data['rates']?['SAR'] as num?)?.toDouble();
        if (egpRate != null && egpRate > 0) {
          rates['USD_EGP'] = egpRate;
          rates['USDT_EGP'] = egpRate;
          if (sarRate != null && sarRate > 0) {
            rates['SAR_EGP'] = egpRate / sarRate;
            debugPrint('✅ SAR/EGP from exchangerate-api: ${rates['SAR_EGP']}');
          }
          debugPrint('✅ USD/EGP from exchangerate-api: $egpRate');
          return true;
        }
      }
    } catch (e) {
      debugPrint('❌ exchangerate-api EGP failed: $e');
    }

    // Source 3: fxratesapi.com (free tier)
    try {
      final res = await _fetch(
        'https://api.fxratesapi.com/latest?base=USD&currencies=EGP,SAR',
      );
      if (res != null) {
        final data = json.decode(res.body);
        final egpRate = (data['rates']?['EGP'] as num?)?.toDouble();
        final sarRate = (data['rates']?['SAR'] as num?)?.toDouble();
        if (egpRate != null && egpRate > 0) {
          rates['USD_EGP'] = egpRate;
          rates['USDT_EGP'] = egpRate;
          if (sarRate != null && sarRate > 0) {
            rates['SAR_EGP'] = egpRate / sarRate;
            debugPrint('✅ SAR/EGP from fxratesapi: ${rates['SAR_EGP']}');
          }
          debugPrint('✅ USD/EGP from fxratesapi: $egpRate');
          return true;
        }
      }
    } catch (e) {
      debugPrint('❌ fxratesapi EGP failed: $e');
    }

    debugPrint('⚠️ All EGP sources failed, using fallback: ${rates['USD_EGP']}');
    return false;
  }
}
