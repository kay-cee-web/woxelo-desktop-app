import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart';
import '../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, twText;

/// The small pieces ReactSitePublishModal.jsx
/// (weviy/src/app/(components)/react-site/ReactSitePublishModal.jsx) styles
/// with its class constants: buttons, field frame, copy button and texts.

/// HEADING_CLASS.
TextStyle publishHeading(BuildContext context) =>
    twText(14, weight: FontWeight.w600, color: context.isDark ? Tw.white : Tw.gray900);

/// HELP_CLASS.
TextStyle publishHelp(BuildContext context) => twText(12, color: context.isDark ? Tw.gray400 : Tw.gray500);

/// `font-mono font-semibold`.
TextStyle publishMono(BuildContext context, double size) =>
    twText(size, weight: FontWeight.w600, color: context.isDark ? Tw.white : Tw.gray900).copyWith(fontFamily: 'monospace');

/// reactSiteErrorMessage(error, fallback): the backend's own words, else [fallback].
String publishErrorMessage(Object error, String fallback) {
  if (error is! ApiException) return fallback;
  final body = error.body;
  final backendSaid = error.fieldErrors.isNotEmpty ||
      (body is Map && (body['message'] ?? body['error']) != null) ||
      (body is String && body.trim().isNotEmpty);
  // No response at all: the connection's own message, like the web's error.message.
  if (backendSaid || error.statusCode == null) return error.message.isEmpty ? fallback : error.message;
  return fallback;
}

/// PRIMARY_BUTTON_CLASS: h-11, primary, grey when disabled.
class PublishPrimaryButton extends StatelessWidget {
  const PublishPrimaryButton({super.key, required this.label, required this.onTap, this.icon, this.spinning = false});

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool spinning;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final enabled = onTap != null;
    final fg = enabled ? Tw.white : (dark ? Tw.gray400 : Tw.gray500);
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: Hoverable(
        onTap: onTap,
        builder: (h) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: !enabled ? (dark ? Tw.gray700 : Tw.gray200) : (h ? Tw.primary700 : Tw.primary600),
            borderRadius: BorderRadius.circular(8),
            boxShadow: enabled ? Tw.shadowSm : null,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (spinning)
              SpinIcon(size: 16, color: fg)
            else if (icon != null)
              Icon(icon, size: 16, color: fg),
            if (spinning || icon != null) const SizedBox(width: 8),
            Text(label, style: twText(14, weight: FontWeight.w600, color: fg)),
          ]),
        ),
      ),
    );
  }
}

/// OUTLINE_BUTTON_CLASS: h-9, white with a grey border; [danger] is the red trash button.
class PublishOutlineButton extends StatelessWidget {
  const PublishOutlineButton({
    super.key,
    required this.onTap,
    this.label,
    this.icon,
    this.iconSize = 14,
    this.spinning = false,
    this.tooltip,
    this.semanticLabel,
    this.danger = false,
  });

  final VoidCallback? onTap;
  final String? label;
  final IconData? icon;
  final double iconSize;
  final bool spinning;
  final String? tooltip;
  final String? semanticLabel;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final enabled = onTap != null;
    final fg = danger ? (dark ? Tw.red400 : Tw.red600) : (dark ? Tw.gray200 : Tw.gray700);
    final hover = danger ? (dark ? Tw.red900.withValues(alpha: .2) : Tw.red50) : (dark ? Tw.gray700 : Tw.gray100);
    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticLabel ?? tooltip ?? label,
      excludeSemantics: semanticLabel != null || tooltip != null,
      child: Opacity(
        opacity: enabled ? 1 : .6,
        child: Hoverable(
          onTap: onTap,
          tooltip: tooltip,
          builder: (h) => AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: enabled && h ? hover : (dark ? Tw.gray800 : Tw.white),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: dark ? Tw.gray600 : Tw.gray300),
              boxShadow: Tw.shadowSm,
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (spinning)
                SpinIcon(size: iconSize, color: fg)
              else if (icon != null)
                Icon(icon, size: iconSize, color: fg),
              if (label != null) ...[
                if (spinning || icon != null) const SizedBox(width: 6),
                Text(label!, style: twText(12, weight: FontWeight.w600, color: fg)),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

/// CopyButton: copies [text] and says so.
class PublishCopyButton extends StatelessWidget {
  const PublishCopyButton({super.key, required this.text, required this.label});

  final String text;

  /// The tooltip and accessible name ("Copy the live address").
  final String label;

  @override
  Widget build(BuildContext context) => PublishOutlineButton(
    icon: LucideIcons.copy,
    label: 'Copy'.tr,
    tooltip: label,
    onTap: () async {
      try {
        await Clipboard.setData(ClipboardData(text: text));
        if (context.mounted) showToast(context, 'Copied.'.tr);
      } catch (error) {
        if (context.mounted) showToast(context, 'Could not copy.'.tr, error: true);
      }
    },
  );
}

/// The border every input of the modal has, with `focus:ring-2` while focused.
class PublishFieldFrame extends StatefulWidget {
  const PublishFieldFrame({super.key, required this.focusNode, required this.child, this.disabled = false});

  final FocusNode focusNode;
  final Widget child;
  final bool disabled;

  @override
  State<PublishFieldFrame> createState() => _PublishFieldFrameState();
}

class _PublishFieldFrameState extends State<PublishFieldFrame> {
  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_changed);
  }

  @override
  void didUpdateWidget(PublishFieldFrame old) {
    super.didUpdateWidget(old);
    if (old.focusNode != widget.focusNode) {
      old.focusNode.removeListener(_changed);
      widget.focusNode.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_changed);
    super.dispose();
  }

  void _changed() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final focused = widget.focusNode.hasFocus;
    return Opacity(
      opacity: widget.disabled ? .6 : 1,
      child: Container(
        height: 44,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: dark ? AppColors.darkPage : Tw.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: focused ? Tw.primary500 : (dark ? Tw.gray600 : Tw.gray300)),
          boxShadow: [
            ...Tw.shadowSm,
            if (focused) BoxShadow(color: Tw.primary600.withValues(alpha: .2), spreadRadius: 2),
          ],
        ),
        child: widget.child,
      ),
    );
  }
}

/// The bare text input inside a [PublishFieldFrame].
class PublishInput extends StatelessWidget {
  const PublishInput({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onSubmitted,
    this.hint,
    this.semanticLabel,
    this.enabled = true,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onSubmitted;
  final String? hint;
  final String? semanticLabel;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Semantics(
      label: semanticLabel,
      textField: true,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        enabled: enabled,
        autocorrect: false,
        enableSuggestions: false,
        onSubmitted: (_) => onSubmitted(),
        style: twText(14, color: dark ? Tw.white : Tw.gray900),
        cursorColor: Tw.primary600,
        decoration: InputDecoration(
          isDense: true,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          disabledBorder: InputBorder.none,
          filled: false,
          hintText: hint,
          hintStyle: twText(14, color: Tw.gray400),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        ),
      ),
    );
  }
}
