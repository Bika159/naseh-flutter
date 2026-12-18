import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../widgets/telegram_link_dialog.dart';
import 'auth_service.dart';

/// Auto-capture on the Android app: the native NasehNotificationListener (android/app/src/main/kotlin)
/// forwards bank / wallet notifications to the user's private link on the bot. This class keeps that
/// link in Firestore (capture_tokens) and hands it to the native side.
class CaptureService {
  static const _channel = MethodChannel('naseh/capture');

  /// True only in the Android app; the web keeps the manual (MacroDroid / Shortcuts) setup.
  static bool get isSupported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static String urlFor(String token) => '${TelegramLinkDialog.botBaseUrl}/capture/$token';

  static Future<bool> hasAccess() async => isSupported && (await _channel.invokeMethod<bool>('hasAccess') ?? false);

  static Future<void> openAccessSettings() => _channel.invokeMethod('openAccessSettings');

  /// The user's existing link, or a new one, already handed to the native listener.
  static Future<String> ensureLink() async {
    final email = AuthService.currentUser?.email;
    final db = FirebaseFirestore.instance;
    final existing = await db.collection('capture_tokens').where('email', isEqualTo: email).limit(1).get();
    String token;
    if (existing.docs.isNotEmpty) {
      token = existing.docs.first.id;
    } else {
      const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
      final rnd = Random.secure();
      token = List.generate(32, (_) => chars[rnd.nextInt(chars.length)]).join();
      await db.collection('capture_tokens').doc(token).set({'email': email, 'createdAt': FieldValue.serverTimestamp()});
    }
    if (isSupported) await _channel.invokeMethod('setCaptureUrl', {'url': urlFor(token)});
    return token;
  }

  /// Re-hands the link to the native side after a reinstall or a new login, if the user has one.
  static Future<void> syncIfEnabled() async {
    if (!isSupported || AuthService.currentUser == null) return;
    try {
      final existing = await FirebaseFirestore.instance
          .collection('capture_tokens')
          .where('email', isEqualTo: AuthService.currentUser!.email)
          .limit(1)
          .get();
      if (existing.docs.isNotEmpty) {
        await _channel.invokeMethod('setCaptureUrl', {'url': urlFor(existing.docs.first.id)});
      }
    } catch (e) {
      debugPrint('Capture link sync skipped: $e');
    }
  }
}
