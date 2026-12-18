import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
import '../models/models.dart';
import '../utils/secure_storage.dart';

class ExchangeSyncService {
  static const String binanceBase = 'https://api1.binance.com';
  static const String bybitBase = 'https://api.bybit.com';
  static const String proxyUrl = 'https://api.allorigins.win/raw?url=';

  String _wrapUrl(String url) {
    if (kIsWeb) return '$proxyUrl${Uri.encodeComponent(url)}';
    return url;
  }

  Map<String, String> _getHeaders(String? apiKey, Map<String, String>? extra) {
    final Map<String, String> headers = {
      'User-Agent': 'BudgetAI/1.0.0 (Flutter)',
      'Content-Type': 'application/json',
    };
    if (kIsWeb) headers['X-Requested-With'] = 'XMLHttpRequest';
    if (apiKey != null) {
       headers['X-MBX-APIKEY'] = apiKey; 
    }
    if (extra != null) headers.addAll(extra);
    return headers;
  }

  Future<Map<String, dynamic>?> fetchBinanceBalance(Wallet wallet) async {
    if (wallet.encryptedApiKey == null || wallet.encryptedSecretKey == null) return null;

    final apiKey = EncryptionUtils.decrypt(wallet.encryptedApiKey!);
    final secretKey = EncryptionUtils.decrypt(wallet.encryptedSecretKey!);
    double totalValueInTargetCurrency = 0.0;
    bool successOccurred = false;
    final targetCurrency = wallet.currency.toUpperCase();

    Map<String, double> assetsFound = {};
    Map<String, double> marketPrices = await _fetchAllBinancePrices();

    // 1. Fetch Spot
    try {
      final timestamp = DateTime.now().millisecondsSinceEpoch.toString();
      final query = 'timestamp=$timestamp&recvWindow=5000';
      final signature = _generateHmac(query, secretKey);

      final res = await http.get(
        Uri.parse(_wrapUrl('$binanceBase/api/v3/account?$query&signature=$signature')),
        headers: _getHeaders(apiKey, null),
      );

      if (res.statusCode == 200) {
        successOccurred = true;
        final data = json.decode(res.body);
        final List balances = data['balances'];
        for (var b in balances) {
          double free = double.parse(b['free'] ?? '0');
          double locked = double.parse(b['locked'] ?? '0');
          double amount = free + locked;
          if (amount > 0.000001) { // Ignore dust
            String asset = b['asset'].toString().toUpperCase();
            assetsFound[asset] = (assetsFound[asset] ?? 0) + amount;
          }
        }
      }
    } catch (e) {
      print('Binance Spot Catch: $e');
    }

    // 2. Fetch Funding
    try {
      final timestamp = DateTime.now().millisecondsSinceEpoch.toString();
      final query = 'timestamp=$timestamp&recvWindow=5000';
      final signature = _generateHmac(query, secretKey);

      final res = await http.post(
        Uri.parse(_wrapUrl('$binanceBase/sapi/v1/asset/get-funding-asset?$query&signature=$signature')),
        headers: _getHeaders(apiKey, null),
      );

      if (res.statusCode == 200) {
        successOccurred = true;
        final List data = json.decode(res.body);
        for (var item in data) {
          double free = double.parse(item['free'] ?? '0');
          double locked = double.parse(item['locked'] ?? '0');
          double freeze = double.parse(item['freeze'] ?? '0');
          double amount = free + locked + freeze;
          if (amount > 0.000001) {
            String asset = item['asset'].toString().toUpperCase();
            assetsFound[asset] = (assetsFound[asset] ?? 0) + amount;
          }
        }
      }
    } catch (e) {
      print('Binance Funding Catch: $e');
    }

    assetsFound.forEach((asset, amount) {
      if (asset == targetCurrency) {
        totalValueInTargetCurrency += amount;
      } else {
        double? price = marketPrices['${asset}${targetCurrency}'];
        if (price != null) {
          totalValueInTargetCurrency += amount * price;
        } else {
           double? reversePrice = marketPrices['${targetCurrency}${asset}'];
           if (reversePrice != null && reversePrice > 0) {
             totalValueInTargetCurrency += amount / reversePrice;
           }
        }
      }
    });

    if (!successOccurred) return null;
    return {
      'total': totalValueInTargetCurrency,
      'assets': assetsFound,
    };
  }

