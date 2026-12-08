import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/navigation/app_links.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, TwButton, twText;
import '../../shell/page_frame.dart';
import 'livechat_api.dart';
import 'livechat_ui.dart';

/// The install snippet the page builds from the widget's api_key.
String liveChatEmbedCode(String? apiKey) => '<!-- Pixel Code for https://app.woxelo.com/ -->\n'
    '<script defer src="https://app.woxelo.com/livechat/settings.js" data-widget="$apiKey"></script>\n'
    '<!-- END Pixel Code -->';

/// livechat/code/[id]/page.jsx — "Installation Code".
class LiveChatCodeScreen extends ConsumerStatefulWidget {
  const LiveChatCodeScreen({super.key, required this.id});

  final String id;

  @override
  ConsumerState<LiveChatCodeScreen> createState() => _LiveChatCodeScreenState();
}

class _LiveChatCodeScreenState extends ConsumerState<LiveChatCodeScreen> {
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
      final w = await ref.read(liveChatApiProvider).fetchLiveChat(widget.id);
      if (mounted) setState(() => _widget = w);
    } catch (e) {
      debugPrint('$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String get _embedCode => _widget != null ? liveChatEmbedCode(lcStr(_widget!['api_key']) ?? '${_widget!['api_key']}') : '';

  Future<void> _copy() async {
    try {
      await Clipboard.setData(ClipboardData(text: _embedCode));
      if (!mounted) return;
      setState(() => _copied = true);
      showToast(context, 'Code copied to clipboard'.tr);
      _copiedTimer?.cancel();
      _copiedTimer = Timer(const Duration(milliseconds: 2500), () {
        if (mounted) setState(() => _copied = false);
      });
    } catch (_) {
      if (mounted) showToast(context, 'Failed to copy code.'.tr, error: true);
    }
  }

  void _openSend() => showLcDialog<void>(
        context,
        builder: (_) => SendInstructionsDialog(
          defaultEmail: lcStr(_widget?['email']) ?? '',
          embedCode: _embedCode,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final border = dark ? Tw.darkBorder : Tw.gray200;
    final cardDeco = BoxDecoration(
      color: dark ? Tw.darkCard : Tw.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: border),
    );

    // One sentence for translators; the {tag} chip sits between the halves.
    final installParts =
        'Copy this code and place it before the {tag} tag on every page of your website:'.tr.split('{tag}');

    final helpActions = [
      ('Send Instructions'.tr, LucideIcons.send, _openSend),
      ('Read Guide'.tr, LucideIcons.bookOpen, () => AppLinks.open(context, '/help-center')),
      ('Talk To Us'.tr, LucideIcons.phone, () => AppLinks.open(context, '/community-and-support')),
      ('Customize Your Widget'.tr, LucideIcons.settings, () => context.go('/livechat/settings/${widget.id}')),
    ];

    return PageFrame(children: [
      Breadcrumb(items: [Crumb('Livechat'.tr, '/livechat'), Crumb('Code'.tr, '/livechat/code'), Crumb(widget.id)]),
      const SizedBox(height: 32),
      LcPageHeader(
        title: 'Installation Code'.tr,
        subtitle: 'Install Your Widget with Simple Code for Inclusive Access'.tr,
        subtitleLight: Tw.gray800,
      ),
      const SizedBox(height: 32),
      if (_loading)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 96),
          child: Center(child: LcSpinner(size: 32, color: Tw.primary600)),
        )
      else ...[
        // Need help card
        Container(
          padding: const EdgeInsets.all(24),
          decoration: cardDeco,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Need help?'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray700)),
            const SizedBox(height: 16),
            Wrap(spacing: 12, runSpacing: 12, children: [
              for (final (label, icon, onTap) in helpActions) _HelpPill(label: label, icon: icon, onTap: onTap),
            ]),
          ]),
        ),
        const SizedBox(height: 24),
        // Code block card
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: cardDeco,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: border))),
              child: Column(children: [
                Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(LucideIcons.codeXml, size: 24, color: Tw.primary600),
                  const SizedBox(width: 8),
                  Text('Your widget is ready!'.tr,
                      style: twText(24, lineHeight: 32, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
                ]),
                const SizedBox(height: 8),
                Text.rich(
                  TextSpan(style: twText(14, color: dark ? Tw.gray400 : Tw.gray500), children: [
                    TextSpan(text: installParts.first),
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                            color: dark ? Tw.gray800 : Tw.gray100, borderRadius: BorderRadius.circular(4)),
                        child: Text('</body>',
                            style: twText(12, color: dark ? Tw.gray300 : Tw.gray700).copyWith(fontFamily: 'monospace')),
                      ),
                    ),
                    TextSpan(text: installParts.length > 1 ? installParts[1] : ''),
                  ]),
                  textAlign: TextAlign.center,
                ),
              ]),
            ),
            Container(
              color: dark ? Tw.black : Lc.gray950,
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
              child: SelectableText(
                _embedCode,
                style: twText(14, lineHeight: 22.75, color: Lc.green400).copyWith(fontFamily: 'monospace'),
              ),
            ),
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: border))),
              child: Center(
                child: LcPrimaryPill(
                  label: _copied ? 'Copied!'.tr : 'Copy to Clipboard'.tr,
                  icon: _copied ? LucideIcons.check : LucideIcons.copy,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                  onTap: _copy,
                ),
              ),
            ),
          ]),
        ),
      ],
      const SizedBox(height: 48),
    ]);
  }
}

