import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, TwButton, twText;
import '../../react_builder/panels/panel_shared.dart' show panelFieldDecoration, panelFieldText;

/// builder-settings/SettingsUI.jsx: the small pieces the Site Settings
/// sections share.

const settingsGreen = (
  light: Color(0xFF16A34A),
  dark: Color(0xFF4ADE80),
  bg: Color(0xFFF0FDF4),
  bgDark: Color(0x3314532D),
  border: Color(0xFFBBF7D0),
  borderDark: Color(0x8014532D),
);

Color settingsMuted(BuildContext context) => context.isDark ? Tw.gray500 : Tw.gray400;

/// GroupTitle: a small caps heading with an optional hint.
class SettingsGroupTitle extends StatelessWidget {
  const SettingsGroupTitle(this.title, {super.key, this.hint});

  final String title;
  final String? hint;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title.toUpperCase(),
              style: twText(12, weight: FontWeight.w600, color: context.isDark ? Tw.gray400 : Tw.gray500)
                  .copyWith(letterSpacing: .6)),
          if (hint != null) ...[
            const SizedBox(height: 4),
            Text(hint!, style: twText(12, color: settingsMuted(context))),
          ],
        ]),
      );
}

/// The `text-sm font-medium` label over a field.
class SettingsLabel extends StatelessWidget {
  const SettingsLabel(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(children: [
          Expanded(
            child: Text(text,
                style: twText(14, weight: FontWeight.w500, color: context.isDark ? Tw.gray300 : Tw.gray700)),
          ),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
        ]),
      );
}

/// InfoBox and ErrorBox.
class SettingsCallout extends StatelessWidget {
  const SettingsCallout.info(this.text, {super.key, this.bottom = 20})
      : error = false,
        onRetry = null;
  const SettingsCallout.error(this.text, {super.key, this.bottom = 20, this.onRetry}) : error = true;

  final String text;
  final double bottom;
  final bool error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final fg = error
        ? (dark ? Tw.red300 : Tw.red700)
        : (dark ? const Color(0xFFBFDBFE) : const Color(0xFF1E40AF));
    return Container(
      margin: EdgeInsets.only(bottom: bottom),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: dark ? (error ? Tw.red900 : Tw.blue900).withValues(alpha: .2) : (error ? Tw.red50 : Tw.blue50),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: dark
              ? (error ? Tw.red900 : Tw.blue900).withValues(alpha: .4)
              : (error ? Tw.red200 : const Color(0xFFDBEAFE)),
        ),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(error ? LucideIcons.circleAlert : LucideIcons.info,
              size: 16, color: error ? (dark ? Tw.red400 : Tw.red500) : Tw.blue500),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Wrap(spacing: 4, children: [
            Text(text, style: twText(12, color: fg, lineHeight: 19.5)),
            if (onRetry != null)
              Hoverable(
                onTap: onRetry,
                builder: (h) => Text('Try again'.tr,
                    style: twText(12,
                        weight: FontWeight.w600,
                        color: fg,
                        lineHeight: 19.5,
                        decoration: h ? null : TextDecoration.underline)),
              ),
          ]),
        ),
      ]),
    );
  }
}

/// CopyButton: confirms itself for two seconds. [bare] drops the border so it
/// can sit inside another field's box.
class SettingsCopyButton extends StatefulWidget {
  const SettingsCopyButton({super.key, required this.value, required this.label, this.bare = false});

  final String value;
  final String label;
  final bool bare;

  @override
  State<SettingsCopyButton> createState() => _SettingsCopyButtonState();
}

