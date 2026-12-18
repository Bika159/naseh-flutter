/// Models for the live exchange-rate feature (data from https://open.er-api.com).

/// English names for the currencies people in Egypt deal with most; other codes show the code only.
const Map<String, String> kCurrencyNames = {
  'USD': 'US Dollar',
  'EUR': 'Euro',
  'EGP': 'Egyptian Pound',
  'SAR': 'Saudi Riyal',
  'AED': 'UAE Dirham',
  'KWD': 'Kuwaiti Dinar',
  'QAR': 'Qatari Riyal',
  'GBP': 'British Pound',
  'JPY': 'Japanese Yen',
  'CNY': 'Chinese Yuan',
  'TRY': 'Turkish Lira',
  'CHF': 'Swiss Franc',
  'CAD': 'Canadian Dollar',
  'AUD': 'Australian Dollar',
  'JOD': 'Jordanian Dinar',
  'OMR': 'Omani Rial',
  'BHD': 'Bahraini Dinar',
  'MAD': 'Moroccan Dirham',
  'INR': 'Indian Rupee',
  'RUB': 'Russian Ruble',
};

/// Base currencies the user can pick on the rates screen.
const List<String> kBaseCurrencies = ['USD', 'EUR', 'EGP', 'SAR', 'AED', 'GBP'];

/// One currency and how many units of it equal 1 unit of the base currency.
class RateEntry {
  final String code;
  final double value;

  const RateEntry({required this.code, required this.value});

  String get name => kCurrencyNames[code] ?? code;

  factory RateEntry.fromJson(Map<String, dynamic> json) => RateEntry(
        code: json['code'] as String,
        value: (json['value'] as num).toDouble(),
      );

  Map<String, dynamic> toJson() => {'code': code, 'value': value};
}

/// The API's `latest/<base>` response.
class ExchangeRates {
  final String base;
  final DateTime updatedAt;
  final List<RateEntry> rates;

  const ExchangeRates({required this.base, required this.updatedAt, required this.rates});

  factory ExchangeRates.fromJson(Map<String, dynamic> json) {
    final base = json['base_code'] as String;
    final raw = (json['rates'] as Map<String, dynamic>?) ?? const {};
    final list = raw.entries
        .where((e) => e.key != base)
        .map((e) => RateEntry.fromJson({'code': e.key, 'value': e.value}))
        .toList()
      ..sort((a, b) {
        // Known currencies first (in the order above), then the rest alphabetically.
        final ia = kCurrencyNames.keys.toList().indexOf(a.code);
        final ib = kCurrencyNames.keys.toList().indexOf(b.code);
        if (ia != -1 || ib != -1) return (ia == -1 ? 999 : ia).compareTo(ib == -1 ? 999 : ib);
        return a.code.compareTo(b.code);
      });
    final unix = (json['time_last_update_unix'] as num?)?.toInt();
    return ExchangeRates(
      base: base,
      updatedAt: unix == null ? DateTime.now() : DateTime.fromMillisecondsSinceEpoch(unix * 1000),
      rates: list,
    );
  }

  RateEntry? byCode(String code) {
    for (final r in rates) {
      if (r.code == code) return r;
    }
    return null;
  }

  /// Filters by currency code or English name.
  List<RateEntry> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return rates;
    return rates.where((r) => r.code.toLowerCase().contains(q) || r.name.toLowerCase().contains(q)).toList();
  }
}

/// What the detail screen receives from the list through go_router's `extra`.
class RateDetailArgs {
  final String base;
  final RateEntry entry;
  final DateTime updatedAt;

  const RateDetailArgs({required this.base, required this.entry, required this.updatedAt});
}
