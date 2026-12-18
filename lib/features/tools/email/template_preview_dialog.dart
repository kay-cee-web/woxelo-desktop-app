import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart';
import '../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, twText;
import 'email_html_view.dart';
import 'email_pages_api.dart';
import 'email_widgets.dart';

/// email-campaign-templates/PreviewModal.jsx: the full-screen template
/// preview. It loads the template's full HTML, shows it in a browser-chrome
/// frame at desktop width or 375px (mobile), and has the "Apply your brand
/// colors" (Beta) sidebar whose swatches recolour every non-white/black
/// background. "Use this template" hands the template back through [onUse].
/// Esc closes.
Future<void> showTemplatePreview(
  BuildContext context, {
  required EmailTemplate template,
  required Future<void> Function(EmailTemplate template) onUse,
  required ValueListenable<String?> usingId,
}) =>
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 150),
      pageBuilder: (_, _, _) => SafeArea(child: TemplatePreviewDialog(template: template, onUse: onUse, usingId: usingId)),
      transitionBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
    );

/// BRAND_COLORS.
const brandColors = [
  ('#e74c3c', /*tr*/ 'Red'),
  ('#3669EC', /*tr*/ 'Blue'),
  ('#27ae60', /*tr*/ 'Green'),
  ('#8e44ad', /*tr*/ 'Purple'),
  ('#f39c12', /*tr*/ 'Orange'),
  ('#e91e8c', /*tr*/ 'Pink'),
];

const _skipColors = {'#ffffff', '#fff', 'white', '#000000', '#000', 'black', 'transparent'};

/// applyBrandColor: every `background-color` in the HTML becomes [color],
/// except white, black and transparent (buttons, text boxes and footers keep
/// theirs).
String applyBrandColor(String html, String? color) {
  if (color == null || color.isEmpty || html.isEmpty) return html;
  return html.replaceAllMapped(RegExp(r'background-color\s*:\s*(#[0-9a-fA-F]{3,8}|rgba?\([^)]+\)|[a-zA-Z]+)'), (m) {
    if (_skipColors.contains(m[1]!.toLowerCase().trim())) return m[0]!;
    return 'background-color: $color';
  });
}

class TemplatePreviewDialog extends ConsumerStatefulWidget {
  const TemplatePreviewDialog({super.key, required this.template, required this.onUse, required this.usingId});

  final EmailTemplate template;
  final Future<void> Function(EmailTemplate template) onUse;
  final ValueListenable<String?> usingId;

  @override
  ConsumerState<TemplatePreviewDialog> createState() => _TemplatePreviewDialogState();
}

class _TemplatePreviewDialogState extends ConsumerState<TemplatePreviewDialog> {
  bool _mobile = false;
  late String _fullHtml = widget.template.htmlContent;
  bool _loadingHtml = false;
  String? _activeColor;
  final _focus = FocusNode(debugLabel: 'template preview');

