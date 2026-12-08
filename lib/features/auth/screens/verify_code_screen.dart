import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/widgets/form_widgets.dart';
import '../auth_controller.dart';
import '../data/auth_repository.dart';
import '../widgets/auth_ui.dart';

/// (auth)/verify-code/page.js: the 6-digit code sent after signup.
class VerifyCodeScreen extends ConsumerStatefulWidget {
  const VerifyCodeScreen({super.key, required this.email, this.userId});

  final String email;
  final int? userId;

  @override
  ConsumerState<VerifyCodeScreen> createState() => _VerifyCodeScreenState();
}

class _VerifyCodeScreenState extends ConsumerState<VerifyCodeScreen> {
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
      final signedIn = await ref
          .read(authControllerProvider.notifier)
          .verifySignupCode(email: widget.email, code: _code, userId: widget.userId);
      if (!mounted) return;
      showToast(context, 'Verification successful!'.tr);
      if (!signedIn) context.go('/login');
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
      final message = await ref.read(authRepositoryProvider).resendVerificationEmail(widget.email);
      if (!mounted) return;
      _otp.currentState?.clear();
      showToast(context, message ?? 'A new verification code has been sent to your email!'.tr);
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
      child: AuthForm(children: [
        FormHead(
          title: 'Verify your email'.tr,
          subtitleSpan: widget.email.isEmpty
              ? TextSpan(text: 'Enter the 6-digit code we sent to your email.'.tr)
              : TextSpan(
                  children: placeholderSpans('Enter the 6-digit code we sent to {email}.'.tr, {
                  'email': TextSpan(text: widget.email, style: authText(size: 15, weight: FontWeight.w600)),
                })),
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
        AuthSubmitButton(label: 'Verify email'.tr, loadingLabel: 'Verifying…'.tr, loading: _loading, disabled: busy, onPressed: _submit),
        FormFoot(
          text: 'Didn’t get the code?'.tr,
          linkLabel: _resending ? 'Sending…'.tr : 'Resend'.tr,
          onTap: busy ? null : _resend,
        ),
      ]),
    );
  }
}
