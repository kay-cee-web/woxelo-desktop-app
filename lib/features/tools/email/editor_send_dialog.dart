import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart';
import '../../content/blog/blog_form_widgets.dart' show BlogDateTimeField;
import '../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, twText;
import 'email_api.dart';
import 'email_html_view.dart';
import 'email_pages_api.dart';
import 'email_widgets.dart';

/// The email editor's "Send Email Campaign" / "Schedule Email Campaign" modal
/// (index.html `#kayceeEditor_aBTN_modal` + script.js): mail account,
/// recipients (typed addresses — one per line, counted and listed as you type
/// — or an existing list), subject with "Generate Subject", and the schedule
/// time when scheduling. Sends to /email-campaigns/update-send-template with
/// status 4. Resolves to the server's success message once sent (null when
/// cancelled), for the page to toast over itself as the web does.
Future<String?> showEditorSendDialog(
  BuildContext context, {
  required String slug,
  required String body,
  required EditorCampaign data,
  required bool schedule,
}) =>
    showEmailDialog<String>(
      context,
      barrierColor: const Color(0x80000000),
      builder: (_) => EditorSendDialog(slug: slug, body: body, data: data, schedule: schedule),
    );

/// The addresses in the textarea: trimmed lines that contain `@`.
List<String> parseRecipientEmails(String text) =>
    text.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty && e.contains('@')).toList();

class EditorSendDialog extends ConsumerStatefulWidget {
  const EditorSendDialog({super.key, required this.slug, required this.body, required this.data, required this.schedule});

  final String slug;
  final String body;
  final EditorCampaign data;
  final bool schedule;

  @override
  ConsumerState<EditorSendDialog> createState() => _EditorSendDialogState();
}

class _EditorSendDialogState extends ConsumerState<EditorSendDialog> {
  String _smtp = '';
  bool _manual = true;
  bool _useList = false;
  final _emails = TextEditingController();
  String _list = '';
  late final _subject = TextEditingController(
      text: jsTruthy(widget.data.campaign['subject'])
          ? jsToString(widget.data.campaign['subject']).replaceAll(RegExp(r'^"|"$'), '')
          : '');
  String _dateTime = '';
  final Map<String, String> _errors = {};
  bool _sending = false;
  bool _generating = false;

  @override
  void dispose() {
    _emails.dispose();
    _subject.dispose();
    super.dispose();
  }

  void _clear(List<String> keys) {
    if (keys.any((k) => _errors.containsKey(k))) setState(() => keys.forEach(_errors.remove));
  }

  /// The recipient checkboxes: checking one unchecks the other; unchecking
  /// the only checked one is refused.
  void _setManual(bool v) => setState(() {
        if (v) {
          _manual = true;
          _useList = false;
        } else if (!_useList) {
          _manual = true;
        }
        _errors.remove('emails');
        _errors.remove('list');
      });

  void _setUseList(bool v) => setState(() {
        if (v) {
          _useList = true;
          _manual = false;
        } else if (!_manual) {
          _useList = true;
        }
        _errors.remove('emails');
        _errors.remove('list');
      });

  Future<void> _generateSubject() async {
    if (_generating) return;
    setState(() => _generating = true);
    final text = emailHtmlPlainText(widget.body);
    try {
      final subject =
          await ref.read(emailPagesApiProvider).generateSubject(text.length > 3000 ? text.substring(0, 3000) : text);
      if (!mounted) return;
      _subject.text = subject;
      _clear(['subject']);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (isEditorQuotaMessage(e.message)) {
        showToast(
            context,
            '${editorErrorText(e.message, 'You have run out of tokens for this workspace.'.tr)} '
            '${'Type a subject in yourself, or top up your tokens to use Generate.'.tr}',
            error: true);
      } else {
        showToast(context, editorErrorText(e.message, 'Could not generate subject.'.tr), error: true);
      }
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  static String _nowLocalInput() {
    // `new Date().toISOString().slice(0, 16)`: UTC, minutes.
    final d = DateTime.now().toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)}T${two(d.hour)}:${two(d.minute)}';
  }

