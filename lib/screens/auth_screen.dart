import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/budget_provider.dart';
import '../providers/language_provider.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../theme.dart';
import '../utils/ui_helper.dart';
import '../widgets/animated_widgets.dart';
import '../widgets/shaking_widget.dart';

enum AuthMode { login, register, activate }

class AuthScreen extends StatefulWidget {
  final AuthMode mode;
  const AuthScreen({super.key, this.mode = AuthMode.login});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> with SingleTickerProviderStateMixin {
  bool _isLoading = false;
  late AnimationController _entranceCtrl;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  String? _selectedGov;

  static const _governorates = [
    'Cairo', 'Giza', 'Alexandria', 'Dakahlia', 'Red Sea', 'Beheira', 'Fayoum',
    'Gharbia', 'Ismailia', 'Monufia', 'Minya', 'Qalyubia', 'New Valley', 'Sharqia',
    'Suez', 'Aswan', 'Assiut', 'Beni Suef', 'Port Said', 'Damietta', 'South Sinai',
    'Kafr El Sheikh', 'Matrouh', 'Luxor', 'Qena', 'North Sinai', 'Sohag'
  ];

  bool _rememberMe = true;
  bool _obscurePassword = true;

  int _emailShake = 0, _passShake = 0, _nameShake = 0;
  bool _emailErr = false, _passErr = false, _confirmErr = false, _nameErr = false;
  String? _errorKey;

  /// Set when a signed-in account still needs to confirm its email.
  String? _awaitingVerification;

  AuthMode get mode => widget.mode;
  bool get _needsConfirm => mode != AuthMode.login;

  @override
  void initState() {
    super.initState();
    _entranceCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..forward();
    _fadeAnim = CurvedAnimation(parent: _entranceCtrl, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero)
        .animate(CurvedAnimation(parent: _entranceCtrl, curve: Curves.easeOutCubic));

    final pending = AuthService.currentUser;
    if (pending != null && !pending.emailVerified) _awaitingVerification = pending.email;
  }

  @override
  void dispose() {
    _entranceCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  bool _validate() {
    final email = _emailCtrl.text.trim();
    setState(() {
      _errorKey = null;
      _emailErr = email.isEmpty || !email.contains('@') || !email.contains('.');
      _passErr = _passCtrl.text.length < 6;
      _confirmErr = _needsConfirm && _confirmCtrl.text != _passCtrl.text;
      _nameErr = mode == AuthMode.register && _nameCtrl.text.trim().isEmpty;
      if (_emailErr) _emailShake++;
      if (_passErr || _confirmErr) _passShake++;
      if (_nameErr) _nameShake++;
      if (_passErr) {
        _errorKey = 'auth_error_weak_password';
      } else if (_confirmErr) {
        _errorKey = 'auth_error_password_mismatch';
      } else if (mode == AuthMode.register && _selectedGov == null) {
        _errorKey = 'error_select_governorate';
      }
    });
    return !_emailErr && !_passErr && !_confirmErr && !_nameErr && _errorKey == null;
  }

  Future<void> _submit() async {
    if (_isLoading || !_validate()) return;
    setState(() => _isLoading = true);
    final budget = Provider.of<BudgetProvider>(context, listen: false);
    final email = AuthService.normalize(_emailCtrl.text);
    try {
      if (mode == AuthMode.login) {
        final user = await AuthService.signIn(email, _passCtrl.text, remember: _rememberMe);
        if (!user.emailVerified) {
          setState(() => _awaitingVerification = user.email);
        } else if (await budget.completeLogin() && mounted) {
          context.go('/dashboard');
        }
      } else {
        await AuthService.createAccount(email, _passCtrl.text);
        if (mode == AuthMode.register) {
          // Allowed before verification only for a brand-new profile; an existing profile is left untouched.
          try {
            await FirestoreService().saveUser(AppUser(
              uid: email,
              name: _nameCtrl.text.trim(),
              email: email,
              governorate: _selectedGov ?? 'Cairo',
              createdAt: DateTime.now(),
            ));
          } catch (e) {
            debugPrint('Profile create skipped: $e');
          }
        }
        setState(() => _awaitingVerification = email);
      }
    } catch (e) {
      debugPrint('Auth error: $e');
      setState(() => _errorKey = AuthService.errorKey(e));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _checkVerified() async {
    setState(() {
      _isLoading = true;
      _errorKey = null;
    });
    try {
      final ok = await Provider.of<BudgetProvider>(context, listen: false).completeLogin();
      if (!mounted) return;
      if (ok) {
        context.go('/dashboard');
      } else {
        setState(() => _errorKey = 'auth_not_verified_yet');
      }
    } catch (e) {
      setState(() => _errorKey = AuthService.errorKey(e));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _resendVerification() async {
    try {
      await AuthService.sendVerification();
      if (mounted) UIHelper.showSimplePopup(context, isSuccess: true, messageKey: 'auth_verification_resent');
    } catch (e) {
      setState(() => _errorKey = AuthService.errorKey(e));
    }
  }

  Future<void> _forgotPassword() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() {
        _emailErr = true;
        _emailShake++;
        _errorKey = 'auth_enter_email_first';
      });
      return;
    }
    try {
      await AuthService.resetPassword(email);
    } catch (e) {
      debugPrint('Reset error: $e');
    }
    // Same message whether or not the account exists, so emails can't be probed.
    if (mounted) UIHelper.showSimplePopup(context, isSuccess: true, messageKey: 'auth_reset_sent');
  }

  Future<void> _cancelVerification() async {
    await AuthService.signOut();
    setState(() {
      _awaitingVerification = null;
      _errorKey = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 600;
    return Scaffold(
      backgroundColor: kBgColor,
      body: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(isMobile ? 16 : 32),
          child: FadeTransition(
            opacity: _fadeAnim,
            child: SlideTransition(
              position: _slideAnim,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 420),
                padding: EdgeInsets.all(isMobile ? 20 : 32),
                decoration: BoxDecoration(
                  color: kSurfaceColor,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: kPrimaryColor.withOpacity(0.2)),
                  boxShadow: [BoxShadow(color: kPrimaryColor.withOpacity(0.08), blurRadius: 40)],
                ),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: _awaitingVerification != null ? _verifyPanel(isMobile) : _form(isMobile),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(IconData icon, String titleKey, String subtitleKey, bool isMobile) {
    return Column(
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.5, end: 1.0),
          duration: const Duration(milliseconds: 600),
          curve: Curves.elasticOut,
          builder: (_, v, child) => Transform.scale(scale: v, child: child),
          child: Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(color: kPrimaryColor.withOpacity(0.12), shape: BoxShape.circle),
            child: Icon(icon, color: kPrimaryColor, size: 40),
          ),
        ),
        const SizedBox(height: 20),
        Text(context.t(titleKey),
            textAlign: TextAlign.center,
            style: GoogleFonts.manrope(fontSize: isMobile ? 24 : 28, fontWeight: FontWeight.w900, color: Colors.white)),
        const SizedBox(height: 8),
        Text(context.t(subtitleKey), textAlign: TextAlign.center, style: const TextStyle(color: kSubtextColor, fontSize: 14)),
        const SizedBox(height: 28),
      ],
    );
  }

  Widget _form(bool isMobile) {
    final (icon, title, subtitle, button) = switch (mode) {
      AuthMode.login => (Icons.lock_person_rounded, 'Welcome Back', 'Sign in to continue', 'Login'),
      AuthMode.register => (Icons.person_add_alt_1_rounded, 'Create Account', 'Fill in your details below', 'Sign Up'),
      AuthMode.activate => (Icons.verified_user_rounded, 'Activate your account', 'auth_activate_subtitle', 'Activate'),
    };

    return Column(
      key: ValueKey(mode),
      mainAxisSize: MainAxisSize.min,
      children: [
        _header(icon, title, subtitle, isMobile),
        if (mode == AuthMode.register) ...[
          ShakingWidget(
            shakeCount: _nameShake,
            child: TextField(
              controller: _nameCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: _inputDeco(context.t('Full Name'), Icons.person_outline, _nameErr),
            ),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            value: _selectedGov,
            dropdownColor: kSurfaceColor,
            style: const TextStyle(color: Colors.white),
            decoration: _inputDeco('Governorate (المحافظة)', Icons.location_on_outlined, false),
            items: _governorates.map((g) => DropdownMenuItem(value: g, child: Text(g))).toList(),
            onChanged: (val) => setState(() => _selectedGov = val),
          ),
          const SizedBox(height: 16),
        ],
        ShakingWidget(
          shakeCount: _emailShake,
          child: TextField(
            controller: _emailCtrl,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            style: const TextStyle(color: Colors.white),
            decoration: _inputDeco(context.t('Email Address'), Icons.email_outlined, _emailErr),
          ),
        ),
        const SizedBox(height: 16),
        ShakingWidget(
          shakeCount: _passShake,
          child: TextField(
            controller: _passCtrl,
            obscureText: _obscurePassword,
            autofillHints: [mode == AuthMode.login ? AutofillHints.password : AutofillHints.newPassword],
            onSubmitted: (_) => mode == AuthMode.login ? _submit() : null,
            style: const TextStyle(color: Colors.white),
            decoration: _inputDeco(
              context.t(mode == AuthMode.login ? 'Password' : 'New password (6+ characters)'),
              Icons.lock_outline,
              _passErr,
              suffix: IconButton(
                icon: Icon(_obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: kSubtextColor, size: 20),
                onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
          ),
        ),
        if (_needsConfirm) ...[
          const SizedBox(height: 16),
          TextField(
            controller: _confirmCtrl,
            obscureText: _obscurePassword,
            onSubmitted: (_) => _submit(),
            style: const TextStyle(color: Colors.white),
            decoration: _inputDeco(context.t('Confirm password'), Icons.lock_reset_rounded, _confirmErr),
          ),
        ],
        if (mode == AuthMode.login) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              SizedBox(
                height: 24,
                width: 24,
                child: Checkbox(
                  value: _rememberMe,
                  activeColor: kPrimaryColor,
                  onChanged: (v) => setState(() => _rememberMe = v ?? false),
                ),
              ),
              const SizedBox(width: 8),
              Text(context.t('Remember Me'), style: const TextStyle(color: kSubtextColor, fontSize: 13)),
              const Spacer(),
              TextButton(
                onPressed: _isLoading ? null : _forgotPassword,
                child: Text(context.t('Forgot password?'), style: const TextStyle(color: kPrimaryColor, fontSize: 13)),
              ),
            ],
          ),
        ],
        _errorBox(),
        const SizedBox(height: 20),
        _primaryButton(context.t(button), _submit),
        const SizedBox(height: 12),
        if (mode != AuthMode.login)
          _linkButton(context.t('Already have an account? Login'), '/login')
        else ...[
          _linkButton(context.t("Don't have an account? Sign Up"), '/register'),
          _linkButton(context.t('Had an account before the update? Activate it'), '/activate'),
        ],
      ],
    );
  }

  Widget _verifyPanel(bool isMobile) {
    return Column(
      key: const ValueKey('verify'),
      mainAxisSize: MainAxisSize.min,
      children: [
        _header(Icons.mark_email_unread_rounded, 'Confirm your email', 'auth_verify_subtitle', isMobile),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: kPrimaryColor.withOpacity(0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: kPrimaryColor.withOpacity(0.25)),
          ),
          child: Text(_awaitingVerification ?? '',
              textDirection: TextDirection.ltr, style: const TextStyle(color: kPrimaryColor, fontWeight: FontWeight.w700)),
        ),
        const SizedBox(height: 12),
        Text(context.t('auth_verify_spam_hint'), textAlign: TextAlign.center, style: const TextStyle(color: kSubtextColor, fontSize: 12)),
        _errorBox(),
        const SizedBox(height: 20),
        _primaryButton(context.t("I've confirmed — continue"), _checkVerified),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextButton(
              onPressed: _isLoading ? null : _resendVerification,
              child: Text(context.t('Resend link'), style: const TextStyle(color: kPrimaryColor)),
            ),
            const Text('·', style: TextStyle(color: kSubtextColor)),
            TextButton(
              onPressed: _isLoading ? null : _cancelVerification,
              child: Text(context.t('Use another account'), style: const TextStyle(color: kSubtextColor)),
            ),
          ],
        ),
      ],
    );
  }

  Widget _errorBox() {
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      child: _errorKey == null
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.redAccent.withOpacity(0.35)),
                ),
                child: Row(children: [
                  const Icon(Icons.error_outline_rounded, color: Colors.redAccent, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(context.t(_errorKey!),
                        style: const TextStyle(color: Colors.redAccent, fontSize: 13, fontWeight: FontWeight.w600)),
                  ),
                ]),
              ),
            ),
    );
  }

  Widget _primaryButton(String label, VoidCallback onPressed) {
    return AnimatedButton(
      onPressed: _isLoading ? null : onPressed,
      child: SizedBox(
        width: double.infinity,
        height: 54,
        child: ElevatedButton(
          onPressed: _isLoading ? null : onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: kPrimaryColor,
            foregroundColor: Colors.black,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            elevation: 0,
          ),
          child: _isLoading
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: Colors.black, strokeWidth: 2.5))
              : Text(label, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
        ),
      ),
    );
  }

  Widget _linkButton(String label, String route) {
    return TextButton(
      onPressed: () => context.go(route),
      child: Text(label, textAlign: TextAlign.center, style: TextStyle(color: kPrimaryColor.withOpacity(0.85), fontSize: 14)),
    );
  }

  InputDecoration _inputDeco(String label, IconData icon, bool isError, {Widget? suffix}) {
    return InputDecoration(
      labelText: label,
      suffixIcon: suffix,
      prefixIcon: Icon(icon, color: isError ? Colors.redAccent : kSubtextColor),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: isError ? Colors.redAccent : Colors.white12),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: isError ? Colors.redAccent : kPrimaryColor),
      ),
      labelStyle: TextStyle(color: isError ? Colors.redAccent : kSubtextColor),
    );
  }
}