class _SettingsCopyButtonState extends State<SettingsCopyButton> {
  bool _copied = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    try {
      await Clipboard.setData(ClipboardData(text: widget.value));
    } catch (e) {
      debugPrint('[SettingsUI] Could not copy the ${widget.label}: $e');
      return;
    }
    if (!mounted) return;
    setState(() => _copied = true);
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final green = dark ? settingsGreen.dark : settingsGreen.light;
    return TwButton(
      onTap: widget.value.isEmpty ? null : () => unawaited(_copy()),
      tooltip: _copied ? 'Copied'.tr : 'Copy {label}'.trf({'label': widget.label}),
      padding: EdgeInsets.all(widget.bare ? 6 : 8),
      radius: widget.bare ? 6 : 8,
      color: widget.bare
          ? null
          : _copied
              ? (dark ? settingsGreen.bgDark : settingsGreen.bg)
              : (dark ? Tw.gray800 : Tw.white),
      border: widget.bare
          ? null
          : _copied
              ? (dark ? settingsGreen.borderDark : settingsGreen.border)
              : (dark ? Tw.gray700 : Tw.gray200),
      hoverColor: dark ? Tw.gray700 : (widget.bare ? Tw.gray100 : Tw.gray50),
      child: Icon(_copied ? LucideIcons.check : LucideIcons.copy,
          size: 14, color: _copied ? green : (widget.bare ? settingsMuted(context) : (dark ? Tw.gray400 : Tw.gray600))),
    );
  }
}

/// UnderlineTabs.
class SettingsTabs extends StatelessWidget {
  const SettingsTabs({super.key, required this.tabs, required this.active, required this.onChanged});

  /// (key, label). Labels are English, marked /*tr*/, and translated here.
  final List<(String, String)> tabs;
  final String active;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: dark ? Tw.gray700 : Tw.gray200))),
      // The web scrolls the strip sideways, which a mouse can't easily do: here
      // the gaps tighten in the drawer's narrowest width, then it wraps.
      child: LayoutBuilder(
        builder: (context, box) => Wrap(spacing: box.maxWidth < 420 ? 16 : 24, children: [
          for (final (key, label) in tabs)
            Hoverable(
              onTap: () => onChanged(key),
              builder: (h) {
                final on = key == active;
                final blue = dark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);
                return Container(
                  padding: const EdgeInsets.only(top: 4, bottom: 12),
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(width: 2, color: on ? blue : const Color(0x00000000))),
                  ),
                  child: Text(label.tr,
                      style: twText(14,
                          weight: FontWeight.w500,
                          color: on
                              ? blue
                              : h
                                  ? (dark ? Tw.gray200 : Tw.gray700)
                                  : (dark ? Tw.gray400 : Tw.gray500))),
                );
              },
            ),
        ]),
      ),
    );
  }
}

/// TextField: label, input or textarea, then the error or the help line.
/// [limit] shows a soft counter: over it is allowed (seoFields.js limitTone).
class SettingsTextField extends StatefulWidget {
  const SettingsTextField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.onBlur,
    this.placeholder,
    this.help,
    this.error,
    this.rows = 0,
    this.limit = 0,
    this.mono = false,
  });

  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final VoidCallback? onBlur;
  final String? placeholder;
  final String? help;
  final String? error;

  /// Over 0 makes it a textarea.
  final int rows;
  final int limit;
  final bool mono;

  @override
  State<SettingsTextField> createState() => _SettingsTextFieldState();
}

