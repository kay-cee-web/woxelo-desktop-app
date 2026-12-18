import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart' show kTouchUi;
import '../data/auth_repository.dart';
import '../widgets/auth_ui.dart';

/// (auth)/signup/page.js.
class SignupScreen extends ConsumerStatefulWidget {
  const SignupScreen({super.key});

  @override
  ConsumerState<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends ConsumerState<SignupScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _license = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  String? _alert;
  Map<String, String> _errors = {};

  @override
  void dispose() {
    for (final c in [_name, _email, _license, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  bool _validate() {
    final next = <String, String>{};
    if (_name.text.trim().isEmpty) next['name'] = 'Enter your name.'.tr;
    final email = _email.text.trim();
    if (email.isEmpty) {
      next['email'] = 'Enter your email.'.tr;
    } else if (!emailPattern.hasMatch(email)) {
      next['email'] = 'Enter a valid email, like you@company.com.'.tr;
    }
    if (_license.text.trim().isEmpty) next['license'] = 'Enter your license code.'.tr;
    if (_password.text.isEmpty) {
      next['password'] = 'Create a password.'.tr;
    } else if (_password.text.length < 8) {
      next['password'] = 'Use at least 8 characters.'.tr;
    }
    setState(() => _errors = next);
    return next.isEmpty;
  }

  Future<void> _submit() async {
    setState(() => _alert = null);
    if (!_validate()) return;
    setState(() => _loading = true);
    final email = _email.text.trim();
    try {
      final userId = await ref.read(authRepositoryProvider).register(
            name: _name.text.trim(),
            email: email,
            password: _password.text,
            licenseCode: _license.text.trim(),
          );
      if (!mounted) return;
      showToast(context, 'Account created successfully!'.tr);
      context.go(Uri(path: '/verify-code', queryParameters: {
        'email': email,
        if (userId != null) 'userId': '$userId',
      }).toString());
    } on ApiException catch (e) {
      if (mounted) setState(() => _alert = e.message);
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
      topHint: 'Already have an account?'.tr,
      topLinkLabel: 'Sign in'.tr,
      topLinkPath: '/login',
      legal: true,
      child: AuthForm(children: [
        FormHead(title: 'Create your account'.tr, subtitle: 'Start building your website, app or funnel with AI.'.tr),
        AuthAlert(_alert),
        SocialAuthButtons(enabled: !_loading, onError: (m) => setState(() => _alert = m)),
        AuthDivider('or sign up with email'.tr),
        AuthField(
          label: 'Full name'.tr,
          controller: _name,
          hint: 'Your full name'.tr,
          error: _errors['name'],
          enabled: !_loading,
          autofocus: !kTouchUi, // Phones: no keyboard popping up on arrival.
          autofillHints: const [AutofillHints.name],
          onChanged: (_) => _clear('name'),
        ),
        AuthField(
          label: 'Email'.tr,
          controller: _email,
          hint: 'you@company.com',
          error: _errors['email'],
          enabled: !_loading,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          onChanged: (_) => _clear('email'),
        ),
        AuthField(
          label: 'License code'.tr,
          controller: _license,
          hint: 'Your license code'.tr,
          helper: 'A valid license code is required to create an account.'.tr,
          error: _errors['license'],
          enabled: !_loading,
          onChanged: (_) => _clear('license'),
        ),
        AuthField(
          label: 'Password'.tr,
          controller: _password,
          password: true,
          hint: 'At least 8 characters'.tr,
          error: _errors['password'],
          enabled: !_loading,
          autofillHints: const [AutofillHints.newPassword],
          onChanged: (_) => _clear('password'),
          onSubmitted: (_) => _submit(),
        ),
        AuthSubmitButton(label: 'Create account'.tr, loadingLabel: 'Creating account…'.tr, loading: _loading, onPressed: _submit),
        FormFoot(text: 'Already have an account?'.tr, linkLabel: 'Sign in'.tr, onTap: () => context.go('/login')),
      ]),
    );
  }
}