  Future<void> _submit() async {
    if (_sending) return;
    final errors = <String, String>{};
    if (_smtp.trim().isEmpty) errors['smtp'] = 'Please select an SMTP account.'.tr;
    if (_subject.text.trim().isEmpty) errors['subject'] = 'Subject is required.'.tr;
    final emails = parseRecipientEmails(_emails.text);
    if (_manual && emails.isEmpty) errors['emails'] = 'Please enter at least one valid email address.'.tr;
    if (_useList && _list.trim().isEmpty) errors['list'] = 'Please select an email list.'.tr;
    final emptyBody = widget.body.trim().isEmpty;
    setState(() => _errors.addAll(errors));
    if (emptyBody) {
      showToast(context, 'Email template content is empty. Please design your template before sending.'.tr, error: true);
    }
    if (errors.isNotEmpty || emptyBody) return;

    setState(() => _sending = true);
    setEmailDialogBusy(context, true);
    final form = SendCampaignForm(
      slug: widget.slug,
      mailAccountId: _smtp,
      recipients: _manual ? emails.join(', ') : _list,
      recipientDetails: _manual ? 'manually' : 'existing',
      subject: _subject.text,
      body: widget.body,
      scheduleDatetime: widget.schedule && _dateTime.isNotEmpty ? _dateTime : _nowLocalInput(),
    );
    try {
      final message = await ref.read(emailPagesApiProvider).sendCampaign(form);
      if (!mounted) return;
      setEmailDialogBusy(context, false);
      Navigator.of(context).pop(message);
    } on ApiException catch (e) {
      if (!mounted) return;
      setEmailDialogBusy(context, false);
      setState(() => _sending = false);
      if (e.statusCode == 422) {
        showToast(context, 'Please fill all the fields'.tr, error: true);
        const fieldFor = {
          'mailaccount_id': 'smtp',
          'subject': 'subject',
          'list': 'emails',
          'schedule_datetime': 'schedule',
        };
        setState(() {
          e.fieldErrors.forEach((key, messages) {
            final field = fieldFor[key];
            if (field != null && messages.isNotEmpty) _errors[field] = messages.first;
          });
          if (_errors.containsKey('emails') && _useList) _errors['list'] = _errors.remove('emails')!;
        });
      } else if (e.statusCode == 400) {
        showToast(context, e.message.isNotEmpty ? e.message : 'Something went wrong'.tr, error: true);
      } else {
        showToast(context, 'Something went wrong'.tr, error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final emails = parseRecipientEmails(_emails.text);
    return EmailModalCard(
      width: 560,
      maxHeight: MediaQuery.sizeOf(context).height - 32,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.fromLTRB(24, 20, 16, 16),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: dark ? Tw.gray700 : Tw.gray100))),
          child: Row(children: [
            Expanded(
              child: Text(widget.schedule ? 'Schedule Email Campaign'.tr : 'Send Email Campaign'.tr,
                  style: twText(20, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
            ),
            EmailCloseButton(onTap: _sending ? null : () => Navigator.of(context).maybePop()),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            EmailLabel('Mail Account'.tr),
            EmailSelect(
              value: _smtp,
              error: _errors.containsKey('smtp'),
              enabled: !_sending,
              options: [
                EmailOption('', 'Select Mail Account'.tr),
                for (final a in widget.data.mailAccounts) EmailOption(jsToString(a['id']), jsText(a['senderemail'])),
              ],
              onChanged: (v) {
                setState(() => _smtp = v);
                _clear(['smtp']);
              },
            ),
            EmailFieldError(_errors['smtp']),
            const SizedBox(height: 20),
            EmailLabel('Email Recipients'.tr),
            Wrap(spacing: 24, runSpacing: 8, children: [
              _CheckOption(label: 'Enter emails manually'.tr, value: _manual, onChanged: _setManual),
              _CheckOption(label: 'Use existing list'.tr, value: _useList, onChanged: _setUseList),
            ]),
            const SizedBox(height: 20),
            if (_manual) ...[
              EmailLabel('Email Addresses (one per line)'.tr),
              EmailInput(
                controller: _emails,
                lines: 5,
                enabled: !_sending,
                error: _errors.containsKey('emails'),
                placeholder: '${'Enter email addresses, one per line:'.tr}\njohn@example.com\njane@example.com\nuser@domain.com',
                onChanged: (_) {
                  setState(() {});
                  _clear(['emails']);
                },
              ),
              EmailFieldError(_errors['emails']),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: dark ? Tw.gray800 : Tw.gray50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Email List ({count} emails):'.trf({'count': emails.length}),
                      style: twText(14, weight: FontWeight.w700, color: dark ? Tw.gray200 : Tw.gray800)),
                  for (final (i, e) in emails.indexed)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('${i + 1}. $e', style: twText(13, color: dark ? Tw.gray300 : Tw.gray600)),
                    ),
                ]),
              ),
            ] else ...[
              EmailLabel('Select Email List'.tr),
              EmailSelect(
                value: _list,
                enabled: !_sending,
                error: _errors.containsKey('list'),
                options: [
                  EmailOption('', 'Select a list'.tr),
                  for (final l in widget.data.lists) EmailOption(jsToString(l['id']), jsText(l['name'])),
                ],
                onChanged: (v) {
                  setState(() => _list = v);
                  _clear(['list']);
                },
              ),
              EmailFieldError(_errors['list']),
            ],
            const SizedBox(height: 20),
            EmailLabel('Subject Line'.tr),
            Row(children: [
              Expanded(
                child: EmailInput(
                  controller: _subject,
                  enabled: !_sending,
                  error: _errors.containsKey('subject'),
                  placeholder: 'Enter email subject'.tr,
                  onChanged: (_) => _clear(['subject']),
                ),
              ),
              const SizedBox(width: 8),
              Opacity(
                opacity: _generating ? .6 : 1,
                child: Hoverable(
                  onTap: _generating || _sending ? null : _generateSubject,
                  builder: (hover) => AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: hover && !_generating ? Tw.gray800 : Tw.gray700,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(_generating ? 'Generating...'.tr : 'Generate Subject'.tr,
                        style: twText(14, weight: FontWeight.w600, color: Tw.white)),
                  ),
                ),
              ),
            ]),
            EmailFieldError(_errors['subject']),
            if (widget.schedule) ...[
              const SizedBox(height: 20),
              EmailLabel('Schedule DateTime'.tr),
              BlogDateTimeField(value: _dateTime, onChanged: (v) => setState(() => _dateTime = v)),
              EmailFieldError(_errors['schedule']),
            ],
            const SizedBox(height: 24),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              Hoverable(
                onTap: _sending ? null : () => Navigator.of(context).maybePop(),
                builder: (hover) => AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  decoration: BoxDecoration(
                    color: hover ? (dark ? Tw.gray600 : Tw.gray200) : (dark ? Tw.gray700 : Tw.gray100),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text('Cancel'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray700)),
                ),
              ),
              const SizedBox(width: 12),
              Hoverable(
                onTap: _sending ? null : _submit,
                builder: (hover) => AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  decoration: BoxDecoration(
                    color: _sending ? Tw.primary400 : (hover ? Tw.primary700 : Tw.primary600),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (_sending) ...[const SpinIcon(size: 16, color: Tw.white), const SizedBox(width: 8)],
                    Text(_sending ? 'Sending…'.tr : (widget.schedule ? 'Schedule Campaign'.tr : 'Send Campaign'.tr),
                        style: twText(14, weight: FontWeight.w600, color: Tw.white)),
                  ]),
                ),
              ),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class _CheckOption extends StatelessWidget {
  const _CheckOption({required this.label, required this.value, required this.onChanged});

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: () => onChanged(!value),
      builder: (_) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: value ? Tw.primary600 : (dark ? Tw.gray700 : Tw.white),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: value ? Tw.primary600 : (dark ? Tw.gray600 : Tw.gray300)),
          ),
          child: value ? const Icon(LucideIcons.check, size: 12, color: Tw.white) : null,
        ),
        const SizedBox(width: 8),
        Text(label, style: twText(14, color: dark ? Tw.gray300 : Tw.gray700)),
      ]),
    );
  }
}
