import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Known brands use their official app icon, bundled in assets/logos (loading them from a logo CDN would hit
/// CORS on Flutter web and tell that CDN which banks a user has). Brands without one get a drawn mark.
class LogoHelper {
  static const _brands = <_Brand>[
    // Egyptian banks
    _Brand(['cib', 'سي اي بي', 'commercial international', 'التجاري الدولي'], 'CIB', Color(0xFF0A3A7A), logo: 'cib'),
    _Brand(['banque misr', 'bank misr', 'بنك مصر'], 'BM', Color(0xFFA6192E), logo: 'banque_misr'),
    _Brand(['nbe', 'national bank', 'ahly', 'الأهلي', 'الاهلي'], 'NBE', Color(0xFF00573F), logo: 'nbe'),
    _Brand(['qnb'], 'QNB', Color(0xFF5C0A30), logo: 'qnb'),
    _Brand(['alex bank', 'alexbank', 'bank of alexandria', 'الإسكندرية', 'الاسكندرية'], 'AB', Color(0xFFE2001A), logo: 'alex_bank'),
    _Brand(['banque du caire', 'cairo bank', 'bank cairo', 'القاهرة'], 'BdC', Color(0xFF00843D), logo: 'banque_du_caire'),
    _Brand(['hsbc'], 'HSBC', Color(0xFFDB0011), logo: 'hsbc'),
    _Brand(['aaib', 'arab african'], 'AAIB', Color(0xFF00205B), logo: 'aaib'),
    _Brand(['adib', 'abu dhabi islamic'], 'ADIB', Color(0xFF003B71), logo: 'adib'),
    _Brand(['emirates nbd', 'enbd'], 'ENBD', Color(0xFF072447), logo: 'enbd'),
    _Brand(['mashreq'], 'MQ', Color(0xFFF26B21), logo: 'mashreq'),
    _Brand(['faisal', 'فيصل'], 'FIB', Color(0xFF006B3F), logo: 'faisal'),
    _Brand(['saib'], 'SAIB', Color(0xFF00467F), logo: 'saib'),
    _Brand(['suez canal', 'قناة السويس'], 'SCB', Color(0xFF1B4F72), logo: 'suez_canal'),
    _Brand(['attijari'], 'AW', Color(0xFFF39200), logo: 'attijari'),
    _Brand(['egypt post', 'البريد'], 'EP', Color(0xFFF5821F), logo: 'egypt_post'),

    // Egyptian wallets & payments
    _Brand(['vodafone', 'فودافون'], 'VF', Color(0xFFE60000), icon: Icons.chat_bubble_rounded, logo: 'vodafone'),
    _Brand(['orange', 'أورنج', 'اورنج'], 'OR', Color(0xFFFF7900), fg: Colors.black, logo: 'orange'),
    _Brand(['etisalat', 'e& ', 'e&cash', 'اتصالات'], 'e&', Color(0xFFE00800), logo: 'etisalat'),
    _Brand(['we pay', 'wepay', 'we cash', 'telecom egypt', ' وي '], 'WE', Color(0xFF5C2D91), logo: 'we'),
    _Brand(['instapay', 'insta pay', 'انستاباي', 'انستا باي'], 'IPN', Color(0xFF4B1E8C), icon: Icons.bolt_rounded, logo: 'instapay'),
    _Brand(['fawry', 'فوري'], 'F', Color(0xFF0E62A6), accent: Color(0xFFFFC20E), logo: 'fawry'),
    _Brand(['meeza', 'ميزة'], 'MZ', Color(0xFF1B3A6B)),
    _Brand(['telda', 'تلدا'], 't', Color(0xFFFFE500), fg: Colors.black, logo: 'telda'),
    _Brand(['valu', 'فاليو'], 'vU', Color(0xFF00B2A9), logo: 'valu'),
    _Brand(['paypal', 'باي بال'], 'PP', Color(0xFF003087), accent: Color(0xFF009CDE), logo: 'paypal'),
    _Brand(['payoneer', 'بايونير'], 'P', Color(0xFFFF4800), logo: 'payoneer'),
    _Brand(['wise'], 'W', Color(0xFF9FE870), fg: Color(0xFF163300), logo: 'wise'),

    // Crypto
    _Brand(['binance', 'بينانس', 'باينانس'], 'B', Color(0xFF181A20), fg: Color(0xFFF0B90B), icon: Icons.diamond_rounded, logo: 'binance'),
    _Brand(['bybit', 'باي بت', 'بايبت'], 'BY', Color(0xFF17181E), fg: Color(0xFFF7A600), logo: 'bybit'),
    _Brand(['okx', 'okex'], 'OKX', Colors.black, logo: 'okx'),
    _Brand(['coinbase'], 'C', Color(0xFF0052FF), logo: 'coinbase'),
    _Brand(['kraken'], 'K', Color(0xFF5741D9), logo: 'kraken'),
    _Brand(['kucoin'], 'KC', Color(0xFF23AF91)),
    _Brand(['bitget'], 'BG', Color(0xFF00F0FF), fg: Colors.black, logo: 'bitget'),
    _Brand(['mexc'], 'MX', Color(0xFF1972E2)),
    _Brand(['gate.io', 'gateio'], 'G', Color(0xFF2354E6), logo: 'gateio'),

    // Subscriptions & bills
    _Brand(['netflix', 'نتفليكس'], 'N', Colors.black, fg: Color(0xFFE50914), logo: 'netflix'),
    _Brand(['spotify', 'سبوتيفاي'], 'S', Color(0xFF1DB954), fg: Colors.black, logo: 'spotify'),
    _Brand(['anghami', 'أنغامي', 'انغامي'], 'A', Color(0xFF8B2BE2), logo: 'anghami'),
    _Brand(['shahid', 'شاهد'], 'S', Color(0xFF1C1C1C), fg: Color(0xFF00D59B)),
    _Brand(['youtube', 'يوتيوب'], 'YT', Color(0xFFFF0000), logo: 'youtube'),
    _Brand(['icloud', 'apple'], '', Color(0xFF1C1C1E), icon: Icons.apple),
    _Brand(['chatgpt', 'openai'], 'AI', Color(0xFF10A37F), logo: 'chatgpt'),
    _Brand(['google'], 'G', Colors.white, fg: Color(0xFF4285F4), logo: 'google'),

    // Must stay last so "Vodafone Cash", "Orange Cash" etc. match their brands first.
    _cash,
  ];

  static const _cash = _Brand(['cash/physical', 'physical', 'نقد', 'فلوس'], '', Color(0xFF1F9D55), icon: Icons.payments_rounded);

  static const _concepts = <_Concept>[
    _Concept(['electric', 'كهرباء', 'كهربا'], Icons.bolt_rounded, Color(0xFFFFC107)),
    _Concept(['gas', 'غاز'], Icons.local_fire_department_rounded, Color(0xFFFF7043)),
    _Concept(['water', 'مياه', ' ميه ', 'المية', 'الميه'], Icons.water_drop_rounded, Color(0xFF29B6F6)),
    _Concept(['internet', 'wifi', ' نت ', 'النت', 'انترنت', 'إنترنت', 'راوتر'], Icons.wifi_rounded, Color(0xFF7E57C2)),
    _Concept(['mobile', 'phone', 'موبايل', 'رصيد', 'باقة'], Icons.smartphone_rounded, Color(0xFF26A69A)),
    _Concept(['rent', 'إيجار', 'ايجار', 'سكن'], Icons.home_rounded, Color(0xFF8D6E63)),
    _Concept(['fuel', 'petrol', 'بنزين', 'وقود'], Icons.local_gas_station_rounded, Color(0xFFEF5350)),
    _Concept(['oil change', 'زيت'], Icons.oil_barrel_rounded, Color(0xFFFFB300)),
    _Concept(['allowance', 'مصروف'], Icons.volunteer_activism_rounded, Color(0xFF4DD0E1)),
    _Concept(['groceries', 'طلبات', 'البيت', 'سوبر ماركت', 'تموين'], Icons.shopping_basket_rounded, Color(0xFF9CCC65)),
    _Concept(['family', 'أهل', 'اهلي', 'ماما', 'بابا', 'أخويا', 'اخويا', 'أختي', 'اختي'], Icons.family_restroom_rounded, Color(0xFFF48FB1)),
    _Concept([' car ', 'motor','عربية', 'موتوسيكل', 'موتسيكل'], Icons.two_wheeler_rounded, Color(0xFF78909C)),
    _Concept(['gym', 'جيم'], Icons.fitness_center_rounded, Color(0xFFEC407A)),
    _Concept(['school', 'course', 'مدرسة', 'كورس', 'جامعة'], Icons.school_rounded, Color(0xFF5C6BC0)),
    _Concept(['loan', 'installment', 'قسط', 'أقساط', 'اقساط'], Icons.event_repeat_rounded, Color(0xFFFFA726)),
    _Concept(['gold', 'ذهب', 'دهب'], Icons.workspace_premium_rounded, Color(0xFFFFD54F)),
    _Concept(['savings', 'تحويش', 'ادخار', 'جمعية'], Icons.savings_rounded, Color(0xFF66BB6A)),
  ];

  static const _typeStyles = <String, _Concept>{
    'Bank': _Concept([], Icons.account_balance_rounded, Color(0xFF42A5F5)),
    'Digital Wallet': _Concept([], Icons.phone_iphone_rounded, Color(0xFFAB47BC)),
    'Crypto Platform': _Concept([], Icons.currency_bitcoin_rounded, Color(0xFFFFA726)),
    'Cash': _Concept([], Icons.payments_rounded, Color(0xFF46EC13)),
    'Other': _Concept([], Icons.account_balance_wallet_rounded, Color(0xFF90A4AE)),
  };

  static Widget brandLogo({
    required String name,
    IconData? fallbackIcon,
    String? assetType,
    double size = 40,
    String? customUrl,
  }) {
    final brand = _match(_brands, name, (b) => b.keys) ?? (assetType == 'Cash' ? _cash : null);
    if (brand != null) {
      final drawn = _BrandTile(brand: brand, size: size);
      if (brand.logo == null) return drawn;
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.28),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.35), blurRadius: size * 0.2, offset: Offset(0, size * 0.06))],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.28),
          child: Image.asset(
            'assets/logos/${brand.logo}.png',
            width: size,
            height: size,
            fit: BoxFit.cover,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, __, ___) => drawn,
          ),
        ),
      );
    }

    final concept = _match(_concepts, name, (c) => c.keys);
    if (concept != null) return _iconTile(concept.icon, concept.color, size);

    final typeStyle = _typeStyles[assetType];
    final iconTile = typeStyle != null
        ? _iconTile(typeStyle.icon, typeStyle.color, size)
        : _iconTile(fallbackIcon ?? Icons.account_balance_wallet_rounded, const Color(0xFF90A4AE), size);

    if (customUrl != null && customUrl.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.28),
        child: Image.network(
          customUrl,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => iconTile,
        ),
      );
    }
    return iconTile;
  }

  static Color accentColor({required String name, String? assetType}) {
    final brand = _match(_brands, name, (b) => b.keys) ?? (assetType == 'Cash' ? _cash : null);
    if (brand != null) return brand.bg.computeLuminance() < 0.03 ? brand.fg : brand.bg;
    final concept = _match(_concepts, name, (c) => c.keys);
    if (concept != null) return concept.color;
    return _typeStyles[assetType]?.color ?? const Color(0xFF90A4AE);
  }

  static T? _match<T>(List<T> items, String name, List<String> Function(T) keysOf) {
    final n = ' ${name.toLowerCase().trim()} ';
    for (final item in items) {
      for (final k in keysOf(item)) {
        if (n.contains(k.toLowerCase())) return item;
      }
    }
    return null;
  }

  static Widget _iconTile(IconData icon, Color color, double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Icon(icon, color: color, size: size * 0.56),
    );
  }
}

