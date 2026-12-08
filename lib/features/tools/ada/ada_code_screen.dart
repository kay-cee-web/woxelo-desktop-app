import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/navigation/app_links.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, twText;
import '../../shell/page_frame.dart';
import 'ada_api.dart';
import 'ada_widgets.dart';

/// ada-compliance/code/[id]/page.jsx — "Installation Code": help actions, the
/// pixel snippet with Copy, and the Send Instruction Guide modal.
class AdaComplianceCodeScreen extends ConsumerStatefulWidget {
  const AdaComplianceCodeScreen({super.key, required this.id});

  final String id;

  @override
  ConsumerState<AdaComplianceCodeScreen> createState() => _AdaComplianceCodeScreenState();
}

class _AdaComplianceCodeScreenState extends ConsumerState<AdaComplianceCodeScreen> {
  Map<String, dynamic>? _widget;
  bool _loading = true;
  bool _copied = false;
  Timer? _copiedTimer;

  @override
  void initState() {
    super.initState();
    if (widget.id.isNotEmpty) _fetch();
  }

  @override
  void dispose() {
    _copiedTimer?.cancel();
    super.dispose();
  }

  Future<void> _fetch() async {
    try {
      final w = await ref.read(adaApiProvider).fetchOne(widget.id);
      if (mounted) setState(() => _widget = w);
    } catch (_) {
      // console.error only — the page renders with an empty snippet.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String get _embedCode => adaEmbedCode(_widget);

  Future<void> _copy() async {
    try {
      await Clipboard.setData(ClipboardData(text: _embedCode));
      if (!mounted) return;
      setState(() => _copied = true);
      showToast(context, 'Code copied to clipboard.'.tr);
      _copiedTimer?.cancel();
      _copiedTimer = Timer(const Duration(milliseconds: 2500), () {
        if (mounted) setState(() => _copied = false);
      });
    } catch (_) {
      if (mounted) showToast(context, 'Failed to copy code.'.tr, error: true);
    }
  }

  Future<void> _openSend() async {
    final email = _widget?['ada_email'];
    final sent = await showAdaDialog<bool>(
      context,
      builder: (_) => SendInstructionsModal(defaultEmail: email == null ? '' : '$email', embedCode: _embedCode),
    );
    if (sent == true && mounted) showToast(context, 'Instructions sent successfully!'.tr);
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.id;
    return PageFrame(children: [
      // URL-derived trail: "Code" links to /ada-compliance/code, which has no page.
      Breadcrumb(items: [
        Crumb('Ada Compliance'.tr, '/ada-compliance'),
        Crumb('Code'.tr, '/ada-compliance/code'),
        Crumb(id),
      ]),
      const SizedBox(height: 32),
      AdaPageTitle(
        title: 'Installation Code'.tr,
        subtitle: 'Install Your Widget with Simple Code for Inclusive Access'.tr,
        gap: 8,
        subtitleLight: Tw.gray800,
      ),
      const SizedBox(height: 32),
      if (_loading)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 96),
          child: Center(child: AdaSpinner(size: 32, color: Tw.primary600)),
        )
      else ...[
        _helpCard(id),
        const SizedBox(height: 24),
        _codeCard(),
      ],
      const SizedBox(height: 48),
    ]);
  }

