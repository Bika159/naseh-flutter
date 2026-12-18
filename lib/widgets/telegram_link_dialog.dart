import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_translations.dart';
import '../services/auth_service.dart';
import '../theme.dart';
import 'auto_capture_dialog.dart';

/// Links the signed-in account to the Naseh Telegram bot (naseh_telegram_bot/worker.js):
/// writes a short-lived code to `telegram_link_codes`, which the bot turns into `telegram_links/{telegramId}`.
class TelegramLinkDialog extends StatefulWidget {
  const TelegramLinkDialog({super.key});

  static const botBaseUrl = 'https://naseh-bot.ahmmedbika.workers.dev';

  @override
  State<TelegramLinkDialog> createState() => _TelegramLinkDialogState();
}

class _TelegramLinkDialogState extends State<TelegramLinkDialog> {
  final _db = FirebaseFirestore.instance;
  String? get _email => AuthService.currentUser?.email;

  bool _loading = true;
  String? _error;
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _links = [];
  String? _code;
  String? _botUsername;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final snap = await _db.collection('telegram_links').where('email', isEqualTo: _email).get();
      _links = snap.docs;
    } catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _createCode() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    // No 0/O/1/I so the code is easy to type by hand.
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rnd = Random.secure();
    final code = List.generate(8, (_) => alphabet[rnd.nextInt(alphabet.length)]).join();
    try {
      await _db.collection('telegram_link_codes').doc(code).set({
        'email': _email,
        'createdAt': FieldValue.serverTimestamp(),
      });
      _code = code;
      _botUsername ??= await _fetchBotUsername();
    } catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<String?> _fetchBotUsername() async {
    try {
      final res = await http.get(Uri.parse('${TelegramLinkDialog.botBaseUrl}/info'));
      return jsonDecode(res.body)['username'] as String?;
    } catch (e) {
      debugPrint('Bot info failed: $e');
      return null;
    }
  }

  Future<void> _unlink(String docId) async {
    setState(() => _loading = true);
    try {
      await _db.collection('telegram_links').doc(docId).delete();
    } catch (e) {
      _error = '$e';
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: kSurfaceColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: kPrimaryColor, width: 0.5)),
      title: Row(children: [
        const Icon(Icons.send_rounded, color: kPrimaryColor),
        const SizedBox(width: 10),
        Expanded(child: Text(context.t('telegram_title'), style: const TextStyle(fontWeight: FontWeight.bold, color: kPrimaryColor))),
      ]),
      content: SizedBox(
        width: 380,
        child: _loading
            ? const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(color: kPrimaryColor)))
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(context.t('telegram_intro'), style: const TextStyle(color: kSubtextColor, height: 1.5)),
                  const SizedBox(height: 14),
                  for (final link in _links) _linkedTile(link),
                  if (_code != null) _codeBox(_code!) else
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(vertical: 14)),
                      onPressed: _createCode,
                      icon: const Icon(Icons.link_rounded),
                      label: Text(context.t(_links.isEmpty ? 'telegram_create_code' : 'telegram_link_another')),
                    ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: kPrimaryColor,
                      side: BorderSide(color: kPrimaryColor.withOpacity(0.5)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    onPressed: () => showDialog(context: context, builder: (_) => const AutoCaptureDialog()),
                    icon: const Icon(Icons.bolt_rounded),
                    label: Text(context.t('Auto-capture')),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(_error!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                  ],
                ],
              ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Close'), style: const TextStyle(color: kSubtextColor))),
      ],
    );
  }

  Widget _linkedTile(QueryDocumentSnapshot<Map<String, dynamic>> link) {
    final data = link.data();
    final username = (data['telegramUsername'] as String?) ?? '';
    final name = username.isNotEmpty ? '@$username' : (data['telegramName'] as String?) ?? link.id;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(color: kPrimaryColor.withOpacity(0.08), borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        const Icon(Icons.check_circle_rounded, color: kPrimaryColor, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text('${context.t('telegram_linked_to')} $name', style: const TextStyle(color: Colors.white))),
        TextButton(
          onPressed: () => _unlink(link.id),
          child: Text(context.t('telegram_unlink'), style: const TextStyle(color: Colors.redAccent)),
        ),
      ]),
    );
  }

  Widget _codeBox(String code) {
    final deepLink = _botUsername == null ? null : 'https://t.me/$_botUsername?start=$code';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(border: Border.all(color: kPrimaryColor.withOpacity(0.5)), borderRadius: BorderRadius.circular(12)),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SelectableText(code, style: const TextStyle(color: kPrimaryColor, fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: 4)),
              IconButton(
                icon: const Icon(Icons.copy_rounded, color: kSubtextColor, size: 18),
                tooltip: context.t('Copy'),
                onPressed: () => Clipboard.setData(ClipboardData(text: '/start $code')),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(context.t('telegram_code_hint').replaceAll('{0}', code), style: const TextStyle(color: kSubtextColor, fontSize: 12, height: 1.5)),
        if (deepLink != null) ...[
          const SizedBox(height: 12),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(vertical: 14)),
            onPressed: () => launchUrl(Uri.parse(deepLink), mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.send_rounded),
            label: Text(context.t('telegram_open')),
          ),
        ],
        TextButton(
          onPressed: _load,
          child: Text(context.t('telegram_done_refresh'), style: const TextStyle(color: kSubtextColor)),
        ),
      ],
    );
  }
}