class _HelpPill extends StatelessWidget {
  const _HelpPill({required this.label, required this.icon, required this.onTap});

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return LcFocusable(
      onActivate: onTap,
      builder: (hover, focused) {
        final fg = hover ? (dark ? Tw.primary400 : Tw.primary600) : (dark ? Tw.gray300 : Tw.gray700);
        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: hover ? (dark ? Tw.gray800 : Tw.gray50) : null,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: hover ? Tw.primary400 : (dark ? Tw.darkBorder : Tw.gray200)),
            boxShadow: focused ? const [BoxShadow(color: Tw.primary300, spreadRadius: 2)] : null,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 16, color: fg),
            const SizedBox(width: 8),
            Text(label, style: twText(14, weight: FontWeight.w500, color: fg)),
          ]),
        );
      },
    );
  }
}

/// SendInstructionsModal: POST /live-chats/send-instructions with the
/// widget's email prefilled; backend field errors shown under the fields.
class SendInstructionsDialog extends ConsumerStatefulWidget {
  const SendInstructionsDialog({super.key, required this.defaultEmail, required this.embedCode});

  final String defaultEmail;
  final String embedCode;

  @override
  ConsumerState<SendInstructionsDialog> createState() => _SendInstructionsDialogState();
}

class _SendInstructionsDialogState extends ConsumerState<SendInstructionsDialog> {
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
    setState(() => _loading = true);
    lcSetBusy(context, true);
    try {
      await ref.read(liveChatApiProvider).sendInstructions(email: _email.text, installationCode: widget.embedCode);
      if (!mounted) return;
      lcSetBusy(context, false);
      final messenger = ScaffoldMessenger.maybeOf(Navigator.of(context).context);
      Navigator.of(context).pop();
      if (messenger != null) showToastOn(messenger, 'Instructions sent successfully!'.tr);
      return;
    } on LcHttpError catch (err) {
      final responseErrors = err.errors;
      if (responseErrors != null) {
        _errors = {
          for (final e in responseErrors.entries) e.key: e.value is List ? '${(e.value as List).firstOrNull ?? ''}' : '${e.value}',
        };
      } else {
        _errors = {'general': err.str('message') ?? 'Something went wrong. Please try again.'.tr};
      }
    }
    if (mounted) {
      lcSetBusy(context, false);
      setState(() => _loading = false);
    }
  }

  Widget _errorBox(String message) {
    final dark = context.isDark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
          color: dark ? Tw.red900.withValues(alpha: .2) : Tw.red50, borderRadius: BorderRadius.circular(8)),
      child: Text(message, style: twText(14, color: dark ? Tw.red400 : Tw.red600)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return LcDialogCard(
      width: 448,
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Send Instruction Guide'.tr, style: twText(20, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
        const SizedBox(height: 4),
        Text('Effortlessly Share Detailed Instructions and Guidelines with Your Team'.tr,
            style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
        if (_errors['general'] != null) ...[const SizedBox(height: 20), _errorBox(_errors['general']!)],
        const SizedBox(height: 20),
        Text('Email'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray700)),
        const SizedBox(height: 6),
        LcInput(
          controller: _email,
          autofocus: true,
          prefixIcon: LucideIcons.mail,
          placeholder: 'support@example.com',
          error: _errors['email'] != null,
          onSubmitted: (_) => _send(),
        ),
        if (_errors['email'] != null) ...[
          const SizedBox(height: 6),
          Text(_errors['email']!, style: twText(12, color: dark ? Tw.red400 : Tw.red500)),
        ],
        if (_errors['installation_code'] != null) ...[const SizedBox(height: 16), _errorBox(_errors['installation_code']!)],
        const SizedBox(height: 20),
        Row(children: [
          TwButton(
            onTap: _loading ? null : _send,
            disabledOpacity: .6,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            color: Tw.primary600,
            hoverColor: Tw.primary700,
            shadow: Tw.shadowSm,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (_loading) const LcSpinner(size: 16) else const Icon(LucideIcons.send, size: 16, color: Tw.white),
              const SizedBox(width: 8),
              Text(_loading ? 'Sending...'.tr : 'Send'.tr, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
            ]),
          ),
          const SizedBox(width: 12),
          _GhostButton(label: 'Close'.tr, onTap: _loading ? null : () => Navigator.of(context).pop()),
        ]),
      ]),
    );
  }
}

/// `text-gray-600 hover:text-gray-900 hover:bg-gray-100 rounded-lg` text button.
class _GhostButton extends StatelessWidget {
  const _GhostButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return LcFocusable(
      onActivate: onTap,
      builder: (hover, focused) => Opacity(
        opacity: onTap == null ? .5 : 1,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          decoration: BoxDecoration(
            color: hover ? (dark ? Tw.gray800 : Tw.gray100) : null,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(label,
              style: twText(14,
                  weight: FontWeight.w500,
                  color: hover ? (dark ? Tw.white : Tw.gray900) : (dark ? Tw.gray400 : Tw.gray600))),
        ),
      ),
    );
  }
}

/// [showToast] on a messenger captured before the dialog closed.
void showToastOn(ScaffoldMessengerState messenger, String message, {bool error = false}) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Row(children: [
        Icon(error ? LucideIcons.circleAlert : LucideIcons.check,
            size: 18, color: error ? const Color(0xFFFCA5A5) : const Color(0xFF6EE7B7)),
        const SizedBox(width: 10),
        Expanded(child: Text(message)),
      ]),
    ));
}