class _Brand {
  final List<String> keys;
  final String mark;
  final Color bg;
  final Color fg;
  final Color? accent;
  final IconData? icon;
  final String? logo; // file name in assets/logos

  const _Brand(this.keys, this.mark, this.bg, {this.fg = Colors.white, this.accent, this.icon, this.logo});
}

class _Concept {
  final List<String> keys;
  final IconData icon;
  final Color color;
  const _Concept(this.keys, this.icon, this.color);
}

class _BrandTile extends StatelessWidget {
  final _Brand brand;
  final double size;
  const _BrandTile({required this.brand, required this.size});

  @override
  Widget build(BuildContext context) {
    final b = brand;
    final markLen = b.mark.length;
    final fontScale = markLen <= 1 ? 0.52 : markLen == 2 ? 0.40 : markLen == 3 ? 0.31 : 0.25;

    Widget content;
    if (b.icon != null && (b.mark.isEmpty || size < 30)) {
      content = Icon(b.icon, color: b.fg, size: size * 0.55);
    } else if (b.icon != null) {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(b.icon, color: b.fg, size: size * 0.38),
          Text(b.mark, style: _style(size * 0.20, b.fg, height: 1.0)),
        ],
      );
    } else {
      content = Text(b.mark, style: _style(size * fontScale, b.fg));
    }

    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(b.bg, Colors.white, 0.14)!, b.bg],
        ),
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(color: Colors.white.withOpacity(0.12)),
        boxShadow: [BoxShadow(color: b.bg.withOpacity(0.35), blurRadius: size * 0.25, offset: Offset(0, size * 0.06))],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (b.accent != null)
            Positioned(
              right: -size * 0.18,
              bottom: -size * 0.18,
              child: Container(
                width: size * 0.55,
                height: size * 0.55,
                decoration: BoxDecoration(color: b.accent, shape: BoxShape.circle),
              ),
            ),
          FittedBox(fit: BoxFit.scaleDown, child: Padding(padding: EdgeInsets.all(size * 0.08), child: content)),
        ],
      ),
    );
  }

  TextStyle _style(double fontSize, Color color, {double? height}) => GoogleFonts.manrope(
        fontSize: fontSize,
        fontWeight: FontWeight.w900,
        color: color,
        letterSpacing: -0.5,
        height: height,
      );
}
