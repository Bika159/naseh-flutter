import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../theme.dart';
import '../providers/budget_provider.dart';
import '../providers/language_provider.dart';

/// Shows a 4-digit PIN entry dialog.
/// Returns [true] if the user entered the correct PIN (or no PIN is set).
/// Returns [false] if cancelled or wrong PIN.
Future<bool> showPinEntryDialog(BuildContext context) async {
  final budget = Provider.of<BudgetProvider>(context, listen: false);

  // If no PIN is configured yet, go straight to setup
  if (!budget.hasPinSet) {
    return await showPinSetupDialog(context) ?? false;
  }

  return await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _PinEntryDialog(budget: budget),
      ) ??
      false;
}

/// Shows a PIN setup dialog (first time or change PIN).
Future<bool?> showPinSetupDialog(BuildContext context) async {
  final budget = Provider.of<BudgetProvider>(context, listen: false);
  return await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PinSetupDialog(budget: budget),
  );
}

// ─── PIN Entry (verify) ────────────────────────────────────────────────────

class _PinEntryDialog extends StatefulWidget {
  final BudgetProvider budget;
  const _PinEntryDialog({required this.budget});

  @override
  State<_PinEntryDialog> createState() => _PinEntryDialogState();
}

class _PinEntryDialogState extends State<_PinEntryDialog>
    with SingleTickerProviderStateMixin {
  String _pin = '';
  bool _hasError = false;
  late AnimationController _shakeCtrl;
  late Animation<double> _shakeAnim;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _shakeCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400));
    _shakeAnim = TweenSequence([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: -8.0), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -8.0, end: 8.0), weight: 2),
      TweenSequenceItem(tween: Tween(begin: 8.0, end: -8.0), weight: 2),
      TweenSequenceItem(tween: Tween(begin: -8.0, end: 0.0), weight: 1),
    ]).animate(_shakeCtrl);
    // Request focus so keyboard events are captured immediately
    WidgetsBinding.instance.addPostFrameCallback((_) => _focusNode.requestFocus());
  }

  @override
  void dispose() {
    _shakeCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.backspace) {
      _onDelete();
    } else if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter) {
      if (_pin.length == 4) _verify();
    } else {
      // digit keys 0-9 (both row and numpad)
      final label = key.keyLabel;
      if (label.length == 1 && label.contains(RegExp(r'[0-9]'))) {
        _onKey(label);
      }
    }
  }

  void _onKey(String digit) {
    if (_pin.length >= 4) return;
    setState(() {
      _pin += digit;
      _hasError = false;
    });
    if (_pin.length == 4) _verify();
  }

  void _onDelete() {
    if (_pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  void _verify() {
    if (widget.budget.verifyPin(_pin)) {
      Navigator.of(context).pop(true);
    } else {
      _shakeCtrl.forward(from: 0);
      setState(() {
        _hasError = true;
        _pin = '';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardListener(
      focusNode: _focusNode,
      onKeyEvent: _handleKeyEvent,
      child: Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        width: 320,
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: const Color(0xFF1A2332),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: kPrimaryColor.withValues(alpha: 0.3)),
          boxShadow: [
            BoxShadow(
              color: kPrimaryColor.withValues(alpha: 0.15),
              blurRadius: 30,
              spreadRadius: 2,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Lock icon
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: kPrimaryColor.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.lock_rounded, color: kPrimaryColor, size: 28),
            ),
            const SizedBox(height: 16),
            Text(
              context.t('Enter PIN'),
              style: const TextStyle(
                  color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              _hasError ? context.t('Incorrect PIN. Try again.') : context.t('Enter your privacy PIN'),
              style: TextStyle(
                color: _hasError ? Colors.redAccent : Colors.white54,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 24),

            // PIN dots indicator
            AnimatedBuilder(
              animation: _shakeAnim,
              builder: (_, child) => Transform.translate(
                offset: Offset(_shakeAnim.value, 0),
                child: child,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(4, (i) {
                  final filled = i < _pin.length;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: filled
                          ? (_hasError ? Colors.redAccent : kPrimaryColor)
                          : Colors.white12,
                      border: Border.all(
                        color: filled
                            ? (_hasError ? Colors.redAccent : kPrimaryColor)
                            : Colors.white24,
                        width: 1.5,
                      ),
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(height: 28),

            // Keypad
            _buildKeypad(),

            const SizedBox(height: 12),
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(context.t('Cancel'),
                  style: const TextStyle(color: Colors.white38)),
            ),
          ],
        ),
      ),
    ),  // closes Dialog
    );  // closes KeyboardListener
  }

  Widget _buildKeypad() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _keyRow(['1', '2', '3']),
        const SizedBox(height: 12),
        _keyRow(['4', '5', '6']),
        const SizedBox(height: 12),
        _keyRow(['7', '8', '9']),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _blankKey(),
            const SizedBox(width: 12),
            _digitKey('0'),
            const SizedBox(width: 12),
            _deleteKey(),
          ],
        ),
      ],
    );
  }

  Widget _keyRow(List<String> digits) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: digits.map((d) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: _digitKey(d),
        );
      }).toList(),
    );
  }

  Widget _digitKey(String digit) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => _onKey(digit),
        child: Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.07),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white12),
          ),
          alignment: Alignment.center,
          child: Text(digit,
              style: const TextStyle(
                  color: Colors.white, fontSize: 22, fontWeight: FontWeight.w600)),
        ),
      ),
    );
  }

  Widget _deleteKey() {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: _onDelete,
        child: Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.05),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: const Icon(Icons.backspace_outlined, color: Colors.white54, size: 22),
        ),
      ),
    );
  }

  Widget _blankKey() {
    return const SizedBox(width: 64, height: 64);
  }
}

