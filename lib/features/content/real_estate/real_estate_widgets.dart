import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/popover.dart';
import '../../../core/widgets/tw_breakpoints.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, twText, SpinIcon;
import '../widgets/content_collection.dart' show Pulse;

/// Pieces both real-estate pages and their drawers share: the page header
/// (the pages' own `bg-primary-600` buttons, not the navy ContentPageHeader
/// ones), the stat cards, the form controls behind `inputCls`, the right-hand
/// drawer the modals open in, and Toast.jsx for messages raised inside it.

// ── Tailwind colours not in Tw ──────────────────────────────────────────────

abstract final class ReColors {
  static const purple100 = Color(0xFFF3E8FF);
  static const purple400 = Color(0xFFC084FC);
  static const purple600 = Color(0xFF9333EA);
  static const purple900 = Color(0xFF581C87);
  static const teal400 = Color(0xFF2DD4BF);
  static const teal600 = Color(0xFF0D9488);
  static const teal900 = Color(0xFF134E4A);
  static const orange100 = Color(0xFFFFEDD5);
  static const orange400 = Color(0xFFFB923C);
  static const orange900 = Color(0xFF7C2D12);
  static const blue100 = Color(0xFFDBEAFE);
  static const blue400 = Color(0xFF60A5FA);
  static const blue600 = Color(0xFF2563EB);
  static const green200 = Color(0xFFBBF7D0);
  static const green400 = Color(0xFF4ADE80);
  static const green500 = Color(0xFF22C55E);
  static const violet50 = Color(0xFFF5F3FF);
  static const violet200 = Color(0xFFDDD6FE);
  static const violet300 = Color(0xFFC4B5FD);
  static const violet400 = Color(0xFFA78BFA);
  static const violet600 = Color(0xFF7C3AED);
  static const violet700 = Color(0xFF6D28D9);
  static const violet800 = Color(0xFF5B21B6);
  static const violet950 = Color(0xFF2E1065);
  static const rose500 = Color(0xFFF43F5E);
  static const primary950 = AppColors.primary700;
}

// ── Material-style SVG glyphs the pages inline ──────────────────────────────

abstract final class ReGlyphs {
  static const home = 'M10 20v-6h4v6h5v-8h3L12 3 2 12h3v8z';
  static const check = 'M9 16.17L4.83 12l-1.42 1.41L9 19 21 7l-1.41-1.41z';
  static const mail =
      'M20 4H4c-1.1 0-2 .9-2 2v12c0 1.1.9 2 2 2h16c1.1 0 2-.9 2-2V6c0-1.1-.9-2-2-2zm0 4l-8 5-8-5V6l8 5 8-5v2z';
  static const star = 'M12 17.27L18.18 21l-1.64-7.03L22 9.24l-7.19-.61L12 2 9.19 8.63 2 9.24l5.46 4.73L5.82 21z';
  static const alert =
      'M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2zm1 15h-2v-2h2v2zm0-4h-2V7h2v6z';
}

class SvgGlyph extends StatelessWidget {
  const SvgGlyph(this.path, {super.key, this.size = 26, required this.color});

  final String path;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => SvgPicture.string(
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="$path"/></svg>',
        width: size,
        height: size,
        colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      );
}

// ── Page header ─────────────────────────────────────────────────────────────

class ReHeaderButton {
  const ReHeaderButton({required this.label, required this.icon, required this.onTap, this.horizontalPadding = 12});
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final double horizontalPadding;
}

/// `flex items-center mb-12 justify-between`: breadcrumb, a 600px title block,
/// and the two pill buttons.
class RePageHeader extends StatelessWidget {
  const RePageHeader({
    super.key,
    required this.crumbs,
    required this.title,
    required this.subtitle,
    required this.secondary,
    required this.primary,
  });

  final List<Crumb> crumbs;
  final String title;
  final String subtitle;
  final ReHeaderButton secondary;
  final ReHeaderButton primary;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 48),
      child: PhoneStack(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Breadcrumb(items: crumbs),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: twText(30, lineHeight: 36, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
                const SizedBox(height: 4),
                Text(subtitle,
                    style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray400 : Tw.gray800)),
              ]),
            ),
          ]),
        ),
        const SizedBox(width: 16),
        Wrap(spacing: 12, runSpacing: 8, children: [
          _HeaderPill(button: secondary, primary: false),
          _HeaderPill(button: primary, primary: true),
        ]),
      ]),
    );
  }
}

class _HeaderPill extends StatelessWidget {
  const _HeaderPill({required this.button, required this.primary});