  Future<Map<String, double>> _fetchAllBinancePrices() async {
    try {
      final res = await http.get(
        Uri.parse(_wrapUrl('$binanceBase/api/v3/ticker/price')),
        headers: _getHeaders(null, null),
      );
      if (res.statusCode == 200) {
        final List data = json.decode(res.body);
        final Map<String, double> prices = {};
        for (var item in data) {
          prices[item['symbol'].toString().toUpperCase()] = double.parse(item['price'] ?? '0');
        }
        return prices;
      }
    } catch (e) {
      print('Error fetching Binance market prices: $e');
    }
    return {};
  }

  Future<Map<String, dynamic>?> fetchBybitBalance(Wallet wallet) async {
    if (wallet.encryptedApiKey == null || wallet.encryptedSecretKey == null) return null;

    final apiKey = EncryptionUtils.decrypt(wallet.encryptedApiKey!);
    final secretKey = EncryptionUtils.decrypt(wallet.encryptedSecretKey!);
    double totalEquity = 0.0;
    bool successOccurred = false;
    Map<String, double> assetsFound = {};

    // 1. Try fetching UNIFIED account balance
    try {
      final timestamp = DateTime.now().millisecondsSinceEpoch.toString();
      final recvWindow = '5000';
      final params = 'accountType=UNIFIED';
      final signText = timestamp + apiKey + recvWindow + params;
      final signature = _generateHmac(signText, secretKey);

      final res = await http.get(
        Uri.parse(_wrapUrl('$bybitBase/v5/account/wallet-balance?$params')),
        headers: _getHeaders(null, {
          'X-BAPI-API-KEY': apiKey,
          'X-BAPI-SIGN': signature,
          'X-BAPI-TIMESTAMP': timestamp,
          'X-BAPI-RECV-WINDOW': recvWindow,
        }),
      );

      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        if (data['retCode'] == 0 && data['result']['list'].isNotEmpty) {
          successOccurred = true;
          final balanceData = data['result']['list'][0];
          totalEquity += double.parse(balanceData['totalEquity'] ?? '0');
          final List coins = balanceData['coin'] ?? [];
          for (var c in coins) {
            double amount = double.parse(c['walletBalance'] ?? '0');
            if (amount > 0) {
              assetsFound[c['coin'].toString().toUpperCase()] = amount;
            }
          }
        }
      }
    } catch (e) {}

    // 2. Try fetching FUND account balance
    try {
      final timestamp = DateTime.now().millisecondsSinceEpoch.toString();
      final recvWindow = '5000';
      final params = 'accountType=FUND';
      final signText = timestamp + apiKey + recvWindow + params;
      final signature = _generateHmac(signText, secretKey);

      final res = await http.get(
        Uri.parse(_wrapUrl('$bybitBase/v5/account/wallet-balance?$params')),
        headers: _getHeaders(null, {
          'X-BAPI-API-KEY': apiKey,
          'X-BAPI-SIGN': signature,
          'X-BAPI-TIMESTAMP': timestamp,
          'X-BAPI-RECV-WINDOW': recvWindow,
        }),
      );

      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        if (data['retCode'] == 0 && data['result']['list'].isNotEmpty) {
          successOccurred = true;
          final balanceData = data['result']['list'][0];
          final List coins = balanceData['coin'] ?? [];
          for (var c in coins) {
             String symbol = c['coin'].toString().toUpperCase();
             double amount = double.parse(c['walletBalance'] ?? '0');
             if (amount > 0) {
               assetsFound[symbol] = (assetsFound[symbol] ?? 0) + amount;
               if (symbol == wallet.currency.toUpperCase()) {
                 totalEquity += amount;
               }
             }
          }
        }
      }
    } catch (e) {}

    if (!successOccurred) return null;
    return {
      'total': totalEquity,
      'assets': assetsFound,
    };
  }

  String _generateHmac(String data, String key) {
    var hmacSha256 = Hmac(sha256, utf8.encode(key));
    var digest = hmacSha256.convert(utf8.encode(data));
    return digest.toString();
  }
}
