import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';
import '../services/firestore_service.dart';

class PrivacyProvider extends ChangeNotifier {
  bool _isPrivacyEnabled = true;
  bool get isPrivacyEnabled => _isPrivacyEnabled;

  String? _cachedPin;
  final FirestoreService _firestore = FirestoreService();

  Future<void> init(AppUser? user) async {
    if (user == null) {
      _isPrivacyEnabled = true;
      _cachedPin = null;
      notifyListeners();
      return;
    }

    _cachedPin = user.privacyPin;
    // Default to enabled on login
    _isPrivacyEnabled = true;
    notifyListeners();
  }

  bool get hasPinSet => _cachedPin != null && _cachedPin!.isNotEmpty;

  Future<bool> setPin(AppUser user, String pin) async {
    if (pin.length != 6) return false;
    
    final updatedUser = AppUser(
      uid: user.uid,
      name: user.name,
      email: user.email,
      governorate: user.governorate,
      role: user.role,
      privacyPin: pin,
    );

    try {
      await _firestore.saveUser(updatedUser);
      _cachedPin = pin;
      notifyListeners();
      return true;
    } catch (e) {
      return false;
    }
  }

  bool verifyPin(String inputPin) {
    return _cachedPin == inputPin;
  }

  void togglePrivacy() {
    _isPrivacyEnabled = !_isPrivacyEnabled;
    notifyListeners();
  }
}