// ─── PIN Setup (first time / change) ─────────────────────────────────────

class _PinSetupDialog extends StatefulWidget {
  final BudgetProvider budget;
  const _PinSetupDialog({required this.budget});

  @override
  State<_PinSetupDialog> createState() => _PinSetupDialogState();
}

class _PinSetupDialogState extends State<_PinSetupDialog> {
  String _pin = '';
  String _confirmPin = '';
  bool _confirming = false;
  bool _hasError = false;

  void _onKey(String digit) {
    final current = _confirming ? _confirmPin : _pin;
    if (current.length >= 4) return;
    setState(() {
      _hasError = false;
      if (_confirming) {
        _confirmPin += digit;
      } else {
        _pin += digit;
      }
    });

    final updated = _confirming ? _confirmPin : _pin;
    if (updated.length == 4) {
      if (!_confirming) {
        // Move to confirm step
        Future.delayed(const Duration(milliseconds: 200),
            () => setState(() => _confirming = true));
      } else {
        _savePin();
      }
    }
  }

  void _onDelete() {
    setState(() {
      if (_confirming) {
        if (_confirmPin.isNotEmpty) {
          _confirmPin = _confirmPin.substring(0, _confirmPin.length - 1);
        }
      } else {
        if (_pin.isNotEmpty) {
          _pin = _pin.substring(0, _pin.length - 1);
        }
      }
    });
  }

  Future<void> _savePin() async {
    if (_pin != _confirmPin) {
      setState(() {
        _hasError = true;
        _confirmPin = '';
        _confirming = false;
        _pin = '';
      });
      return;
    }
    final user = widget.budget.currentUser;
    if (user == null) return;

    // Save via PrivacyProvider logic embedded in BudgetProvider
    widget.budget.setPrivacyPin(_pin);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final currentLen = _confirming ? _confirmPin.length : _pin.length;

    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        width: 320,
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: const Color(0xFF1A2332),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: kPrimaryColor.withValues(alpha: 0.3)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: kPrimaryColor.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.lock_open_rounded, color: kPrimaryColor, size: 28),
            ),
            const SizedBox(height: 16),
            Text(
              _confirming ? context.t('Confirm PIN') : context.t('Set PIN'),
              style: const TextStyle(
                  color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              _hasError
                  ? context.t('PINs do not match. Try again.')
                  : _confirming
                      ? context.t('Re-enter your 4-digit PIN')
                      : context.t('Choose a 4-digit privacy PIN'),
              style: TextStyle(
                color: _hasError ? Colors.redAccent : Colors.white54,
                fontSize: 13,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),

            // Dots
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(4, (i) {
                final filled = i < currentLen;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 8),
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: filled ? kPrimaryColor : Colors.white12,
                    border: Border.all(
                      color: filled ? kPrimaryColor : Colors.white24,
                      width: 1.5,
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(height: 28),

            // Keypad (reuse same layout)
            _PinKeypad(onKey: _onKey, onDelete: _onDelete),

            const SizedBox(height: 12),
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(context.t('Cancel'),
                  style: const TextStyle(color: Colors.white38)),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Shared keypad widget ─────────────────────────────────────────────────

class _PinKeypad extends StatelessWidget {
  final void Function(String) onKey;
  final VoidCallback onDelete;
  const _PinKeypad({required this.onKey, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _row(['1', '2', '3']),
        const SizedBox(height: 12),
        _row(['4', '5', '6']),
        const SizedBox(height: 12),
        _row(['7', '8', '9']),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(width: 64, height: 64),
            const SizedBox(width: 12),
            _digit('0'),
            const SizedBox(width: 12),
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: onDelete,
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.05),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(Icons.backspace_outlined,
                      color: Colors.white54, size: 22),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _row(List<String> digits) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: digits.map((d) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: _digit(d),
        );
      }).toList(),
    );
  }

  Widget _digit(String d) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => onKey(d),
        child: Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.07),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white12),
          ),
          alignment: Alignment.center,
          child: Text(d,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w600)),
        ),
      ),
    );
  }
}
