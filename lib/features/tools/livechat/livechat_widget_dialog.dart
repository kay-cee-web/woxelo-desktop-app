import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, TwButton, twText;
import 'livechat_api.dart';
import 'livechat_ui.dart';

/// CreateLiveChatWidgetModal.jsx: the right-hand panel that creates a widget
/// (POST /live-chats) or edits one (PUT /live-chats/{id}). Resolves to the
/// success message once saved, null when cancelled.
///
/// The web passes the `websites` list in as `projects` but never reads it;
/// the desktop does the same.
Future<String?> showLiveChatWidgetDialog(BuildContext context, {LiveChatWidget? editData, List<Object?> projects = const []}) {
  return showLcDialog<String>(
    context,
    alignment: Alignment.topRight,
    padding: const EdgeInsets.only(top: 80),
    builder: (_) => LiveChatWidgetDialog(editData: editData),
  );
}

class LiveChatWidgetDialog extends ConsumerStatefulWidget {
  const LiveChatWidgetDialog({super.key, this.editData});

  final LiveChatWidget? editData;

  @override
  ConsumerState<LiveChatWidgetDialog> createState() => _LiveChatWidgetDialogState();
}

class _LiveChatWidgetDialogState extends ConsumerState<LiveChatWidgetDialog> {
  late final _url = TextEditingController(text: widget.editData?.url ?? '');
  late final _name = TextEditingController(text: widget.editData?.name ?? '');
  late final _email = TextEditingController(text: widget.editData?.email ?? '');
  late int _status = widget.editData == null ? 1 : (widget.editData!.status == 'Active' ? 1 : 0);
  bool _loading = false;

  bool get _isEditing => widget.editData != null;

  @override
  void dispose() {
    _url.dispose();
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading) return;
    if (_url.text.isEmpty) {
      showToast(context, 'Please enter or select a website URL.'.tr, error: true);
      return;
    }
    if (_name.text.trim().isEmpty) {
      showToast(context, 'Please enter your brand name.'.tr, error: true);
      return;
    }
    if (_email.text.trim().isEmpty) {
      showToast(context, 'Please enter your brand email.'.tr, error: true);
      return;
    }

    setState(() => _loading = true);
    lcSetBusy(context, true);
    final payload = {'website': _url.text, 'name': _name.text, 'email': _email.text, 'status': _status};
    try {
      final api = ref.read(liveChatApiProvider);
      if (_isEditing) {
        await api.updateLiveChat(widget.editData!.id, payload);
      } else {
        await api.createLiveChat(payload);
      }
      if (!mounted) return;
      lcSetBusy(context, false);
      Navigator.of(context).pop(
          _isEditing ? 'Live chat widget updated successfully!'.tr : 'Live chat widget created successfully!'.tr);
      return;
    } on LcHttpError catch (err) {
      final statusErr = err.errors?['status'];
      final message = err.str('error') ??
          (statusErr is List && statusErr.isNotEmpty ? lcStr(statusErr.first) : null) ??
          err.str('message') ??
          lcStr(err.message) ??
          'Something went wrong. Please try again.'.tr;
      if (mounted) showToast(context, message, error: true);
    }
    if (mounted) {
      lcSetBusy(context, false);
      setState(() => _loading = false);
    }
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text,
            style: twText(14, weight: FontWeight.w600, color: context.isDark ? Tw.gray300 : Tw.gray700)),
      );

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final maxH = MediaQuery.sizeOf(context).height - 80;
    return LcDialogCard(
      width: 672,
      radius: 0,
      maxHeight: maxH,
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          // Header
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: dark ? Tw.gray700 : Tw.gray200))),
            child: Text(
              _isEditing
                  ? 'Edit Live Chat Widget'.tr
                  : 'Comprehensive Visitor Engagement: Monitor, \nTrack, and Interact with Your Website Visitors'.tr,
              style: twText(24, lineHeight: 33, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900),
            ),
          ),
          // Body
          Padding(
            padding: const EdgeInsets.all(32),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(
                _isEditing
                    ? 'Update your live chat widget details below.'.tr
                    : 'Create Livechat Widget To Stay Connected: Real-Time Visitor Monitoring and Live Chat to Enhance User Experience and Drive Engagement'.tr,
                style: twText(16, lineHeight: 26, color: dark ? Tw.gray300 : Tw.gray600),
              ),
              const SizedBox(height: 32),
              _label('Website URL'.tr),
              LcInput(
                controller: _url,
                autofocus: true,
                placeholder: 'https://yoursite.com',
                prefixIcon: LucideIcons.globe,
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 20),
              _label("What's your brand name?".tr),
              LcInput(controller: _name, placeholder: 'Example'.tr, onSubmitted: (_) => _submit()),
              const SizedBox(height: 20),
              _label("What's your brand email?".tr),
              LcInput(controller: _email, placeholder: 'support@example.com', onSubmitted: (_) => _submit()),
              const SizedBox(height: 20),
              _label('Status'.tr),
              Row(children: [
                LcSwitch(value: _status == 1, onChanged: (v) => setState(() => _status = v ? 1 : 0)),
                const SizedBox(width: 12),
                Text(_status == 1 ? 'Active'.tr : 'Inactive'.tr,
                    style: twText(14,
                        weight: FontWeight.w500,
                        color: _status == 1 ? (dark ? Lc.green400 : Lc.green600) : (dark ? Tw.gray500 : Tw.gray400))),
              ]),
              const SizedBox(height: 20),
              Container(height: 1, color: dark ? Tw.gray800 : Tw.gray100),
              const SizedBox(height: 24),
              Row(children: [
                TwButton(
                  onTap: _loading ? null : _submit,
                  disabledOpacity: .6,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                  color: Tw.primary600,
                  hoverColor: Tw.primary700,
                  shadow: Tw.shadowSm,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (_loading) ...[const LcSpinner(size: 16), const SizedBox(width: 8)],
                    Text(
                      _loading ? (_isEditing ? 'Saving...'.tr : 'Creating...'.tr) : (_isEditing ? 'Save Changes'.tr : 'Create'.tr),
                      style: twText(14, weight: FontWeight.w600, color: Tw.white),
                    ),
                  ]),
                ),
                const SizedBox(width: 12),
                TwButton(
                  onTap: _loading ? null : () => Navigator.of(context).pop(),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                  color: dark ? Tw.gray800 : Tw.gray100,
                  hoverColor: dark ? Tw.gray700 : Tw.gray200,
                  child: Text('Cancel'.tr,
                      style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700)),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}
