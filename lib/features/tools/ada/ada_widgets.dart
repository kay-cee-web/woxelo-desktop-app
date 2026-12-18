import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/navigation/app_links.dart';
import '../../../core/theme/app_colors.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, WoxeloDialogBusy, twText;

/// Building blocks shared by the three ADA Compliance screens.

// ── Tailwind colours not in [Tw] ─────────────────────────────────────────────

abstract final class AdaColors {
  static const gray950 = Color(0xFF030712);
  static const green100 = Color(0xFFDCFCE7);
  static const green400 = Color(0xFF4ADE80);
  static const green500 = Color(0xFF22C55E);
  static const green600 = Color(0xFF16A34A);
  static const green700 = Color(0xFF15803D);
  static const green900 = Color(0xFF14532D);
  static const red100 = Color(0xFFFEE2E2);
  static const yellow500 = Color(0xFFEAB308);
  static const emerald50 = Color(0xFFECFDF5);
  static const teal50 = Color(0xFFF0FDFA);

  /// Text that inherits the page colour: globals.css leaves `body` unstyled,
  /// so anything without a text class is browser black.
  static const inherit = Colors.black;
}

/// `router.push(path)` for the ADA sub-pages. Falls back to the browser when
/// no router is mounted (or the route isn't registered yet).
void adaGo(BuildContext context, String path) {
  final router = GoRouter.maybeOf(context);
  if (router == null) {
    AppLinks.openWeb(path);
    return;
  }
  router.go(path);
}

// ── Focusable click target ───────────────────────────────────────────────────

/// A button-like target: hand cursor, hover state, keyboard focus and
/// Enter/Space activation, optional tooltip.
class AdaTap extends StatefulWidget {
  const AdaTap({super.key, required this.builder, this.onTap, this.tooltip, this.focusNode, this.autofocus = false});

  final Widget Function(bool hover, bool focused) builder;
  final VoidCallback? onTap;
  final String? tooltip;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  State<AdaTap> createState() => _AdaTapState();
}

class _AdaTapState extends State<AdaTap> {
  bool _hover = false;
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final Widget child = MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: FocusableActionDetector(
        enabled: enabled,
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        mouseCursor: MouseCursor.defer,
        onShowFocusHighlight: (v) => setState(() => _focus = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
            widget.onTap?.call();
            return null;
          }),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: widget.builder(_hover, _focus && enabled),
        ),
      ),
    );
    return widget.tooltip == null ? child : Tooltip(message: widget.tooltip!, child: child);
  }
}

/// A Tailwind button on [AdaTap]: background, border and their hover
/// variants, radius, shadow and `disabled:opacity-*`.
class AdaButton extends StatelessWidget {
  const AdaButton({
    super.key,
    required this.builder,
    required this.onTap,
    this.padding = EdgeInsets.zero,
    this.color,
    this.hoverColor,
    this.border,
    this.hoverBorder,
    this.borderWidth = 1,
    this.radius = 8,
    this.borderRadius,
    this.shadow,
    this.disabledOpacity = .5,
    this.tooltip,
    this.width,
    this.height,
    this.alignment,
    this.autofocus = false,
  });

  final Widget Function(bool hover) builder;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? hoverColor;
  final Color? border;
  final Color? hoverBorder;
  final double borderWidth;
  final double radius;
  final BorderRadius? borderRadius;
  final List<BoxShadow>? shadow;
  final double disabledOpacity;
  final String? tooltip;
  final double? width;
  final double? height;
  final AlignmentGeometry? alignment;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1 : disabledOpacity,
      child: AdaTap(
        onTap: onTap,
        tooltip: tooltip,
        autofocus: autofocus,
        builder: (hover, focused) {
          final h = hover && enabled;
          final b = h && hoverBorder != null ? hoverBorder : border;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: width,
            height: height,
            alignment: alignment,
            padding: padding,
            decoration: BoxDecoration(
              color: h && hoverColor != null ? hoverColor : color,
              borderRadius: borderRadius ?? BorderRadius.circular(radius),
              border: b == null ? null : Border.all(color: b, width: borderWidth),
              boxShadow: [
                ...?shadow,
                if (focused) const BoxShadow(color: Tw.primary500, spreadRadius: 2),
              ],
            ),
            child: builder(h),
          );
        },
      ),
    );
  }
}

// ── The web's inline spinner SVG ─────────────────────────────────────────────

/// `<svg className="animate-spin">` with the 25% ring and 75% quarter wedge.
class AdaSpinner extends StatefulWidget {
  const AdaSpinner({super.key, this.size = 16, this.color = Colors.white});

  final double size;
  final Color color;