  final ReHeaderButton button;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: button.onTap,
      builder: (hover) {
        final Color bg;
        final Color fg;
        if (primary) {
          // bg-primary-600 hover:bg-primary-700 text-white shadow-lg
          bg = hover ? Tw.primary700 : Tw.primary600;
          fg = Tw.white;
        } else {
          // bg-primary-100 text-primary-600 hover:bg-primary-700 hover:text-white
          // dark:bg-dark-card dark:text-primary-400 dark:hover:bg-primary-900/10
          bg = hover
              ? (dark ? Tw.primary900.withValues(alpha: .1) : Tw.primary700)
              : (dark ? Tw.darkCard : Tw.primary100);
          fg = hover && !dark ? Tw.white : (dark ? Tw.primary400 : Tw.primary600);
        }
        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: EdgeInsets.symmetric(horizontal: button.horizontalPadding, vertical: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
            boxShadow: primary ? Tw.shadowLg : null,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(button.icon, size: 20, color: fg),
            const SizedBox(width: 8),
            Flexible(child: Text(button.label, style: twText(14, weight: FontWeight.w600, color: fg))),
          ]),
        );
      },
    );
  }
}

// ── Stat cards ──────────────────────────────────────────────────────────────

class ReStat {
  const ReStat({required this.title, required this.value, required this.icon, required this.tone});
  final String title;
  final String value;
  final Widget Function(Color color) icon;

  /// (light bg, light fg, dark bg, dark fg)
  final (Color, Color, Color, Color) tone;
}

const statPurple = (ReColors.purple100, ReColors.purple600, Color(0x4D581C87), ReColors.purple400);
const statTeal = (Tw.teal100, ReColors.teal600, Color(0x4D134E4A), ReColors.teal400);
const statOrange = (ReColors.orange100, Tw.orange600, Color(0x4D7C2D12), ReColors.orange400);
const statBlue = (ReColors.blue100, ReColors.blue600, Color(0x4D1E3A8A), ReColors.blue400);

/// `grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-6`.
class ReStatGrid extends StatelessWidget {
  const ReStatGrid({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final columns = twColumns(context, md: 2, lg: 4);
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += columns) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 24));
      rows.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var c = 0; c < columns; c++) ...[
          if (c > 0) const SizedBox(width: 24),
          Expanded(child: i + c < children.length ? children[i + c] : const SizedBox()),
        ],
      ]));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }
}

class _StatShell extends StatefulWidget {
  const _StatShell({required this.verticalPadding, required this.child, this.interactive = true});

  final double verticalPadding;
  final Widget child;
  final bool interactive;

  @override
  State<_StatShell> createState() => _StatShellState();
}

class _StatShellState extends State<_StatShell> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return MouseRegion(
      // `cursor-pointer hover:shadow` with no click handler, as on the web.
      cursor: widget.interactive ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: EdgeInsets.symmetric(horizontal: 24, vertical: widget.verticalPadding),
        decoration: BoxDecoration(
          color: dark ? Tw.darkCard : Tw.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
          boxShadow: widget.interactive && _hover ? Tw.shadow : null,
        ),
        child: widget.child,
      ),
    );
  }
}

class ReStatCard extends StatelessWidget {
  const ReStatCard({super.key, required this.stat, this.verticalPadding = 48});

  final ReStat stat;
  final double verticalPadding;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final (lbg, lfg, dbg, dfg) = stat.tone;
    return _StatShell(
      verticalPadding: verticalPadding,
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(stat.title, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.gray400 : Tw.gray600)),
            const SizedBox(height: 4),
            Text(stat.value, style: twText(30, lineHeight: 36, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
          ]),
        ),
        Container(
          width: 56,
          height: 56,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: dark ? dbg : lbg, borderRadius: BorderRadius.circular(8)),
          child: stat.icon(dark ? dfg : lfg),
        ),
      ]),
    );
  }
}

/// StatsShimmer in real-estate-management/page.jsx.
class ReStatsShimmer extends StatelessWidget {
  const ReStatsShimmer({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final c = dark ? Tw.gray700 : Tw.gray200;
    Widget bar(double w, double h) =>
        Container(width: w, height: h, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(8)));
    return Pulse(
      child: ReStatGrid(children: [
        for (var i = 0; i < 4; i++)
          _StatShell(
            verticalPadding: 48,
            interactive: false,
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  bar(80, 12),
                  const SizedBox(height: 12),
                  bar(48, 32),
                ]),
              ),
              bar(56, 56),
            ]),
          ),
      ]),
    );
  }
}

