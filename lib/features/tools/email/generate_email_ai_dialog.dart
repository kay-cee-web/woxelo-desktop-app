import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart';
import '../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, twText;
import 'email_html_view.dart';
import 'email_pages_api.dart';
import 'email_widgets.dart';

/// create-email-campaign/GenerateWithAIModal.jsx: the right-hand panel that
/// generates an email (and its subject) from a type, a title and a
/// description. The result shows the subject and the HTML email (a native
/// rendering of the web's 660px iframe, with "Open in browser" for the exact
/// one), each copyable. Resolves to the result when "Use This Email" is
/// clicked; a click on the backdrop closes it, as on the web.
Future<({String subject, String body})?> showGenerateEmailAiDialog(BuildContext context) =>
    showEmailDialog<({String subject, String body})>(
      context,
      padding: EdgeInsets.zero,
      barrierColor: const Color(0x99000000),
      builder: (_) => const GenerateEmailAiDialog(),
    );

/// EMAIL_TYPES. The English value is sent to the API; translated where shown.
const aiEmailTypes = [
  /*tr*/ 'Welcome Email', /*tr*/ 'Promotional Email', /*tr*/ 'Newsletter', /*tr*/ 'Notification Email',
  /*tr*/ 'Confirmation Email', /*tr*/ 'Reminder Email', /*tr*/ 'Survey Email', /*tr*/ 'Follow-up Email',
  /*tr*/ 'Event', /*tr*/ 'Update', /*tr*/ 'Lead Nurturing Email', /*tr*/ 'Product Launch Email',
  /*tr*/ 'Feedback Request Email', /*tr*/ 'Referral Request', /*tr*/ 'Abandoned Cart', /*tr*/ 'Re-engagement Email',
  /*tr*/ 'Transactional Email', /*tr*/ 'Announcement Email', /*tr*/ 'Event Invitation', /*tr*/ 'Thank You Email',
];

class GenerateEmailAiDialog extends ConsumerStatefulWidget {
  const GenerateEmailAiDialog({super.key});

  @override
  ConsumerState<GenerateEmailAiDialog> createState() => _GenerateEmailAiDialogState();
}

