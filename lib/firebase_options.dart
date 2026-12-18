import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Default [FirebaseOptions] for use with your Firebase apps.
/// 
/// 1. Go to your Firebase Console -> Project Settings.
/// 2. Scroll down to "Your apps".
/// 3. If you have a Web app, find the 'firebaseConfig' object.
/// 4. Replace the placeholders below with the actual values from your web app.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      return android;
    }
    throw UnsupportedError(
      'DefaultFirebaseOptions have not been configured for this platform.',
    );
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyCPgkiE7qhVjwJAFWOENsZbbSFcS6IBEiI',
    appId: '1:482519839833:web:6ab9fe5d10d028adf5ad48',
    messagingSenderId: '482519839833',
    projectId: 'budget-ai-bfdaa',
    authDomain: 'budget-ai-bfdaa.firebaseapp.com',
    storageBucket: 'budget-ai-bfdaa.firebasestorage.app',
    measurementId: 'G-1N20SM3E7F',
  );

  // Android app com.naseh.app (Firebase app "Naseh Android").
  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyDePkqe4nIDPPRTjzOOR8WmwnrbAiea3LQ',
    appId: '1:482519839833:android:845b08800d2aa27ff5ad48',
    messagingSenderId: '482519839833',
    projectId: 'budget-ai-bfdaa',
    storageBucket: 'budget-ai-bfdaa.firebasestorage.app',
  );
}