  @override
  State<AdaSpinner> createState() => _AdaSpinnerState();
}

class _AdaSpinnerState extends State<AdaSpinner> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
        turns: _controller,
        child: CustomPaint(size: Size.square(widget.size), painter: _SpinnerPainter(widget.color)),
      );
}

class _SpinnerPainter extends CustomPainter {
  _SpinnerPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    canvas.scale(s);
    canvas.drawCircle(
      const Offset(12, 12),
      10,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = color.withValues(alpha: .25),
    );
    // M4 12a8 8 0 018-8v8H4z
    final wedge = Path()
      ..moveTo(4, 12)
      ..arcToPoint(const Offset(12, 4), radius: const Radius.circular(8))
      ..lineTo(12, 12)
      ..close();
    canvas.drawPath(wedge, Paint()..color = color.withValues(alpha: .75));
  }

  @override
  bool shouldRepaint(_SpinnerPainter old) => old.color != color;
}

// ── Modal frame ──────────────────────────────────────────────────────────────

/// The web's `fixed inset-0 bg-black/xx backdrop-blur-sm flex` overlays.
/// Esc closes unless the body marked itself busy via [WoxeloDialogBusy];
/// [dismissOnBarrier] mirrors an `onClick={onClose}` on the backdrop.
Future<T?> showAdaDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  Alignment alignment = Alignment.center,
  EdgeInsets padding = const EdgeInsets.all(16),
  Color barrierColor = const Color(0x99000000),
  bool dismissOnBarrier = false,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 150),
    pageBuilder: (context, _, _) => SafeArea(child: _AdaDialogFrame(
      alignment: alignment,
      padding: padding,
      barrierColor: barrierColor,
      dismissOnBarrier: dismissOnBarrier,
      child: Builder(builder: builder),
    )),
    transitionBuilder: (context, animation, _, child) => FadeTransition(opacity: animation, child: child),
  );
}

class _AdaDialogFrame extends StatefulWidget {
  const _AdaDialogFrame({
    required this.alignment,
    required this.padding,
    required this.barrierColor,
    required this.dismissOnBarrier,
    required this.child,
  });

  final Alignment alignment;
  final EdgeInsets padding;
  final Color barrierColor;
  final bool dismissOnBarrier;
  final Widget child;

  @override
  State<_AdaDialogFrame> createState() => _AdaDialogFrameState();
}