class _GenerateEmailAiDialogState extends ConsumerState<GenerateEmailAiDialog> {
  String _emailType = 'Welcome Email';
  final _title = TextEditingController();
  final _description = TextEditingController();
  bool _loading = false;
  ({String subject, String body})? _result;
  String? _copied;
  Timer? _copiedTimer;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _copiedTimer?.cancel();
    super.dispose();
  }

  Future<void> _generate() async {
    if (_title.text.trim().isEmpty || _loading) return;
    setState(() {
      _loading = true;
      _result = null;
    });
    try {
      final res = await ref
          .read(emailPagesApiProvider)
          .generateEmailWithAI(emailType: _emailType, title: _title.text.trim(), description: _description.text.trim());
      if (!mounted) return;
      setState(() => _result = res);
      if (res.subject.isEmpty) {
        showToast(context, 'Email generated but subject line could not be created. You can write one manually.'.tr,
            error: true);
      }
    } on ApiException catch (e) {
      if (mounted) {
        showToast(context, e.message.isNotEmpty ? e.message : 'Something went wrong. Please try again.'.tr, error: true);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _copy(String field) async {
    final r = _result;
    if (r == null) return;
    await Clipboard.setData(ClipboardData(text: field == 'subject' ? r.subject : r.body));
    if (!mounted) return;
    setState(() => _copied = field);
    _copiedTimer?.cancel();
    _copiedTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = null);
    });
  }

  void _close([({String subject, String body})? value]) => Navigator.of(context).pop(value);

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final r = _result;
    return SizedBox.expand(
      child: Stack(children: [
        Positioned.fill(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _close)),
        Align(
          alignment: Alignment.topRight,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: EmailModalCard(
              width: 672,
              radius: 8,
              darkColor: Tw.gray900,
              maxHeight: MediaQuery.sizeOf(context).height - 16,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 28, 16, 20),
                  decoration:
                      BoxDecoration(border: Border(bottom: BorderSide(color: dark ? Tw.gray700 : Tw.gray100))),
                  child: Row(children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: dark ? tw(Tw.primary900, .4) : Tw.primary100,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(LucideIcons.sparkles, size: 18, color: dark ? Tw.primary300 : Tw.primary600),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text('Generate Email With AI'.tr,
                          style: twText(20, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
                    ),
                    EmailCloseButton(onTap: _close),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    _form(dark),
                    if (r != null) ...[const SizedBox(height: 24), _resultBox(r, dark)],
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _form(bool dark) => Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: dark ? Tw.gray700 : Tw.gray100),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          EmailLabel('Email Type'.tr),
          EmailSelect(
            value: _emailType,
            enabled: !_loading,
            radius: 12,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            lightBorder: Tw.gray200,
            darkBg: Tw.gray800,
            options: [for (final t in aiEmailTypes) EmailOption(t, t.tr)],
            onChanged: (v) => setState(() => _emailType = v),
          ),
          const SizedBox(height: 20),
          EmailLabel('Name / Title'.tr),
          EmailInput(
            controller: _title,
            enabled: !_loading,
            placeholder: 'e.g. Summer Sale 2026'.tr,
            radius: 12,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            lightBorder: Tw.gray200,
            darkBg: Tw.gray800,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _generate(),
          ),
          const SizedBox(height: 20),
          EmailLabel('Description'.tr),
          EmailInput(
            controller: _description,
            enabled: !_loading,
            lines: 4,
            placeholder: 'Describe what this email should say or achieve...'.tr,
            radius: 12,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            lightBorder: Tw.gray200,
            darkBg: Tw.gray800,
          ),
          const SizedBox(height: 20),
          Align(
            alignment: Alignment.centerLeft,
            child: _PrimaryButton(
              label: _loading ? 'Generating email & subject...'.tr : 'Generate'.tr,
              icon: LucideIcons.sparkles,
              busy: _loading,
              onTap: _title.text.trim().isEmpty || _loading ? null : _generate,
            ),
          ),
        ]),
      );

  Widget _resultBox(({String subject, String body}) r, bool dark) {
    Widget copyButton(String field, String label) => Hoverable(
          onTap: () => _copy(field),
          builder: (hover) => Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(_copied == field ? LucideIcons.check : LucideIcons.copy,
                size: 12, color: dark ? Tw.primary400 : Tw.primary600),
            const SizedBox(width: 4),
            Text(_copied == field ? 'Copied'.tr : label,
                style: twText(12,
                    color: dark ? Tw.primary400 : Tw.primary600,
                    decoration: hover ? TextDecoration.underline : null)),
          ]),
        );
    Text caption(String text) =>
        Text(text, style: twText(12, weight: FontWeight.w600, color: dark ? Tw.gray400 : Tw.gray500));
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: dark ? tw(Tw.primary900, .1) : tw(Tw.primary50, .4),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dark ? tw(Tw.primary900, .4) : Tw.primary100),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('GENERATED EMAIL'.tr, style: twText(14, weight: FontWeight.w700, color: dark ? Tw.gray300 : Tw.gray700)),
        const SizedBox(height: 20),
        Row(children: [Expanded(child: caption('SUBJECT'.tr)), copyButton('subject', 'Copy'.tr)]),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: dark ? Tw.gray800 : Tw.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
          ),
          child: r.subject.isNotEmpty
              ? Text(r.subject, style: twText(14, color: dark ? Tw.gray100 : Tw.gray800))
              : Text('No subject — write one above before sending'.tr,
                  style: twText(14, color: Tw.gray400).copyWith(fontStyle: FontStyle.italic)),
        ),
        const SizedBox(height: 20),
        Row(children: [
          caption('EMAIL PREVIEW'.tr),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: dark ? tw(Tw.amber900, .3) : const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text('HTML',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: dark ? Tw.amber400 : Tw.amber700)),
          ),
          const Spacer(),
          copyButton('body', 'Copy HTML'.tr),
        ]),
        const SizedBox(height: 6),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: dark ? Tw.gray800 : Tw.gray50,
                border: Border(bottom: BorderSide(color: dark ? Tw.gray700 : Tw.gray200)),
              ),
              child: Row(children: [
                Expanded(
                  child: Text('PREVIEW'.tr,
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: Tw.gray400)),
                ),
                Hoverable(
                  tooltip: 'Open in browser'.tr,
                  onTap: () => ref.read(emailBrowserProvider).openHtml(r.body, name: 'ai-email'),
                  builder: (hover) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Icon(LucideIcons.externalLink, size: 14, color: hover ? Tw.primary500 : Tw.gray400),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: dark ? Tw.gray700 : Tw.white,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: dark ? Tw.gray600 : Tw.gray200),
                  ),
                  child: Text('660px template'.tr, style: const TextStyle(fontSize: 11, color: Tw.gray400)),
                ),
              ]),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 600),
              child: ColoredBox(
                color: Tw.white,
                child: SingleChildScrollView(child: EmailHtmlView(html: r.body)),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 20),
        Row(children: [
          Expanded(
            child: Hoverable(
              onTap: () => _close(r),
              builder: (hover) => AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(vertical: 10),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: hover ? Tw.primary700 : Tw.primary600, borderRadius: BorderRadius.circular(12)),
                child: Text('Use This Email'.tr, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Opacity(
            opacity: _loading ? .5 : 1,
            child: Hoverable(
              onTap: _loading ? null : _generate,
              builder: (hover) => AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: hover && !_loading ? (dark ? Tw.gray800 : Tw.gray50) : null,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(LucideIcons.refreshCw, size: 16, color: dark ? Tw.gray300 : Tw.gray700),
                  const SizedBox(width: 8),
                  Text('Regenerate'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray700)),
                ]),
              ),
            ),
          ),
        ]),
      ]),
    );
  }
}

/// `px-4 py-1.5 bg-primary-600 hover:bg-primary-700 rounded-lg text-sm font-semibold`.
class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({required this.label, required this.icon, required this.onTap, this.busy = false});

  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: onTap == null ? .5 : 1,
        child: Hoverable(
          onTap: onTap,
          builder: (hover) => AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            decoration: BoxDecoration(
                color: hover && onTap != null ? Tw.primary700 : Tw.primary600, borderRadius: BorderRadius.circular(8)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (busy) const SpinIcon(size: 16, color: Tw.white) else Icon(icon, size: 16, color: Tw.white),
              const SizedBox(width: 8),
              Flexible(child: Text(label, style: twText(14, weight: FontWeight.w600, color: Tw.white))),
            ]),
          ),
        ),
      );
}