  @override
  void initState() {
    super.initState();
    _load();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  /// Fetches the full single-template HTML; on failure the card's HTML stays.
  Future<void> _load() async {
    final t = widget.template;
    if (t.partial.isEmpty || t.section.isEmpty) return;
    setState(() {
      _loadingHtml = true;
      _activeColor = null;
    });
    try {
      final html = await ref.read(emailPagesApiProvider).fetchEmailTemplateSingle(t.partial, t.section);
      if (mounted) setState(() => _fullHtml = html);
    } catch (_) {
      // Keeps the card's HTML, as the web does.
    } finally {
      if (mounted) setState(() => _loadingHtml = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final display = applyBrandColor(_fullHtml, _activeColor);
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.of(context).maybePop()},
      child: Focus(
        focusNode: _focus,
        child: ScaffoldMessenger(
          child: Scaffold(
            backgroundColor: dark ? const Color(0xFF030712) : Tw.white,
            body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _header(dark),
              Expanded(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: _previewArea(dark, display)),
                  _sidebar(dark),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _header(bool dark) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: dark ? Tw.gray800 : Tw.gray200))),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Email Template Preview'.tr,
                  style: twText(16, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
              const SizedBox(height: 2),
              Text(widget.template.name, style: twText(12, color: dark ? Tw.gray500 : Tw.gray400)),
            ]),
          ),
          Hoverable(
            tooltip: 'Open in browser'.tr,
            onTap: () => ref
                .read(emailBrowserProvider)
                .openHtml(applyBrandColor(_fullHtml, _activeColor), name: widget.template.section),
            builder: (hover) => Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: hover ? (dark ? Tw.gray800 : Tw.gray100) : null,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(LucideIcons.externalLink, size: 18, color: dark ? Tw.gray400 : Tw.gray500),
            ),
          ),
          const SizedBox(width: 12),
          ValueListenableBuilder<String?>(
            valueListenable: widget.usingId,
            builder: (context, using, _) {
              final busy = using == widget.template.id;
              return Opacity(
                opacity: busy ? .5 : 1,
                child: Hoverable(
                  onTap: busy ? null : () => widget.onUse(widget.template),
                  builder: (hover) => AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    decoration: BoxDecoration(
                      color: hover && !busy ? Tw.primary700 : Tw.primary600,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (busy) ...[const SpinIcon(size: 16, color: Tw.white), const SizedBox(width: 8)],
                      Text('Use this template'.tr, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
                    ]),
                  ),
                ),
              );
            },
          ),
          const SizedBox(width: 12),
          Hoverable(
            tooltip: 'Close preview'.tr,
            onTap: () => Navigator.of(context).maybePop(),
            builder: (hover) => Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: hover ? (dark ? Tw.gray800 : Tw.gray100) : null,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(LucideIcons.x, size: 20, color: dark ? Tw.gray400 : Tw.gray500),
            ),
          ),
        ]),
      );

  Widget _previewArea(bool dark, String html) => ColoredBox(
        color: dark ? Tw.gray900 : Tw.gray100,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            decoration: BoxDecoration(
              color: dark ? const Color(0xFF030712) : Tw.white,
              border: Border(bottom: BorderSide(color: dark ? Tw.gray800 : Tw.gray200)),
            ),
            child: Row(children: [
              for (final mobile in [false, true]) ...[
                if (mobile) const SizedBox(width: 8),
                _ViewToggle(
                  label: mobile ? 'Mobile'.tr : 'Desktop'.tr,
                  icon: mobile ? LucideIcons.smartphone : LucideIcons.monitor,
                  active: _mobile == mobile,
                  onTap: () => setState(() => _mobile = mobile),
                ),
              ],
            ]),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(32),
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: _mobile ? 375 : 860,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: Tw.white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: Tw.shadow2xl,
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: dark ? Tw.gray800 : Tw.gray100,
                        border: Border(bottom: BorderSide(color: dark ? Tw.gray700 : Tw.gray200)),
                      ),
                      child: Row(children: [
                        for (final c in const [Color(0xFFF87171), Color(0xFFFACC15), Color(0xFF4ADE80)]) ...[
                          Container(width: 12, height: 12, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
                          const SizedBox(width: 6),
                        ],
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text('Email Preview'.tr,
                              style: twText(12, weight: FontWeight.w500, color: dark ? Tw.gray500 : Tw.gray400)),
                        ),
                      ]),
                    ),
                    if (_loadingHtml)
                      const SizedBox(height: 256, child: Center(child: SpinIcon(size: 24, color: Tw.primary600)))
                    else
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 600),
                        child: EmailHtmlView(key: ValueKey(_activeColor ?? 'original'), html: html),
                      ),
                  ]),
                ),
              ),
            ),
          ),
        ]),
      );

  Widget _sidebar(bool dark) => Container(
        width: 288,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF030712) : Tw.white,
          border: Border(left: BorderSide(color: dark ? Tw.gray800 : Tw.gray200)),
        ),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('BETA'.tr, style: twText(12, weight: FontWeight.w700, color: dark ? Tw.gray500 : Tw.gray400)),
            const SizedBox(height: 4),
            Text('Apply your brand colors'.tr,
                style: twText(16, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
            const SizedBox(height: 4),
            Text('Click a color to apply it as the template background.'.tr,
                style: twText(14, lineHeight: 14 * 1.625, color: dark ? Tw.gray400 : Tw.gray500)),
            const SizedBox(height: 20),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (hex, label) in brandColors) _Swatch(
                hex: hex,
                label: label.tr,
                active: _activeColor == hex,
                onTap: () => setState(() => _activeColor = _activeColor == hex ? null : hex),
              ),
            ]),
            const SizedBox(height: 16),
            if (_activeColor != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: Hoverable(
                  onTap: () => setState(() => _activeColor = null),
                  builder: (hover) => Text('Reset to original'.tr,
                      style: twText(12,
                          color: hover ? (dark ? Tw.gray300 : Tw.gray600) : Tw.gray400,
                          decoration: TextDecoration.underline)),
                ),
              ),
            // "Edit colors" and the feedback thumbs have no handler on the
            // web; here they say what they would do instead of doing nothing.
            Hoverable(
              onTap: () => showToast(context, 'Open the template in the email editor to edit its colors.'.tr),
              builder: (hover) => Container(
                width: double.infinity,
                margin: const EdgeInsets.only(top: 8, bottom: 32),
                padding: const EdgeInsets.symmetric(vertical: 10),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: hover ? (dark ? Tw.gray800 : Tw.gray50) : null,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
                ),
                child: Text('Edit colors'.tr,
                    style: twText(14, weight: FontWeight.w600, color: dark ? Tw.primary400 : Tw.primary600)),
              ),
            ),
            Row(children: [
              Flexible(
                child: Text('Share feedback'.tr,
                    style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray400 : Tw.gray500)),
              ),
              const SizedBox(width: 16),
              for (final (icon, tip) in [(LucideIcons.thumbsUp, 'Thumbs up'.tr), (LucideIcons.thumbsDown, 'Thumbs down'.tr)])
                Hoverable(
                  tooltip: tip,
                  onTap: () => showToast(context, 'Thanks for your feedback!'.tr),
                  builder: (hover) => Container(
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: hover ? (dark ? Tw.gray800 : Tw.gray100) : null,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Icon(icon, size: 18, color: dark ? Tw.gray300 : Tw.gray600),
                  ),
                ),
            ]),
          ]),
        ),
      );
}