/// `text-sm text-red-600 dark:text-red-400` under the collection.
class ReLoadError extends StatelessWidget {
  const ReLoadError(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 24),
        child: Text(message, style: twText(14, color: context.isDark ? Tw.red400 : Tw.red600)),
      );
}

// ── Form controls (inputCls) ────────────────────────────────────────────────

/// `block text-sm font-semibold text-gray-900 dark:text-white mb-2`.
class ReLabel extends StatelessWidget {
  const ReLabel(this.text, {super.key, this.required = false, this.aside, this.bottom = 8});

  final String text;
  final bool required;
  final String? aside;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Text.rich(TextSpan(
        style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900),
        children: [
          TextSpan(text: text),
          if (required) const TextSpan(text: ' *', style: TextStyle(color: Tw.red500)),
          if (aside != null)
            TextSpan(text: ' $aside', style: const TextStyle(color: Tw.gray400, fontWeight: FontWeight.w400)),
        ],
      )),
    );
  }
}

/// The input box: `px-4 py-3 border rounded-lg`, `focus:ring-2 ring-primary-500`.
BoxDecoration reFieldDecoration(BuildContext context, {required bool focused, bool hover = false, Color? ring, Color? border, Color? fill}) {
  final dark = context.isDark;
  return BoxDecoration(
    color: fill ?? (dark ? Tw.darkBg : Tw.white),
    borderRadius: BorderRadius.circular(8),
    border: Border.all(color: hover ? Tw.primary600 : (border ?? (dark ? Tw.darkBorder : Tw.gray300))),
    boxShadow: focused ? [BoxShadow(color: ring ?? Tw.primary500, spreadRadius: 2)] : null,
  );
}

class ReInput extends StatefulWidget {
  const ReInput({
    super.key,
    required this.controller,
    this.placeholder,
    this.rows = 1,
    this.onChanged,
    this.onSubmitted,
    this.number = false,
    this.keyboardType,
    this.autofocus = false,
    this.dense = false,
    this.ring,
    this.border,
  });

  final TextEditingController controller;
  final String? placeholder;

  /// `<textarea rows>`; 1 is a single-line `<input>`.
  final int rows;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// `type="number"`.
  final bool number;
  final TextInputType? keyboardType;
  final bool autofocus;

  /// `px-3 py-2` instead of `px-4 py-3`.
  final bool dense;
  final Color? ring;
  final Color? border;

  @override
  State<ReInput> createState() => _ReInputState();
}

class _ReInputState extends State<ReInput> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final multi = widget.rows > 1;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      decoration: reFieldDecoration(context, focused: _focus.hasFocus, ring: widget.ring, border: widget.border),
      child: TextField(
        controller: widget.controller,
        focusNode: _focus,
        autofocus: widget.autofocus,
        minLines: widget.rows,
        maxLines: widget.rows,
        onChanged: widget.onChanged,
        onSubmitted: widget.onSubmitted,
        keyboardType: widget.number
            ? const TextInputType.numberWithOptions(decimal: true, signed: true)
            : (widget.keyboardType ?? (multi ? TextInputType.multiline : TextInputType.text)),
        inputFormatters: widget.number ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.eE+\-]'))] : null,
        style: twText(14, color: dark ? Tw.white : Tw.gray900),
        cursorColor: dark ? Tw.white : Tw.gray900,
        decoration: InputDecoration(
          isDense: true,
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: widget.dense
              ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
              : const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          hintText: widget.placeholder,
          hintStyle: twText(14, color: Tw.gray400),
        ),
      ),
    );
  }
}

class ReOption {
  const ReOption(this.value, this.label, {this.disabled = false});
  final String value;
  final String label;
  final bool disabled;
}

/// A `<select>` with inputCls. Like the browser, a value with no matching
/// option shows the first option.
class ReSelect extends StatelessWidget {
  const ReSelect({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.enabled = true,
    this.hoverAccent = false,
    this.border,
  });

  final String value;
  final List<ReOption> options;
  final ValueChanged<String> onChanged;
  final bool enabled;

