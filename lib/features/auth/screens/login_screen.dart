import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart' show kTouchUi;
import '../auth_controller.dart';
import '../widgets/auth_ui.dart';

/// (auth)/login/page.js.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  // Phone apps stay signed in unless told otherwise; desktop matches the web.
  bool _remember = kTouchUi;
  bool _loading = false;
  String? _alert;
  Map<String, String> _errors = {};

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  bool _validate() {
    final next = <String, String>{};
    final email = _email.text.trim();
    if (email.isEmpty) {
      next['email'] = 'Enter your email.'.tr;
    } else if (!emailPattern.hasMatch(email)) {
      next['email'] = 'Enter a valid email, like you@company.com.'.tr;
    }
    if (_password.text.isEmpty) next['password'] = 'Enter your password.'.tr;
    setState(() => _errors = next);
    return next.isEmpty;
  }

  Future<void> _submit() async {
    setState(() => _alert = null);
    if (!_validate()) return;
    setState(() => _loading = true);
    try {
      await ref.read(authControllerProvider.notifier).login(_email.text.trim(), _password.text, remember: _remember);
      if (mounted) showToast(context, 'Login successful!'.tr);
    } on ApiException catch (e) {
      if (mounted) setState(() => _alert = e.message);
    } catch (_) {
      if (mounted) setState(() => _alert = 'An unexpected error occurred. Please try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _clear(String field) => setState(() {
        _alert = null;
        _errors = {..._errors}..remove(field);
      });

  @override
  Widget build(BuildContext context) {
    return AuthShell(
      topHint: 'New to Woxelo?'.tr,
      topLinkLabel: 'Create account'.tr,
      topLinkPath: '/signup',
      legal: true,
      child: AuthForm(children: [
        FormHead(title: 'Welcome back'.tr, subtitle: 'Sign in to keep building your projects.'.tr),
        AuthAlert(_alert),
        SocialAuthButtons(enabled: !_loading, onError: (m) => setState(() => _alert = m)),
        AuthDivider('or sign in with email'.tr),
        AuthField(
          label: 'Email'.tr,
          controller: _email,
          hint: 'you@company.com',
          error: _errors['email'],
          enabled: !_loading,
          autofocus: !kTouchUi, // Phones: no keyboard popping up on arrival.
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          onChanged: (_) => _clear('email'),
        ),
        AuthField(
          label: 'Password'.tr,
          controller: _password,
          password: true,
          hint: 'Your password'.tr,
          error: _errors['password'],
          enabled: !_loading,
          autofillHints: const [AutofillHints.password],
          onChanged: (_) => _clear('password'),
          onSubmitted: (_) => _submit(),
          labelAside: AuthLink('Forgot password?'.tr, onTap: () => context.go('/forgot-password')),
        ),
        AuthCheckbox(
          value: _remember,
          enabled: !_loading,
          label: 'Keep me signed in'.tr,
          onChanged: (v) => setState(() => _remember = v),
        ),
        AuthSubmitButton(label: 'Sign in'.tr, loadingLabel: 'Signing in…'.tr, loading: _loading, onPressed: _submit),
        FormFoot(text: 'Don’t have an account?'.tr, linkLabel: 'Create one'.tr, onTap: () => context.go('/signup')),
      ]),
    );
  }
}
