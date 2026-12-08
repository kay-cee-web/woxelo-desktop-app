import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../projects/widgets/react_project_card.dart' show Tw;
import 'email_api.dart';
import 'email_widgets.dart';

/// mail-accounts/CreateMailAccountModal.jsx: the `max-w-lg` panel top-right
/// for creating or editing an SMTP account. Resolves true once saved.
Future<bool> showMailAccountDialog(BuildContext context, {EmailRow? editing}) async {
  final saved = await showEmailDialog<bool>(
    context,
    alignment: Alignment.topRight,
    builder: (_) => MailAccountDialog(editing: editing),
  );
  return saved ?? false;
}

class MailAccountDialog extends ConsumerStatefulWidget {
  const MailAccountDialog({super.key, this.editing});

  final EmailRow? editing;

  @override
  ConsumerState<MailAccountDialog> createState() => _MailAccountDialogState();
}

class _MailAccountDialogState extends ConsumerState<MailAccountDialog> {
  late final EmailRow? _initial = widget.editing;
  late final _host = TextEditingController(text: _pick('host'));
  late final _username = TextEditingController(text: _pick('username'));
  late final _password = TextEditingController(text: _pick('password'));
  late final _port = TextEditingController(text: _pick('port'));
  late final _senderEmail = TextEditingController(text: _pick('senderemail'));
  late final _senderName = TextEditingController(text: _pick('sendername'));
  late String _encryption = _pick('encryption_type', 'tls');
  late String _status = _pick('status', 'active');

  Map<String, String> _errors = {};
  bool _loading = false;
  bool _closing = false;

  bool get _isEditing => _initial != null;

  /// `initialData?.key || fallback`.
  String _pick(String key, [String fallback = '']) {
    final v = _initial?[key];
    return jsTruthy(v) ? jsToString(v) : fallback;
  }

  @override
  void dispose() {
    for (final c in [_host, _username, _password, _port, _senderEmail, _senderName]) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, String> _validate() => {
        if (_host.text.trim().isEmpty) 'host': 'Host is required'.tr,
        if (_username.text.trim().isEmpty) 'username': 'Username is required'.tr,
        // password only required on create
        if (!_isEditing && _password.text.trim().isEmpty) 'password': 'Password is required'.tr,
        if (_port.text.trim().isEmpty) 'port': 'Port is required'.tr,
        if (_senderEmail.text.trim().isEmpty) 'sender_email': 'Sender email is required'.tr,
        if (_senderName.text.trim().isEmpty) 'sender_name': 'Sender name is required'.tr,
      };

  void _clearError(String key) {
    if (_errors[key]?.isNotEmpty ?? false) setState(() => _errors = {..._errors, key: ''});
  }

  Future<void> _submit() async {
    if (_loading || _closing) return;
    final errs = _validate();
    if (errs.isNotEmpty) {
      setState(() => _errors = errs);
      return;
    }
    setState(() => _loading = true);
    setEmailDialogBusy(context, true);
    final form = MailAccountForm(
      host: _host.text,
      username: _username.text,
      password: _password.text,
      port: _port.text,
      encryptionType: _encryption,
      senderEmail: _senderEmail.text,
      senderName: _senderName.text,
      status: _status,
    );
    final api = ref.read(emailApiProvider);
    String? message;
    String? error;
    try {
      message = _isEditing ? await api.updateMailAccount(_initial!['id'], form) : await api.createMailAccount(form);
    } on ApiException catch (e) {
      error = e.message;
    }
    if (!mounted) return;
    setEmailDialogBusy(context, false);
    setState(() => _loading = false);
    if (error != null) {
      showToast(context, error.isNotEmpty
              ? error
              : (_isEditing ? 'Failed to update mail account.'.tr : 'Failed to create mail account.'.tr),
          error: true);
      return;
    }
    showToast(context, message ??
        (_isEditing ? 'Mail account updated successfully!'.tr : 'Mail account created successfully!'.tr));
    // The web closes a second after the toast.
    _closing = true;
    await Future<void>.delayed(const Duration(seconds: 1));
    if (mounted) Navigator.of(context).pop(true);
  }

  void _cancel() {
    if (_loading) return;
    Navigator.of(context).maybePop();
  }

  Widget _field(String key, String label, TextEditingController c, String placeholder, {bool password = false, String? aside}) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      EmailLabel(label, aside: aside),
      EmailInput(
        controller: c,
        placeholder: placeholder,
        password: password,
        enabled: !_loading,
        error: _errors[key]?.isNotEmpty ?? false,
        onChanged: (_) => _clearError(key),
        onSubmitted: (_) => _submit(),
      ),
      EmailFieldError(_errors[key]),
    ]);
  }

  Widget _select(String label, String value, List<EmailOption> options, ValueChanged<String> onChanged) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      EmailLabel(label),
      EmailSelect(value: value, options: options, enabled: !_loading, onChanged: onChanged),
    ]);
  }

  Widget _pair(Widget a, Widget b) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: a),
        const SizedBox(width: 16),
        Expanded(child: b),
      ]);

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height - 32;
    return EmailModalCard(
      width: 512,
      maxHeight: height,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        EmailModalHeader(
          icon: LucideIcons.server,
          iconBg: Tw.primary50,
          iconBgDark: tw(Tw.primary900, .3),
          iconFg: Tw.primary600,
          iconFgDark: Tw.primary400,
          title: _isEditing ? 'Edit Mail Account'.tr : 'Create Mail Account'.tr,
          subtitle: _isEditing ? 'Update your SMTP account details'.tr : 'Set up a new SMTP email account'.tr,
          onClose: _loading ? null : _cancel,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _pair(
              _field('host', 'Host'.tr, _host, 'smtp.gmail.com'),
              _field('port', 'Port'.tr, _port, '587'),
            ),
            const SizedBox(height: 24),
            _field('username', 'Username'.tr, _username, 'username'.tr),
            const SizedBox(height: 24),
            _field('password', 'Password'.tr, _password, '••••••••',
                password: true, aside: _isEditing ? '(leave blank to keep current)'.tr : null),
            const SizedBox(height: 24),
            _pair(
              _select('Encryption Type'.tr, _encryption, [
                EmailOption('tls', 'TLS'),
                EmailOption('ssl', 'SSL'),
                EmailOption('none', 'None'.tr),
              ], (v) => setState(() => _encryption = v)),
              _select('Status'.tr, _status, [
                EmailOption('active', 'Active'.tr),
                EmailOption('inactive', 'Inactive'.tr),
              ], (v) => setState(() => _status = v)),
            ),
            const SizedBox(height: 24),
            _pair(
              _field('sender_email', 'Sender Email'.tr, _senderEmail, 'noreply@company.com'),
              _field('sender_name', 'Sender Name'.tr, _senderName, 'Company Name'.tr),
            ),
            const SizedBox(height: 24),
            EmailModalActions(
              loading: _loading,
              submitLabel: _loading
                  ? (_isEditing ? 'Saving…'.tr : 'Creating…'.tr)
                  : (_isEditing ? 'Save Changes'.tr : 'Create Account'.tr),
              onSubmit: _submit,
              onCancel: _loading ? null : _cancel,
            ),
          ]),
        ),
      ]),
    );
  }
}