  /// `cursor-pointer hover:border-primary-600`.
  final bool hoverAccent;
  final Color? border;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final selected = options.where((o) => o.value == value).firstOrNull ?? options.firstOrNull;
    return LayoutBuilder(builder: (context, box) {
      final width = box.maxWidth.isFinite ? box.maxWidth : 240.0;
      return Popover(
        offset: const Offset(0, 4),
        anchor: (context, toggle, open) => MouseRegion(
          cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.forbidden,
          child: Hoverable(
            onTap: enabled ? toggle : null,
            builder: (hover) => Opacity(
              opacity: enabled ? 1 : .5,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: reFieldDecoration(context,
                    focused: open, hover: hoverAccent && hover && enabled, border: border),
                child: Row(children: [
                  Expanded(
                    child: Text(selected?.label ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: twText(14, color: dark ? Tw.white : Tw.gray900)),
                  ),
                  const SizedBox(width: 8),
                  Icon(LucideIcons.chevronDown, size: 16, color: dark ? Tw.gray400 : Tw.gray500),
                ]),
              ),
            ),
          ),
        ),
        panel: (context, close) => PopoverCard(
          width: width,
          radius: 8,
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 300),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final o in options)
                    Hoverable(
                      onTap: o.disabled
                          ? null
                          : () {
                              close();
                              if (o.value != value) onChanged(o.value);
                            },
                      builder: (hover) {
                        final active = selected == o;
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          color: active
                              ? (dark ? Tw.primary900.withValues(alpha: .4) : Tw.primary50)
                              : (hover && !o.disabled ? (dark ? Tw.gray800 : Tw.gray100) : null),
                          child: Row(children: [
                            Expanded(
                              child: Text(o.label,
                                  style: twText(14,
                                      weight: active ? FontWeight.w600 : FontWeight.w400,
                                      color: o.disabled
                                          ? Tw.gray400
                                          : active
                                              ? (dark ? Tw.primary400 : Tw.primary600)
                                              : (dark ? Tw.gray200 : Tw.gray700))),
                            ),
                            if (active) Icon(LucideIcons.check, size: 14, color: dark ? Tw.primary400 : Tw.primary600),
                          ]),
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    });
  }
}

/// `flex items-center gap-2 px-4 py-3 border rounded-lg bg-gray-50` + Loader2.
class ReLoadingBox extends StatelessWidget {
  const ReLoadingBox(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: dark ? Tw.gray800 : Tw.gray50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
      ),
      child: Row(children: [
        const SpinIcon(size: 20, color: Tw.primary600),
        const SizedBox(width: 8),
        Flexible(child: Text(text, overflow: TextOverflow.ellipsis, style: twText(14, color: Tw.gray500))),
      ]),
    );
  }
}

/// The projects error box with its Retry link.
class ReErrorBox extends StatelessWidget {
  const ReErrorBox({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: dark ? Tw.red900.withValues(alpha: .2) : Tw.red50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Tw.red300),
      ),
      child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text('Error: {message}'.trf({'message': message}), style: twText(14, color: dark ? Tw.red300 : Tw.red700)),
        const SizedBox(width: 8),
        Hoverable(
          onTap: onRetry,
          builder: (_) => Text('Retry'.tr, style: twText(14, color: ReColors.blue600, decoration: TextDecoration.underline)),
        ),
      ]),
    );
  }
}

/// The drawers' close button: `p-2 hover:bg-gray-100 rounded-lg` + X.
class ReCloseButton extends StatelessWidget {
  const ReCloseButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      tooltip: 'Close'.tr,
      onTap: onTap,
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: hover ? (dark ? Tw.darkBg : Tw.gray100) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(LucideIcons.x, size: 20, color: dark ? Tw.gray400 : Tw.gray500),
      ),
    );
  }
}

/// A solid button in the drawers' footers (base text size, font-semibold).
class ReSolidButton extends StatelessWidget {
  const ReSolidButton({
    super.key,
    required this.label,
    required this.onTap,
    required this.color,
    required this.hoverColor,
    this.disabledColor,
    this.disabledOpacity = .5,
    this.pill = false,
    this.horizontalPadding = 16,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onTap;
  final Color color;
  final Color hoverColor;

  /// Shown instead of [color] when disabled (e.g. `bg-primary-400`); when
  /// null the button fades by [disabledOpacity].
  final Color? disabledColor;
  final double disabledOpacity;
  final bool pill;
  final double horizontalPadding;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.forbidden,
      child: Hoverable(
        onTap: onTap,
        builder: (hover) => Opacity(
          opacity: enabled || disabledColor != null ? 1 : disabledOpacity,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: EdgeInsets.symmetric(horizontal: horizontalPadding, vertical: 8),
            decoration: BoxDecoration(
              color: !enabled && disabledColor != null ? disabledColor : (enabled && hover ? hoverColor : color),
              borderRadius: BorderRadius.circular(pill ? 999 : 8),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (busy) ...[const SpinIcon(size: 16, color: Tw.white), const SizedBox(width: 8)],
              Text(label, style: twText(16, weight: FontWeight.w600, color: Tw.white)),
            ]),
          ),
        ),
      ),
    );
  }
}

// ── The right-hand drawer ───────────────────────────────────────────────────

enum DrawerEntrance { slideInRight, scaleIn }