class _SettingsTextFieldState extends State<SettingsTextField> {
  late final _controller = TextEditingController(text: widget.value);
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) widget.onBlur?.call();
    });
  }

  @override
  void didUpdateWidget(SettingsTextField old) {
    super.didUpdateWidget(old);
    // Another page picked, or the value tidied up on blur.
    if (widget.value != _controller.text) _controller.text = widget.value;
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  Color _tone(bool dark) {
    final length = widget.value.length;
    if (length == 0) return dark ? Tw.gray500 : Tw.gray400;
    if (length > widget.limit) return dark ? Tw.red400 : Tw.red500;
    if (length > widget.limit * .9) return dark ? Tw.amber400 : Tw.amber500;
    return dark ? settingsGreen.dark : settingsGreen.light;
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final area = widget.rows > 0;
    final note = widget.error ?? widget.help;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SettingsLabel(
          widget.label,
          trailing: widget.limit == 0
              ? null
              : Text('${widget.value.length}/${widget.limit}', style: twText(12, color: _tone(dark))),
        ),
        Semantics(
          label: widget.label,
          child: TextField(
            controller: _controller,
            focusNode: _focus,
            onChanged: widget.onChanged,
            minLines: area ? widget.rows : null,
            maxLines: area ? widget.rows * 2 : 1,
            autocorrect: !widget.mono,
            enableSuggestions: !widget.mono,
            style: panelFieldText(context, mono: widget.mono, size: widget.mono ? 12 : 14),
            decoration: panelFieldDecoration(context, hint: widget.placeholder, error: widget.error != null),
          ),
        ),
        if (note != null) ...[
          const SizedBox(height: 6),
          Text(note,
              style: twText(12,
                  color: widget.error != null ? (dark ? Tw.red400 : Tw.red500) : settingsMuted(context))),
        ],
      ]),
    );
  }
}

/// SaveBar: disabled until something changed, so a stray click can't fire a
/// pointless write.
class SettingsSaveBar extends StatelessWidget {
  const SettingsSaveBar({
    super.key,
    required this.onSave,
    required this.saving,
    required this.dirty,
    this.disabled = false,
    this.error = '',
    this.label,
  });

  final VoidCallback onSave;
  final bool saving;
  final bool dirty;
  final bool disabled;
  final String error;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final fg = dark ? Tw.gray900 : Tw.white;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: dark ? Tw.gray800 : Tw.gray200))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (error.isNotEmpty) ...[
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 120),
            child: SingleChildScrollView(
              child: Text(error, style: twText(12, color: dark ? Tw.red400 : Tw.red500, lineHeight: 19.5)),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Row(children: [
          Expanded(
            child: Text(dirty ? 'You have unsaved changes'.tr : 'All changes saved'.tr,
                style: twText(12, color: settingsMuted(context))),
          ),
          const SizedBox(width: 12),
          TwButton(
            onTap: saving || !dirty || disabled ? null : onSave,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            color: dark ? Tw.white : Tw.gray900,
            hoverColor: dark ? Tw.gray100 : Tw.gray800,
            disabledOpacity: .4,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (saving) ...[SpinIcon(size: 16, color: fg), const SizedBox(width: 8)],
              Text(saving ? 'Saving…'.tr : label ?? 'Save Changes'.tr, style: twText(14, weight: FontWeight.w600, color: fg)),
            ]),
          ),
        ]),
      ]),
    );
  }
}

/// The centred spinner line of a section that is loading.
class SettingsLoading extends StatelessWidget {
  const SettingsLoading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 80),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          SpinIcon(size: 20, color: settingsMuted(context)),
          const SizedBox(width: 8),
          Flexible(child: Text(text, style: twText(14, color: settingsMuted(context)))),
        ]),
      );
}

/// A button with a leading icon (or its spinner) and a label.
class SettingsButton extends StatelessWidget {
  const SettingsButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.busy = false,
    this.tooltip,
    this.color,
    this.hoverColor,
    this.border,
    this.foreground = Tw.white,
    this.weight = FontWeight.w600,
    this.disabledOpacity = .5,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool busy;
  final String? tooltip;
  final Color? color;
  final Color? hoverColor;
  final Color? border;
  final Color foreground;
  final FontWeight weight;
  final double disabledOpacity;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => TwButton(
        onTap: onTap,
        tooltip: tooltip == null || tooltip!.isEmpty ? null : tooltip,
        padding: padding,
        color: color,
        hoverColor: hoverColor,
        border: border,
        disabledOpacity: disabledOpacity,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (busy || icon != null) ...[
            busy ? SpinIcon(size: 16, color: foreground) : Icon(icon, size: 16, color: foreground),
            const SizedBox(width: 8),
          ],
          Flexible(child: Text(label, style: twText(14, weight: weight, color: foreground))),
        ]),
      );
}
