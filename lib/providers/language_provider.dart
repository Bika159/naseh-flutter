import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../l10n/app_translations.dart';

class LanguageProvider extends ChangeNotifier {
  String _locale = 'en';

  String get locale => _locale;

  void toggleLanguage() {
    _locale = _locale == 'en' ? 'ar' : 'en';
    notifyListeners();
  }

  String t(String key) {
    if (translations[_locale] != null && translations[_locale]![key] != null) {
      return translations[_locale]![key]!;
    }
    return key;
  }
}

extension LocalizationExtension on BuildContext {
  String t(String key) {
    // Read the provider
    try {
      return Provider.of<LanguageProvider>(this, listen: false).t(key);
    } catch (e) {
      return key;
    }
  }

  String get locale {
    try {
      return Provider.of<LanguageProvider>(this, listen: false).locale;
    } catch (e) {
      return 'en';
    }
  }
}