/// `fixed inset-0 bg-black/50 flex justify-end` + a full-height `max-w-3xl`
/// panel. The backdrop does not close it (no click handler on the web); the
/// panel handles Esc itself so it can refuse while saving.
Future<T?> showRealEstateDrawer<T>(BuildContext context,
    {required WidgetBuilder builder, DrawerEntrance entrance = DrawerEntrance.slideInRight}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: false,
    barrierColor: const Color(0x80000000),
    transitionDuration: const Duration(milliseconds: 300),
    pageBuilder: (context, _, _) => SafeArea(child: Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 768),
        child: SizedBox.expand(child: Builder(builder: builder)),
      ),
    )),
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(parent: animation, curve: Curves.easeOut);
      return switch (entrance) {
        DrawerEntrance.slideInRight => SlideTransition(
            position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(curved),
            child: child,
          ),
        DrawerEntrance.scaleIn => FadeTransition(
            opacity: curved,
            child: ScaleTransition(scale: Tween(begin: .95, end: 1.0).animate(curved), child: child),
          ),
      };
    },
  );
}

/// The panel itself: Esc → [onEscape], white/dark-card surface, shadow-2xl,
/// and Toast.jsx painted at its top right.
class ReDrawerPanel extends StatelessWidget {
  const ReDrawerPanel({super.key, required this.onEscape, required this.child, this.toast, this.radius = 0});

  final VoidCallback onEscape;
  final Widget child;
  final ReToastData? toast;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): onEscape},
      child: FocusScope(
        autofocus: true,
        child: Material(
          color: dark ? Tw.darkCard : Tw.white,
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.circular(radius),
          shadowColor: Colors.black,
          elevation: 24,
          child: Stack(children: [
            Positioned.fill(child: child),
            if (toast != null) Positioned(top: 20, right: 24, child: ReToast(data: toast!)),
          ]),
        ),
      ),
    );
  }
}

// ── Toast.jsx ───────────────────────────────────────────────────────────────

class ReToastData {
  const ReToastData(this.message, {this.error = false, required this.onClose});
  final String message;
  final bool error;
  final VoidCallback onClose;
}

/// The modals' `showToast(message, type)`: one toast at a time, gone after 3 s.
mixin ReToastHost<T extends StatefulWidget> on State<T> {
  ReToastData? toast;
  Timer? _toastTimer;

  void showDrawerToast(String message, {bool error = false}) {
    _toastTimer?.cancel();
    setState(() => toast = ReToastData(message, error: error, onClose: hideDrawerToast));
    _toastTimer = Timer(const Duration(seconds: 3), hideDrawerToast);
  }

  void hideDrawerToast() {
    _toastTimer?.cancel();
    if (mounted && toast != null) setState(() => toast = null);
  }

  @override
  void dispose() {
    _toastTimer?.cancel();
    super.dispose();
  }
}

class ReToast extends StatelessWidget {
  const ReToast({super.key, required this.data});

  final ReToastData data;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final error = data.error;
    final accent = error ? const [Tw.red400, ReColors.rose500] : const [ReColors.green400, Tw.emerald500];
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: math.min(420, MediaQuery.sizeOf(context).width - 48)),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: (dark ? Tw.gray900 : Tw.white).withValues(alpha: .9),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: error
                ? (dark ? Tw.red500.withValues(alpha: .3) : Tw.red200.withValues(alpha: .5))
                : (dark ? ReColors.green500.withValues(alpha: .3) : ReColors.green200.withValues(alpha: .5)),
          ),
          boxShadow: Tw.shadowSm,
        ),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              width: 8,
              foregroundDecoration: BoxDecoration(color: Tw.white.withValues(alpha: .7)),
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: accent),
              ),
            ),
            Flexible(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 12, 20),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(error ? LucideIcons.circleX : LucideIcons.circleCheck,
                      size: 20,
                      color: error ? (dark ? Tw.red400 : Tw.red500) : (dark ? ReColors.green400 : ReColors.green500)),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(data.message,
                        style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)
                            .copyWith(letterSpacing: .35)),
                  ),
                  const SizedBox(width: 12),
                  Hoverable(
                    tooltip: 'Dismiss'.tr,
                    onTap: data.onClose,
                    builder: (hover) => AnimatedScale(
                      scale: hover ? 1.1 : 1,
                      duration: const Duration(milliseconds: 200),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: hover ? (dark ? Tw.gray700 : Tw.gray200).withValues(alpha: .5) : null,
                        ),
                        child: Icon(LucideIcons.x, size: 16, color: dark ? Tw.gray300 : Tw.gray600),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
