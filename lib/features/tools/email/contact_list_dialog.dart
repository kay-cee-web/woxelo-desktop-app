import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../projects/widgets/react_project_card.dart' show Tw;
import 'email_api.dart';
import 'email_widgets.dart';

/// contact-lists/CreateListModal.jsx: the `max-w-md rounded-md` panel
/// top-right for creating or editing a subscriber list. Resolves true once
/// saved.
Future<bool> showContactListDialog(BuildContext context, {EmailRow? editing}) async {
  final saved = await showEmailDialog<bool>(
    context,
    alignment: Alignment.topRight,
    padding: const EdgeInsets.all(8),
    builder: (_) => ContactListDialog(editing: editing),
  );
  return saved ?? false;
}

class ContactListDialog extends ConsumerStatefulWidget {
  const ContactListDialog({super.key, this.editing});

  final EmailRow? editing;

  @override
  ConsumerState<ContactListDialog> createState() => _ContactListDialogState();
}

class _ContactListDialogState extends ConsumerState<ContactListDialog> {
  late final _name = TextEditingController(text: _pick('name'));
  late final _description = TextEditingController(text: _pick('description'));

  /// The web's initialiser picks 'active' whatever the list's status was.
  String _status = 'active';
  String? _nameError;
  bool _loading = false;
  bool _closing = false;

  bool get _isEditing => widget.editing != null;

  String _pick(String key) {
    final v = widget.editing?[key];
    return jsTruthy(v) ? jsToString(v) : '';
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading || _closing) return;
    if (_name.text.trim().isEmpty) {
      setState(() => _nameError = 'List name is required'.tr);
      return;
    }
    setState(() => _loading = true);
    setEmailDialogBusy(context, true);
    final api = ref.read(emailApiProvider);
    String? message;
    String? error;
    try {
      message = _isEditing
          ? await api.updateContactList(widget.editing!['id'],
              name: _name.text, description: _description.text, status: _status)
          : await api.createContactList(name: _name.text, description: _description.text, status: _status);
    } on ApiException catch (e) {
      error = e.message;
    }
    if (!mounted) return;
    setEmailDialogBusy(context, false);
    setState(() => _loading = false);
    if (error != null) {
      showToast(context, error.isNotEmpty ? error : (_isEditing ? 'Failed to update list.'.tr : 'Failed to create list.'.tr), error: true);
      return;
    }
    showToast(context, message ?? (_isEditing ? 'List updated successfully!'.tr : 'List created successfully!'.tr));
    _closing = true;
    await Future<void>.delayed(const Duration(seconds: 1));
    if (mounted) Navigator.of(context).pop(true);
  }

  void _cancel() {
    if (_loading) return;
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    return EmailModalCard(
      width: 448,
      radius: 6,
      maxHeight: MediaQuery.sizeOf(context).height - 16,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        EmailModalHeader(
          icon: LucideIcons.users,
          iconBg: Tw.blue50,
          iconBgDark: tw(Tw.blue900, .3),
          iconFg: Ec.blue600,
          iconFgDark: Ec.blue400,
          title: _isEditing ? 'Edit List'.tr : 'Create List'.tr,
          subtitle: _isEditing ? 'Update your subscriber list details'.tr : 'Build and organize your subscriber list'.tr,
          onClose: _loading ? null : _cancel,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            EmailLabel('Name'.tr, required: true),
            EmailInput(
              controller: _name,
              placeholder: 'e.g. Newsletter Subscribers'.tr,
              enabled: !_loading,
              error: _nameError?.isNotEmpty ?? false,
              onChanged: (_) {
                if (_nameError?.isNotEmpty ?? false) setState(() => _nameError = '');
              },
              onSubmitted: (_) => _submit(),
            ),
            EmailFieldError(_nameError),
            const SizedBox(height: 16),
            EmailLabel('Description'.tr),
            EmailInput(
              controller: _description,
              placeholder: 'Describe the purpose of this list...'.tr,
              lines: 4,
              enabled: !_loading,
            ),
            const SizedBox(height: 16),
            EmailLabel('Status'.tr),
            EmailSelect(
              value: _status,
              enabled: !_loading,
              options: [EmailOption('active', 'Active'.tr), EmailOption('inactive', 'Inactive'.tr)],
              onChanged: (v) => setState(() => _status = v),
            ),
            const SizedBox(height: 16),
            EmailModalActions(
              loading: _loading,
              submitLabel: _loading
                  ? (_isEditing ? 'Saving…'.tr : 'Creating…'.tr)
                  : (_isEditing ? 'Save Changes'.tr : 'Create'.tr),
              onSubmit: _submit,
              onCancel: _loading ? null : _cancel,
            ),
          ]),
        ),
      ]),
    );
  }
}
