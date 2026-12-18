import '../models/models.dart';

/// Where each currency lives inside a wallet. Same rules as BudgetProvider.getWalletEgpValue
/// and the Telegram bot: crypto platforms keep everything in `multiAssets`; other wallets keep
/// their main currency in `balance` unless it is also listed in `multiAssets`.
class WalletAssets {
  static bool _cryptoWithAssets(Wallet w) => w.assetType == 'Crypto Platform' && (w.multiAssets?.isNotEmpty ?? false);

  /// Currency → amount for everything the wallet holds.
  static Map<String, double> holdings(Wallet w) {
    final multi = w.multiAssets ?? {};
    final main = w.currency.toUpperCase();
    return {
      if (!_cryptoWithAssets(w) && !multi.containsKey(main)) main: w.balance,
      ...multi,
    };
  }

  /// Firestore field path that stores [currency] in this wallet.
  static String field(Wallet w, String currency) {
    final multi = w.multiAssets ?? {};
    if (multi.containsKey(currency)) return 'multiAssets.$currency';
    if (!_cryptoWithAssets(w) && w.currency.toUpperCase() == currency) return 'balance';
    return 'multiAssets.$currency';
  }

  /// Currency that money sent in [sent] lands in by default (a Bybit card holding USDT takes dollars as USDT).
  static String incomingCurrency(Wallet w, String sent) {
    final held = holdings(w);
    if (held.containsKey(sent)) return sent;
    if (sent == 'USD' && held.containsKey('USDT')) return 'USDT';
    if (sent == 'USDT' && held.containsKey('USD')) return 'USD';
    if (_cryptoWithAssets(w)) return held.containsKey('USDT') ? 'USDT' : held.keys.first;
    return w.currency.toUpperCase();
  }
}

/// Fees the user's providers charge for sending money (to another wallet or to a person).
/// InstaPay: 1 EGP per 1,000 (0.1%), minimum 0.5, capped at 20. Vodafone Cash: 1 EGP per transfer.
/// Keep in sync with transferFee() in naseh_telegram_bot/worker.js.
class TransferFees {
  static String? provider(Wallet w) {
    final id = '${w.name} ${w.icon} ${w.logoUrl ?? ''}'.toLowerCase();
    if (id.contains('insta') || id.contains('انستا')) return 'InstaPay';
    if (id.contains('vodafone') || id.contains('فودافون')) return 'Vodafone Cash';
    return null;
  }

  static double feeFor(Wallet w, double egpAmount) {
    if (egpAmount <= 0) return 0;
    switch (provider(w)) {
      case 'InstaPay':
        return ((egpAmount / 1000).clamp(0.5, 20.0) * 100).roundToDouble() / 100;
      case 'Vodafone Cash':
        return 1;
    }
    return 0;
  }
}