class _ViewToggle extends StatelessWidget {
  const _ViewToggle({required this.label, required this.icon, required this.active, required this.onTap});

  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final fg = active ? (dark ? Tw.primary400 : Tw.primary600) : (dark ? Tw.gray400 : Tw.gray500);
    return Hoverable(
      onTap: onTap,
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          color: active ? (dark ? tw(Tw.primary900, .3) : Tw.primary50) : (hover ? (dark ? Tw.gray800 : Tw.gray100) : null),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
              color: active ? (dark ? const Color(0xFF1E40AF) : const Color(0xFFBFDBFE)) : Colors.transparent),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: fg),
          const SizedBox(width: 8),
          Text(label, style: twText(14, weight: FontWeight.w600, color: fg)),
        ]),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.hex, required this.label, required this.active, required this.onTap});

  final String hex;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      tooltip: 'Apply {color} background'.trf({'color': label}),
      onTap: onTap,
      builder: (hover) => AnimatedScale(
        duration: const Duration(milliseconds: 150),
        scale: active || hover ? 1.1 : 1,
        child: Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: parseCssColor(hex),
            borderRadius: BorderRadius.circular(8),
            boxShadow: [
              if (active) BoxShadow(color: dark ? Tw.gray300 : Tw.gray700, spreadRadius: 2),
              ...Tw.shadowMd,
            ],
            border: active ? Border.all(color: dark ? Tw.gray900 : Tw.white, width: 2) : null,
          ),
          child: Text('Aa', style: twText(14, weight: FontWeight.w700, color: Tw.white)),
        ),
      ),
    );
  }
}
