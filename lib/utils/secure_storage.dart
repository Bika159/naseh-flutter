import 'package:encrypt/encrypt.dart';

class EncryptionUtils {
  // Static key for AES encryption. In a real-world app, this should be obfuscated 
  // or derived from a hardware-backed secure storage.
  static final _key = Key.fromUtf8('BudgetAI_Secure_Key_32_Chars_!!!');
  static final _iv = IV.fromLength(16);
  static final _encrypter = Encrypter(AES(_key));

  static String encrypt(String plainText) {
    if (plainText.isEmpty) return '';
    return _encrypter.encrypt(plainText, iv: _iv).base64;
  }

  static String decrypt(String encryptedText) {
    if (encryptedText.isEmpty) return '';
    try {
      return _encrypter.decrypt64(encryptedText, iv: _iv);
    } catch (e) {
      return ''; // Or handle decryption error
    }
  }
}