class _AdaDialogFrameState extends State<_AdaDialogFrame> {
  final _busy = ValueNotifier(false);
  final _focus = FocusNode(debugLabel: 'ada dialog');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_focus.hasFocus) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _busy.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _close() {
    if (!_busy.value) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: _busy,
      builder: (context, busy, child) => PopScope(canPop: !busy, child: child!),
      child: WoxeloDialogBusy(
        notifier: _busy,
        child: CallbackShortcuts(
          bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
          child: Focus(
            focusNode: _focus,
            child: ScaffoldMessenger(
              child: Scaffold(
                backgroundColor: Colors.transparent,
                body: Stack(children: [
                  Positioned.fill(
                    child: GestureDetector(
                      onTap: widget.dismissOnBarrier ? _close : null,
                      child: ClipRect(
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                          child: ColoredBox(color: widget.barrierColor),
                        ),
                      ),
                    ),
                  ),
                  Align(
                    alignment: widget.alignment,
                    child: Padding(
                      padding: widget.padding,
                      child: Material(type: MaterialType.transparency, child: widget.child),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

void setAdaDialogBusy(BuildContext context, bool busy) => WoxeloDialogBusy.of(context)?.value = busy;

// ── Text input ───────────────────────────────────────────────────────────────

class AdaFieldStyle {
  const AdaFieldStyle({
    required this.fontSize,
    required this.padding,
    this.radius = 8,
    required this.bg,
    required this.bgDark,
    required this.border,
    required this.borderDark,
    this.focusBg,
    this.focusBorder,
  });

  /// Create-widget modal: `pl-10 pr-4 py-2.5 border-gray-200 dark:border-gray-700
  /// bg-gray-50 dark:bg-gray-800 text-sm focus:border-primary-500 focus:bg-white`.
  static const modal = AdaFieldStyle(
    fontSize: 14,
    padding: EdgeInsets.fromLTRB(40, 10, 16, 10),
    bg: Tw.gray50,
    bgDark: Tw.gray800,
    border: Tw.gray200,
    borderDark: Tw.gray700,
    focusBg: Tw.white,
    focusBorder: Tw.primary500,
  );

  /// Settings form: `px-2.5 py-2 border-gray-200 dark:border-gray-700 bg-gray-50
  /// dark:bg-gray-800 text-xs`.
  static const settings = AdaFieldStyle(
    fontSize: 12,
    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    bg: Tw.gray50,
    bgDark: Tw.gray800,
    border: Tw.gray200,
    borderDark: Tw.gray700,
  );

  /// Tag input: `px-2.5 py-1.5 ... text-xs focus:border-primary-500`.
  static const tag = AdaFieldStyle(
    fontSize: 12,
    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    bg: Tw.gray50,
    bgDark: Tw.gray800,
    border: Tw.gray200,
    borderDark: Tw.gray700,
    focusBorder: Tw.primary500,
  );

  /// List toolbar: `px-3 py-2 border-gray-300 dark:border-dark-border bg-white
  /// dark:bg-dark-bg text-sm`.
  static const toolbar = AdaFieldStyle(
    fontSize: 14,
    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    bg: Tw.white,
    bgDark: Tw.darkBg,
    border: Tw.gray300,
    borderDark: Tw.darkBorder,
  );

  final double fontSize;
  final EdgeInsets padding;
  final double radius;
  final Color bg;
  final Color bgDark;
  final Color border;
  final Color borderDark;
  final Color? focusBg;
  final Color? focusBorder;
}

class AdaInput extends StatefulWidget {
  const AdaInput({
    super.key,
    required this.controller,
    this.style = AdaFieldStyle.modal,
    this.placeholder,
    this.icon,
    this.errorBorder,
    this.onChanged,
    this.onSubmitted,
    this.keyboardType,
    this.inputFormatters,
    this.maxLength,
    this.autofocus = false,
    this.height,
  });

  final TextEditingController controller;
  final AdaFieldStyle style;
  final String? placeholder;

  /// Left icon at `left-3.5`, 16px gray-400.
  final IconData? icon;

  /// Overrides the border colour (validation errors).
  final Color? errorBorder;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final int? maxLength;
  final bool autofocus;
  final double? height;

  @override
  State<AdaInput> createState() => _AdaInputState();
}

class _AdaInputState extends State<AdaInput> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_changed);
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _focus.removeListener(_changed);
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final s = widget.style;
    final focused = _focus.hasFocus;
    final border = widget.errorBorder ??
        (focused && s.focusBorder != null ? s.focusBorder! : (dark ? s.borderDark : s.border));
    final bg = focused && s.focusBg != null && !dark ? s.focusBg! : (dark ? s.bgDark : s.bg);
    final text = dark ? Tw.white : Tw.gray900;
    return MouseRegion(
      cursor: SystemMouseCursors.text,
      child: GestureDetector(
        onTap: _focus.requestFocus,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: widget.height,
          alignment: Alignment.centerLeft,
          padding: s.padding,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(s.radius),
            border: Border.all(color: border),
            boxShadow: focused ? const [BoxShadow(color: Tw.primary500, spreadRadius: 2)] : null,
          ),
          child: Stack(clipBehavior: Clip.none, alignment: Alignment.centerLeft, children: [
            if (widget.icon != null)
              Positioned(
                left: 14 - s.padding.left,
                child: Icon(widget.icon, size: 16, color: Tw.gray400),
              ),
            TextField(
              controller: widget.controller,
              focusNode: _focus,
              autofocus: widget.autofocus,
              maxLines: 1,
              maxLength: widget.maxLength,
              keyboardType: widget.keyboardType,
              inputFormatters: widget.inputFormatters,
              onChanged: widget.onChanged,
              onSubmitted: widget.onSubmitted,
              style: twText(s.fontSize, color: text),
              cursorColor: text,
              decoration: InputDecoration(
                isCollapsed: true, contentPadding: EdgeInsets.zero,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                counterText: '',
                hintText: widget.placeholder,
                hintStyle: twText(s.fontSize, color: dark ? Tw.gray400 : Tw.gray500),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

// ── <input type="checkbox" className="w-4 h-4 accent-primary-600"> ───────────

class AdaCheckbox extends StatelessWidget {
  const AdaCheckbox({super.key, required this.value, required this.onChanged, this.tooltip});

  final bool value;
  final VoidCallback onChanged;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    return AdaTap(
      onTap: onChanged,
      tooltip: tooltip,
      builder: (hover, focused) => Container(
        width: 16,
        height: 16,
        decoration: BoxDecoration(
          color: value ? (hover ? Tw.primary700 : Tw.primary600) : Tw.white,
          borderRadius: BorderRadius.circular(3),
          border: value ? null : Border.all(color: hover ? const Color(0xFF4F4F4F) : const Color(0xFF767676)),
          boxShadow: focused ? const [BoxShadow(color: Tw.primary500, spreadRadius: 2)] : null,
        ),
        child: value ? const Icon(LucideIcons.check, size: 12, color: Tw.white) : null,
      ),
    );
  }
}

// ── role="switch" toggles ────────────────────────────────────────────────────

/// `h-6 w-11` (large) or `h-5 w-9` (small) switch with a 2px transparent
/// border, `bg-primary-600` on and `bg-gray-200 dark:bg-gray-700` off.
class AdaSwitch extends StatelessWidget {
  const AdaSwitch({super.key, required this.value, required this.onChanged, this.small = false});

  final bool value;
  final VoidCallback onChanged;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final w = small ? 36.0 : 44.0;
    final h = small ? 20.0 : 24.0;
    final knob = h - 4;
    return Semantics(
      toggled: value,
      child: AdaTap(
        onTap: onChanged,
        builder: (hover, focused) => AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: w,
          height: h,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: value ? Tw.primary600 : (dark ? Tw.gray700 : Tw.gray200),
            borderRadius: BorderRadius.circular(999),
            // focus:ring-2 ring-primary-500 ring-offset-2
            boxShadow: focused
                ? [
                    BoxShadow(color: dark ? Tw.gray900 : Tw.white, spreadRadius: 2),
                    const BoxShadow(color: Tw.primary500, spreadRadius: 4),
                  ]
                : null,
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeInOut,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: knob,
              height: knob,
              decoration: const BoxDecoration(color: Tw.white, shape: BoxShape.circle, boxShadow: Tw.shadow),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Help actions ─────────────────────────────────────────────────────────────

/// `border rounded-full font-medium hover:border-primary-400 hover:text-primary-600`.
class AdaHelpPill extends StatelessWidget {
  const AdaHelpPill({super.key, required this.label, required this.icon, required this.onTap, this.small = false});

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  /// `px-3 py-1.5 text-xs` with a 14px icon (settings page) instead of
  /// `px-4 py-2 text-sm` with 16px.
  final bool small;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return AdaButton(
      onTap: onTap,
      radius: 999,
      padding: small ? const EdgeInsets.symmetric(horizontal: 12, vertical: 6) : const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      border: dark ? Tw.darkBorder : Tw.gray200,
      hoverBorder: Tw.primary400,
      hoverColor: dark ? Tw.gray800 : Tw.gray50,
      builder: (hover) {
        final fg = hover ? (dark ? Tw.primary400 : Tw.primary600) : (dark ? Tw.gray300 : Tw.gray700);
        return Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: small ? 14 : 16, color: fg),
          SizedBox(width: small ? 6 : 8),
          Text(label, style: twText(small ? 12 : 14, weight: FontWeight.w500, color: fg)),
        ]);
      },
    );
  }
}

/// `text-3xl font-bold` page title with a `text-sm font-medium` subtitle.
class AdaPageTitle extends StatelessWidget {
  const AdaPageTitle({super.key, required this.title, required this.subtitle, this.gap = 4, this.subtitleLight});

  final String title;
  final String subtitle;
  final double gap;

  /// Light-mode subtitle colour (gray-500 on the list, gray-800 on code).
  final Color? subtitleLight;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(title, style: twText(30, lineHeight: 36, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
      SizedBox(height: gap),
      Text(subtitle,
          style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray400 : (subtitleLight ?? Tw.gray500))),
    ]);
  }
}

/// `rounded-xl border bg-white dark:bg-dark-card` card.
BoxDecoration adaCard(BuildContext context) {
  final dark = context.isDark;
  return BoxDecoration(
    color: dark ? Tw.darkCard : Tw.white,
    borderRadius: BorderRadius.circular(12),
    border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
  );
}

/// Parses a CSS hex colour (`#rgb`, `#rrggbb`); anything else is invalid,
/// which the browser renders as no colour at all.
Color? adaParseCssColor(String value) {
  var v = value.trim();
  if (!v.startsWith('#')) return null;
  v = v.substring(1);
  if (!RegExp(r'^[0-9a-fA-F]+$').hasMatch(v)) return null;
  if (v.length == 3 || v.length == 4) {
    v = v.split('').map((c) => '$c$c').join();
  }
  if (v.length == 6) return Color(int.parse('FF$v', radix: 16));
  if (v.length == 8) {
    final rgb = v.substring(0, 6);
    final a = v.substring(6);
    return Color(int.parse('$a$rgb', radix: 16));
  }
  return null;
}

/// `#rrggbb` for a colour, as `<input type="color">` reports it.
String adaHex(Color c) {
  String two(double v) => (v * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
  return '#${two(c.r)}${two(c.g)}${two(c.b)}';
}
