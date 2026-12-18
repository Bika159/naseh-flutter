import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_translations.dart';
import '../services/auth_service.dart';
import '../services/capture_service.dart';
import '../theme.dart';
import 'telegram_link_dialog.dart';

/// Gives the user a private link the phone forwards bank / wallet messages to
/// (naseh_telegram_bot/worker.js `/capture/{token}`), plus setup steps for Android and iPhone.
class AutoCaptureDialog extends StatefulWidget {
  const AutoCaptureDialog({super.key});

  @override
  State<AutoCaptureDialog> createState() => _AutoCaptureDialogState();
}

class _AutoCaptureDialogState extends State<AutoCaptureDialog> with WidgetsBindingObserver {
  final _db = FirebaseFirestore.instance;
  String? get _email => AuthService.currentUser?.email;

  bool _loading = true;
  String? _error;
  QueryDocumentSnapshot<Map<String, dynamic>>? _token;
  bool _telegramLinked = false;
  String _platform = 'android';
  // Android app only: whether the user gave Naseh notification access.
  bool _hasAccess = false;

  String get _url => '${TelegramLinkDialog.botBaseUrl}/capture/${_token!.id}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Coming back from Android's "notification access" page: show the new state.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && CaptureService.isSupported) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _db.collection('capture_tokens').where('email', isEqualTo: _email).get(),
        _db.collection('telegram_links').where('email', isEqualTo: _email).get(),
      ]);
      _token = results[0].docs.isEmpty ? null : results[0].docs.first;
      _telegramLinked = results[1].docs.isNotEmpty;
      _hasAccess = await CaptureService.hasAccess();
    } catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() => _loading = false);
  }

  /// Android app: one tap makes the private link, hands it to the phone, and opens the permission page.
  Future<void> _enableOnPhone() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await CaptureService.ensureLink();
      if (!await CaptureService.hasAccess()) await CaptureService.openAccessSettings();
    } catch (e) {
      _error = '$e';
    }
    await _load();
  }

  Widget _androidBody() {
    final on = _hasAccess && _token != null;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: (on ? kPrimaryColor : Colors.white).withOpacity(0.06),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: on ? kPrimaryColor.withOpacity(0.5) : Colors.white12),
        ),
        child: Row(children: [
          Icon(on ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, color: on ? kPrimaryColor : kSubtextColor),
          const SizedBox(width: 10),
          Expanded(child: Text(context.t(on ? 'capture_phone_on' : 'capture_phone_off'), style: const TextStyle(height: 1.5))),
        ]),
      ),
      const SizedBox(height: 14),
      if (!on)
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(vertical: 14)),
          onPressed: _enableOnPhone,
          icon: const Icon(Icons.bolt_rounded),
          label: Text(context.t('capture_phone_enable')),
        ),
      if (!on && _token != null) ...[
        const SizedBox(height: 8),
        Text(context.t('capture_phone_hint'), style: const TextStyle(color: kSubtextColor, fontSize: 12, height: 1.5)),
      ],
      if (on)
        TextButton(
          onPressed: CaptureService.openAccessSettings,
          child: Text(context.t('capture_phone_manage'), style: const TextStyle(color: kSubtextColor)),
        ),
      const SizedBox(height: 8),
      _notice(context.t('capture_phone_privacy'), Icons.shield_rounded),
    ]);
  }

  /// Creates a new link and removes the old one, so a leaked link stops working.
  Future<void> _createLink() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    final rnd = Random.secure();
    final token = List.generate(32, (_) => chars[rnd.nextInt(chars.length)]).join();
    try {
      final old = await _db.collection('capture_tokens').where('email', isEqualTo: _email).get();
      final batch = _db.batch();
      for (final d in old.docs) {
        batch.delete(d.reference);
      }
      batch.set(_db.collection('capture_tokens').doc(token), {'email': _email, 'createdAt': FieldValue.serverTimestamp()});
      await batch.commit();
    } catch (e) {
      _error = '$e';
    }
    await _load();
  }

  void _copy(String text) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.t('Copied')), duration: const Duration(seconds: 1)));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: kSurfaceColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: kPrimaryColor, width: 0.5)),
      title: Row(children: [
        const Icon(Icons.bolt_rounded, color: kPrimaryColor),
        const SizedBox(width: 10),
        Expanded(child: Text(context.t('capture_title'), style: const TextStyle(fontWeight: FontWeight.bold, color: kPrimaryColor))),
      ]),
      content: SizedBox(
        width: 460,
        child: _loading
            ? const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(color: kPrimaryColor)))
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(context.t(CaptureService.isSupported ? 'capture_intro_phone' : 'capture_intro'),
                        style: const TextStyle(color: kSubtextColor, height: 1.6)),
                    const SizedBox(height: 12),
                    if (!_telegramLinked) _notice(context.t('capture_need_telegram'), Icons.send_rounded),
                    if (CaptureService.isSupported)
                      _androidBody()
                    else if (_token == null)
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(vertical: 14)),
                        onPressed: _createLink,
                        icon: const Icon(Icons.link_rounded),
                        label: Text(context.t('capture_create')),
                      )
                    else ...[
                      _linkBox(),
                      const SizedBox(height: 16),
                      _platformPicker(),
                      const SizedBox(height: 12),
                      ..._steps(),
                      const SizedBox(height: 8),
                      _notice(context.t('capture_privacy'), Icons.shield_rounded),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Text(_error!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                    ],
                  ],
                ),
              ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Close'), style: const TextStyle(color: kSubtextColor))),
      ],
    );
  }

  Widget _notice(String text, IconData icon) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.orangeAccent.withOpacity(0.08), borderRadius: BorderRadius.circular(12)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: Colors.orangeAccent, size: 18),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 12, height: 1.5))),
        ]),
      );

  Widget _linkBox() {
    final data = _token!.data();
    final lastAt = (data['lastAt'] as Timestamp?)?.toDate();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border.all(color: kPrimaryColor.withOpacity(0.5)), borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(context.t('capture_your_link'), style: const TextStyle(color: kSubtextColor, fontSize: 12)),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
            child: SelectableText(_url, textDirection: TextDirection.ltr,
                style: const TextStyle(color: kPrimaryColor, fontSize: 12, fontFamily: 'monospace')),
          ),
          IconButton(icon: const Icon(Icons.copy_rounded, color: kPrimaryColor, size: 20), tooltip: context.t('Copy'), onPressed: () => _copy(_url)),
        ]),
        Text(
          lastAt == null
              ? context.t('capture_nothing_yet')
              : '${context.t('capture_last_received')} ${lastAt.day}/${lastAt.month} ${lastAt.hour}:${lastAt.minute.toString().padLeft(2, '0')}',
          style: const TextStyle(color: kSubtextColor, fontSize: 11),
        ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton.icon(
            onPressed: _createLink,
            icon: const Icon(Icons.refresh_rounded, size: 16, color: kSubtextColor),
            label: Text(context.t('capture_new_link'), style: const TextStyle(color: kSubtextColor, fontSize: 12)),
          ),
        ),
      ]),
    );
  }

  Widget _platformPicker() => SegmentedButton<String>(
        segments: const [
          ButtonSegment(value: 'android', icon: Icon(Icons.android_rounded), label: Text('Android')),
          ButtonSegment(value: 'ios', icon: Icon(Icons.phone_iphone_rounded), label: Text('iPhone')),
        ],
        selected: {_platform},
        onSelectionChanged: (s) => setState(() => _platform = s.first),
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.black : Colors.white),
          backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? kPrimaryColor : Colors.transparent),
        ),
      );

  List<Widget> _steps() {
    final keys = _platform == 'android'
        ? ['capture_android_1', 'capture_android_2', 'capture_android_3', 'capture_android_4', 'capture_android_5']
        : ['capture_ios_1', 'capture_ios_2', 'capture_ios_3', 'capture_ios_4', 'capture_ios_5'];
    // Text the user types into MacroDroid / Shortcuts, with a copy button each.
    final copyables = _platform == 'android'
        ? {'capture_android_2': r'جنيه|ج\.م|EGP|LE|USDT', 'capture_android_3': '[sms_message]', 'capture_android_4': '[notification_title] [notification]'}
        : {'capture_ios_2': 'جنيه'};
    return [
      for (var i = 0; i < keys.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(
              radius: 11,
              backgroundColor: kPrimaryColor.withOpacity(0.15),
              child: Text('${i + 1}', style: const TextStyle(color: kPrimaryColor, fontSize: 11, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(context.t(keys[i]), style: const TextStyle(fontSize: 13, height: 1.6)),
                if (copyables[keys[i]] != null)
                  InkWell(
                    onTap: () => _copy(copyables[keys[i]]!),
                    child: Container(
                      margin: const EdgeInsets.only(top: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(color: Colors.white.withOpacity(0.06), borderRadius: BorderRadius.circular(6)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(copyables[keys[i]]!, textDirection: TextDirection.ltr, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                        const SizedBox(width: 6),
                        const Icon(Icons.copy_rounded, size: 14, color: kSubtextColor),
                      ]),
                    ),
                  ),
              ]),
            ),
          ]),
        ),
    ];
  }
}