  Widget _helpCard(String id) {
    final dark = context.isDark;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: adaCard(context),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Need help?'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray700)),
        const SizedBox(height: 16),
        Wrap(spacing: 12, runSpacing: 12, children: [
          AdaHelpPill(label: 'Send Instructions'.tr, icon: LucideIcons.send, onTap: _openSend),
          AdaHelpPill(
            label: 'Read Guide'.tr,
            icon: LucideIcons.bookOpen,
            onTap: () => AppLinks.openExternal('https://docs.woxelo.com/ada'),
          ),
          AdaHelpPill(
            label: 'Talk To Us'.tr,
            icon: LucideIcons.phone,
            onTap: () => AppLinks.openExternal('https://woxelo.com/contact'),
          ),
          AdaHelpPill(
            label: 'Customize Your Widget'.tr,
            icon: LucideIcons.settings,
            onTap: () => adaGo(context, '/ada-compliance/settings/$id'),
          ),
        ]),
      ]),
    );
  }

  Widget _codeCard() {
    final dark = context.isDark;
    final divider = BorderSide(color: dark ? Tw.darkBorder : Tw.gray200);
    final muted = twText(14, color: dark ? Tw.gray400 : Tw.gray500);
    // One sentence for translators; the </body> chip goes where {tag} is.
    final copyHint = 'Copy this code and place it before the {tag} tag on every page of your website:'.tr.split('{tag}');
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: adaCard(context),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(border: Border(bottom: divider)),
          child: Column(children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(LucideIcons.codeXml, size: 24, color: Tw.primary600),
              const SizedBox(width: 8),
              Text('Your widget is ready!'.tr,
                  style: twText(24, lineHeight: 32, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
            ]),
            const SizedBox(height: 8),
            Text.rich(
              TextSpan(style: muted, children: [
                TextSpan(text: copyHint.first),
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: dark ? Tw.gray800 : Tw.gray100,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text('</body>',
                        style: twText(12, color: dark ? Tw.gray300 : Tw.gray700).copyWith(fontFamily: 'monospace')),
                  ),
                ),
                if (copyHint.length > 1) TextSpan(text: copyHint.sublist(1).join()),
              ]),
              textAlign: TextAlign.center,
            ),
          ]),
        ),
        // Dark code area
        Container(
          color: dark ? Colors.black : AdaColors.gray950,
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
          child: SelectableText(
            _embedCode,
            style: twText(14, lineHeight: 22.75, color: AdaColors.green400).copyWith(fontFamily: 'monospace'),
          ),
        ),
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(border: Border(top: divider)),
          alignment: Alignment.center,
          child: AdaButton(
            onTap: _copy,
            radius: 999,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
            color: Tw.primary600,
            hoverColor: Tw.primary700,
            shadow: Tw.shadow,
            builder: (_) => Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(_copied ? LucideIcons.check : LucideIcons.copy, size: 16, color: Tw.white),
              const SizedBox(width: 8),
              Text(_copied ? 'Copied!'.tr : 'Copy to Clipboard'.tr,
                  style: twText(14, weight: FontWeight.w600, color: Tw.white)),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// SendInstructionsModal — `max-w-md p-6` card; POSTs the snippet to an email.
class SendInstructionsModal extends ConsumerStatefulWidget {
  const SendInstructionsModal({super.key, required this.defaultEmail, required this.embedCode});

  final String defaultEmail;
  final String embedCode;

  @override
  ConsumerState<SendInstructionsModal> createState() => _SendInstructionsModalState();
}

class _SendInstructionsModalState extends ConsumerState<SendInstructionsModal> {
  late final _email = TextEditingController(text: widget.defaultEmail);
  bool _loading = false;
  Map<String, String> _errors = const {};

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_loading) return;
    setState(() => _errors = const {});
    if (_email.text.trim().isEmpty) {
      setState(() => _errors = {'email': 'Please enter an email address.'.tr});
      return;
    }
    // <input type="email"> stops a malformed address before the submit handler.
    if (!emailPattern.hasMatch(_email.text.trim())) {
      setState(() => _errors = {'email': 'Please enter a valid email address.'.tr});
      return;
    }
    setState(() => _loading = true);
    setAdaDialogBusy(context, true);
    try {
      await ref.read(adaApiProvider).sendInstructions(email: _email.text, installationCode: widget.embedCode);
      if (!mounted) return;
      setAdaDialogBusy(context, false);
      Navigator.of(context).pop(true);
      return;
    } on ApiException catch (e) {
      if (e.fieldErrors.isNotEmpty) {
        _errors = {for (final MapEntry(:key, :value) in e.fieldErrors.entries) key: value.isEmpty ? '' : value.first};
      } else {
        _errors = {
          'general': e.statusCode != null && e.message.isNotEmpty ? e.message : 'Something went wrong. Please try again.'.tr,
        };
      }
    } catch (_) {
      _errors = {'general': 'Something went wrong. Please try again.'.tr};
    }
    if (!mounted) return;
    setAdaDialogBusy(context, false);
    setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    Widget errorBox(String text) => Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: dark ? Tw.red900.withValues(alpha: .2) : Tw.red50,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(text, style: twText(14, color: dark ? Tw.red400 : Tw.red600)),
        );

    return Container(
      width: 448,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: dark ? Tw.gray900 : Tw.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: Tw.shadow2xl,
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Send Instruction Guide'.tr,
            style: twText(20, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
        const SizedBox(height: 4),
        Text('Effortlessly Share Detailed Instructions and Guidelines with Your Team'.tr,
            style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
        if (_errors['general'] != null) ...[
          const SizedBox(height: 20),
          errorBox(_errors['general']!),
        ],
        const SizedBox(height: 20),
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text('Email'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray700)),
        ),
        AdaInput(
          controller: _email,
          icon: LucideIcons.mail,
          placeholder: 'support@example.com',
          keyboardType: TextInputType.emailAddress,
          autofocus: true,
          errorBorder: _errors['email'] != null ? (dark ? Tw.red500 : Tw.red400) : null,
          onSubmitted: (_) => _send(),
        ),
        if (_errors['email'] != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(_errors['email']!, style: twText(12, color: dark ? Tw.red400 : Tw.red500)),
          ),
        if (_errors['installation_code'] != null) ...[
          const SizedBox(height: 16),
          errorBox(_errors['installation_code']!),
        ],
        const SizedBox(height: 20),
        Row(children: [
          AdaButton(
            onTap: _loading ? null : _send,
            disabledOpacity: .6,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            color: Tw.primary600,
            hoverColor: Tw.primary700,
            shadow: Tw.shadowSm,
            builder: (_) => Row(mainAxisSize: MainAxisSize.min, children: [
              if (_loading) const AdaSpinner(size: 16) else const Icon(LucideIcons.send, size: 16, color: Tw.white),
              const SizedBox(width: 8),
              Text(_loading ? 'Sending...'.tr : 'Send'.tr, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
            ]),
          ),
          const SizedBox(width: 12),
          AdaButton(
            onTap: _loading ? null : () => Navigator.of(context).maybePop(),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            hoverColor: dark ? Tw.gray800 : Tw.gray100,
            builder: (hover) => Text('Close'.tr,
                style: twText(14,
                    weight: FontWeight.w500,
                    color: hover ? (dark ? Tw.white : Tw.gray900) : (dark ? Tw.gray400 : Tw.gray600))),
          ),
        ]),
      ]),
    );
  }
}
