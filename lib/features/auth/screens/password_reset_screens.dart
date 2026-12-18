import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart' show kTouchUi;
import '../data/auth_repository.dart';
import '../widgets/auth_ui.dart';

/// [sentence] is translated and holds `{email}`, drawn bold.
TextSpan _withEmail(String sentence, String email, String fallback) => email.isEmpty
    ? TextSpan(text: fallback)
    : TextSpan(
        children: placeholderSpans(sentence, {
        'email': TextSpan(text: email, style: authText(size: 15, weight: FontWeight.w600)),
      }));

/// (auth)/forgot-password/page.jsx — step 1 of 3.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _email = TextEditingController();
  bool _loading = false;
  String? _alert;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    if (email.isEmpty) {
      setState(() => _error = 'Enter your email.');
      return;
    }
    if (!emailPattern.hasMatch(email)) {
      setState(() => _error = 'Enter a valid email, like you@company.com.');
      return;
    }
    setState(() {
      _error = null;
      _alert = null;
      _loading = true;
    });
    try {
      await ref.read(authRepositoryProvider).forgotPassword(email);
      if (!mounted) return;
      showToast(context, 'Password reset code has been sent to your email!'.tr);
      context.go(Uri(path: '/verify-reset-password', queryParameters: {'email': email}).toString());
    } on ApiException catch (e) {
      if (mounted) setState(() => _alert = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthShell(
      topHint: 'Remember your password?'.tr,
      topLinkLabel: 'Sign in'.tr,
      topLinkPath: '/login',
      child: AuthForm(children: [
        FormHead(
          title: 'Forgot your password?'.tr,
          subtitle: 'Enter your email and we’ll send you a 6-digit code to reset it.'.tr,
        ),
        AuthAlert(_alert),
        AuthField(
          label: 'Email'.tr,
          controller: _email,
          hint: 'you@company.com',
          error: _error,
          enabled: !_loading,
          autofocus: !kTouchUi, // Phones: no keyboard popping up on arrival.
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          onChanged: (_) => setState(() {
            _error = null;
            _alert = null;
          }),
          onSubmitted: (_) => _submit(),
        ),
        AuthSubmitButton(label: 'Send reset code'.tr, loadingLabel: 'Sending code…'.tr, loading: _loading, onPressed: _submit),
        FormFoot(text: 'Remember your password?'.tr, linkLabel: 'Sign in'.tr, onTap: () => context.go('/login')),
      ]),
    );
  }
}

/// (auth)/verify-reset-password/page.jsx — step 2 of 3.
class VerifyResetCodeScreen extends ConsumerStatefulWidget {
  const VerifyResetCodeScreen({super.key, required this.email});

  final String email;

  @override
  ConsumerState<VerifyResetCodeScreen> createState() => _VerifyResetCodeScreenState();
}

class _VerifyResetCodeScreenState extends ConsumerState<VerifyResetCodeScreen> {
  final _otp = GlobalKey<OtpInputState>();
  String _code = '';
  bool _loading = false;
  bool _resending = false;
  String? _alert;

  Future<void> _submit() async {
    if (_code.length != 6) {
      setState(() => _alert = 'Enter the 6-digit code from your email.');
      return;
    }
    setState(() {
      _alert = null;
      _loading = true;
    });
    try {
      await ref.read(authRepositoryProvider).verifyResetCode(widget.email, _code);
      if (!mounted) return;
      showToast(context, 'Code verified!'.tr);
      context.go(Uri(path: '/reset-password', queryParameters: {'email': widget.email, 'code': _code}).toString());
    } on ApiException catch (e) {
      if (mounted) setState(() => _alert = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resend() async {
    setState(() {
      _alert = null;
      _resending = true;
    });
    try {
      await ref.read(authRepositoryProvider).forgotPassword(widget.email);
      if (!mounted) return;
      _otp.currentState?.clear();
      showToast(context, 'A new verification code has been sent to your email!'.tr);
    } on ApiException catch (e) {
      if (mounted) setState(() => _alert = e.message);
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _loading || _resending;
    return AuthShell(
      topHint: 'Remember your password?'.tr,
      topLinkLabel: 'Sign in'.tr,
      topLinkPath: '/login',
      child: AuthForm(children: [
        FormHead(
          title: 'Check your email'.tr,
          subtitleSpan: _withEmail('Enter the 6-digit reset code we sent to {email}.'.tr, widget.email,
              'Enter the 6-digit reset code we sent to your email.'.tr),
        ),
        AuthAlert(_alert),
        OtpInput(
          key: _otp,
          enabled: !busy,
          onChanged: (v) => setState(() {
            _code = v;
            _alert = null;
          }),
        ),
        AuthSubmitButton(label: 'Verify code'.tr, loadingLabel: 'Verifying…'.tr, loading: _loading, disabled: busy, onPressed: _submit),
        FormFoot(text: 'Didn’t get the code?'.tr, linkLabel: _resending ? 'Sending…'.tr : 'Resend'.tr, onTap: busy ? null : _resend),
        Center(child: AuthLink('Use a different email'.tr, onTap: () => context.go('/forgot-password'))),
      ]),
    );
  }
}

/// (auth)/reset-password/page.jsx — step 3 of 3.
class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key, required this.email, required this.code});

  final String email;
  final String code;

  @override
  ConsumerState<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _loading = false;
  String? _alert;
  Map<String, String> _errors = {};

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final next = <String, String>{};
    if (_password.text.isEmpty) {
      next['password'] = 'Enter a new password.'.tr;
    } else if (_password.text.length < 8) {
      next['password'] = 'Use at least 8 characters.'.tr;
    }
    if (_confirm.text != _password.text) next['confirm'] = 'Passwords don’t match.'.tr;
    setState(() {
      _errors = next;
      _alert = null;
    });
    if (next.isNotEmpty) return;

    setState(() => _loading = true);
    try {
      await ref
          .read(authRepositoryProvider)
          .resetPasswordWithCode(email: widget.email, code: widget.code, password: _password.text);
      if (!mounted) return;
      showToast(context, 'Password reset successfully!'.tr);
      context.go('/login');
    } on ApiException catch (e) {
      if (mounted) setState(() => _alert = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthShell(
      topHint: 'Remember your password?'.tr,
      topLinkLabel: 'Sign in'.tr,
      topLinkPath: '/login',
      child: AuthForm(children: [
        FormHead(
          title: 'Set a new password'.tr,
          subtitleSpan: _withEmail('Choose a new password for {email}.'.tr, widget.email,
              'Choose a new password for your account.'.tr),
        ),
        AuthAlert(_alert),
        AuthField(
          label: 'New password'.tr,
          controller: _password,
          password: true,
          hint: 'At least 8 characters'.tr,
          helper: 'Must be at least 8 characters.'.tr,
          error: _errors['password'],
          enabled: !_loading,
          autofocus: !kTouchUi, // Phones: no keyboard popping up on arrival.
          autofillHints: const [AutofillHints.newPassword],
        ),
        AuthField(
          label: 'Confirm new password'.tr,
          controller: _confirm,
          password: true,
          hint: 'Type it again'.tr,
          error: _errors['confirm'],
          enabled: !_loading,
          autofillHints: const [AutofillHints.newPassword],
          onSubmitted: (_) => _submit(),
        ),
        AuthSubmitButton(label: 'Reset password'.tr, loadingLabel: 'Saving password…'.tr, loading: _loading, onPressed: _submit),
        FormFoot(text: 'Remember your password?'.tr, linkLabel: 'Sign in'.tr, onTap: () => context.go('/login')),
      ]),
    );
  }
}
