import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/popover.dart';
import '../../../core/widgets/tw_breakpoints.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, WoxeloDialogBusy, twText;

/// Pieces shared by the Live Chat screens: the extra Tailwind colours they
/// use, the svg spinner, switches, the native checkbox, inputs, keyboard
/// navigable dropdowns and the `fixed inset-0` modal frame.

abstract final class Lc {
  // Default Tailwind palette entries the pages use beyond [Tw].
  static const blue50 = Color(0xFFEFF6FF);
  static const blue400 = Color(0xFF60A5FA);
  static const blue500 = Color(0xFF3B82F6);
  static const blue600 = Color(0xFF2563EB);
  static const blue900 = Color(0xFF1E3A8A);
  static const blue200 = Color(0xFFBFDBFE);
  static const indigo50 = Color(0xFFEEF2FF);

  static const green50 = Color(0xFFF0FDF4);
  static const green100 = Color(0xFFDCFCE7);
  static const green200 = Color(0xFFBBF7D0);
  static const green400 = Color(0xFF4ADE80);
  static const green500 = Color(0xFF22C55E);
  static const green600 = Color(0xFF16A34A);
  static const green700 = Color(0xFF15803D);
  static const green800 = Color(0xFF166534);
  static const green900 = Color(0xFF14532D);

  static const yellow50 = Color(0xFFFEFCE8);
  static const yellow200 = Color(0xFFFEF08A);
  static const yellow500 = Color(0xFFEAB308);
  static const yellow700 = Color(0xFFA16207);
  static const yellow900 = Color(0xFF713F12);

  static const red100 = Color(0xFFFEE2E2);
  static const red200 = Color(0xFFFECACA);

  static const gray950 = Color(0xFF030712);
  static const primary200 = Color(0xFFB8CCF5);
  static const primary800 = Color(0xFF1D1D67);

  // tailwind.config.js `light-*` / `dark-*` / `accent-green`.
  static const lightBg = Color(0xFFF3F5F7);
  static const lightBorder = Color(0xFFE7EAEE);
  static const lightText = Color(0xFF5E6E7C);
  static const darkText = Color(0xFF898C90);
  static const darkBold = Color(0xFFCFD1D2);
  static const accentGreen = Color(0xFF10B981);

  /// `ring-primary-600/40`.
  static Color ring40 = Tw.primary600.withValues(alpha: .4);
}

// ── Spinners ─────────────────────────────────────────────────────────────────

/// The pages' inline `<svg className="animate-spin">`: a 25% circle with a
/// 75% quarter wedge.
class LcSpinner extends StatefulWidget {
  const LcSpinner({super.key, this.size = 16, this.color = Colors.white});

  final double size;
  final Color color;

  @override
  State<LcSpinner> createState() => _LcSpinnerState();
}

class _LcSpinnerState extends State<LcSpinner> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
        turns: _c,
        child: CustomPaint(size: Size.square(widget.size), painter: _SpinnerPainter(widget.color)),
      );
}

class _SpinnerPainter extends CustomPainter {
  const _SpinnerPainter(this.color);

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

/// `animate-bounce` dots with 0.15s staggered delays.
class LcBounceDots extends StatefulWidget {
  const LcBounceDots({super.key, this.size = 8, this.gap = 6, this.color = Tw.primary400});

  final double size;
  final double gap;
  final Color color;

  @override
  State<LcBounceDots> createState() => _LcBounceDotsState();
}

class _LcBounceDotsState extends State<LcBounceDots> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// Tailwind's bounce: -25% at 0/100%, 0 at 50%, eased in and out.
  double _offset(double t) {
    final p = t % 1;
    final half = p < .5 ? p * 2 : (1 - p) * 2; // 1 → 0 → 1
    final eased = p < .5 ? Curves.easeIn.transform(1 - half) : Curves.easeOut.transform(1 - half);
    return -widget.size * .25 * (1 - eased);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) SizedBox(width: widget.gap),
            Transform.translate(
              offset: Offset(0, _offset(_c.value - i * .15)),
              child: Container(
                width: widget.size,
                height: widget.size,
                decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
              ),
            ),
          ],
        ]),
      );
}

/// `animate-pulse`: opacity 1 → .5 → 1 every 2s.
class LcPulse extends StatefulWidget {
  const LcPulse({super.key, required this.child});

  final Widget child;

  @override
  State<LcPulse> createState() => _LcPulseState();
}

class _LcPulseState extends State<LcPulse> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, child) =>
            Opacity(opacity: 1 - .5 * math.sin(_c.value * math.pi).abs(), child: child),
        child: widget.child,
      );
}

// ── Switches and checkbox ────────────────────────────────────────────────────

/// `role="switch"` button: h-6 w-11 rounded-full border-2 border-transparent,
/// a h-5 w-5 white knob, `bg-primary-600` on. Space/Enter toggle it.
class LcSwitch extends StatelessWidget {
  const LcSwitch({super.key, required this.value, required this.onChanged, this.offDark = Tw.gray700, this.focusNode});

  final bool value;
  final ValueChanged<bool> onChanged;
  final Color offDark;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return LcFocusable(
      focusNode: focusNode,
      onActivate: () => onChanged(!value),
      builder: (hover, focused) => AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 44,
        height: 24,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: value ? Tw.primary600 : (dark ? offDark : Tw.gray200),
          borderRadius: BorderRadius.circular(999),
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
            width: 20,
            height: 20,
            decoration: const BoxDecoration(color: Tw.white, shape: BoxShape.circle, boxShadow: Tw.shadow),
          ),
        ),
      ),
    );
  }
}

/// A native `<input type="checkbox" className="w-4 h-4 accent-blue-600">`.
class LcCheckbox extends StatelessWidget {
  const LcCheckbox({super.key, required this.value, required this.onChanged, this.tooltip});

  final bool value;
  final VoidCallback onChanged;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    return LcFocusable(
      onActivate: onChanged,
      tooltip: tooltip,
      builder: (hover, focused) => Container(
        width: 16,
        height: 16,
        decoration: BoxDecoration(
          color: value ? (hover ? Tw.blue700 : Lc.blue600) : Tw.white,
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: value ? Colors.transparent : (hover ? const Color(0xFF4F4F4F) : const Color(0xFF767676))),
          boxShadow: focused ? const [BoxShadow(color: Lc.blue600, spreadRadius: 2)] : null,
        ),
        child: value ? const Icon(LucideIcons.check, size: 12, color: Tw.white) : null,
      ),
    );
  }
}

/// A click target that is also keyboard focusable: Enter/Space activate it,
/// and it reports hover and keyboard focus for the web's hover/focus styles.
class LcFocusable extends StatefulWidget {
  const LcFocusable({
    super.key,
    required this.builder,
    required this.onActivate,
    this.tooltip,
    this.focusNode,
    this.autofocus = false,
    this.cursor,
  });

  final Widget Function(bool hover, bool focused) builder;
  final VoidCallback? onActivate;
  final String? tooltip;
  final FocusNode? focusNode;
  final bool autofocus;
  final MouseCursor? cursor;

  @override
  State<LcFocusable> createState() => _LcFocusableState();
}

class _LcFocusableState extends State<LcFocusable> {
  bool _hover = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onActivate != null;
    Widget child = FocusableActionDetector(
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      enabled: enabled,
      mouseCursor: widget.cursor ?? (enabled ? SystemMouseCursors.click : MouseCursor.defer),
      onShowHoverHighlight: (v) => setState(() => _hover = v),
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
          widget.onActivate?.call();
          return null;
        }),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onActivate,
        child: widget.builder(_hover && enabled, _focused),
      ),
    );
    if (widget.tooltip != null) child = Tooltip(message: widget.tooltip!, child: child);
    return child;
  }
}

// ── Inputs ───────────────────────────────────────────────────────────────────

/// Input colour schemes the pages use.
enum LcInputTone {
  /// `border-gray-200 dark:border-gray-700 bg-gray-50 dark:bg-gray-800
  /// focus:ring-primary-500 focus:bg-white` (modals and settings).
  gray,

  /// `border-gray-300 dark:border-dark-border bg-white dark:bg-dark-bg
  /// focus:ring-blue-500` (the widget list toolbar).
  white,

  /// `bg-light-bg dark:bg-dark-bg focus:ring-primary-600/40`, no border
  /// (conversation search).
  soft,

  /// `bg-transparent`, no chrome (chat inputs).
  bare,
}

class LcInput extends StatefulWidget {
  const LcInput({
    super.key,
    required this.controller,
    this.placeholder,
    this.prefixIcon,
    this.prefixColor = Tw.gray400,
    this.prefixLeft = 14,
    this.prefixGap = 10,
    this.suffix,
    this.tone = LcInputTone.gray,
    this.radius = 8,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    this.fontSize = 14,
    this.lineHeight,
    this.error = false,
    this.focusBorder = true,
    this.onChanged,
    this.onSubmitted,
    this.focusNode,
    this.autofocus = false,
    this.number = false,
    this.minLines = 1,
    this.maxLines = 1,
    this.enabled = true,
    this.textColor,
    this.hintColor,
    this.keyHandler,
  });

  final TextEditingController controller;
  final String? placeholder;
  final IconData? prefixIcon;
  final Color prefixColor;
  final double prefixLeft;
  final double prefixGap;
  final Widget? suffix;
  final LcInputTone tone;
  final double radius;
  final EdgeInsets padding;
  final double fontSize;
  final double? lineHeight;
  final bool error;

  /// `focus:border-primary-500` alongside the ring.
  final bool focusBorder;
  final ValueChanged<String>? onChanged;

  /// Enter in a single-line field.
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final bool autofocus;
  final bool number;
  final int minLines;
  final int? maxLines;
  final bool enabled;
  final Color? textColor;
  final Color? hintColor;

  /// Key events before the field handles them (textarea Enter / Esc).
  final KeyEventResult Function(KeyEvent event)? keyHandler;

  @override
  State<LcInput> createState() => _LcInputState();
}

class _LcInputState extends State<LcInput> {
  late final FocusNode _focus = widget.focusNode ?? FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
    if (widget.keyHandler != null) _focus.onKeyEvent = (_, e) => widget.keyHandler!(e);
  }

  void _onFocus() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    if (widget.focusNode == null) _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final focused = _focus.hasFocus;
    final multi = widget.maxLines != 1;

    Color? bg;
    Color? border;
    Color ring;
    switch (widget.tone) {
      case LcInputTone.gray:
        bg = focused && !dark ? Tw.white : (dark ? Tw.gray800 : Tw.gray50);
        border = dark ? Tw.gray700 : Tw.gray200;
        ring = Tw.primary500;
      case LcInputTone.white:
        bg = dark ? Tw.darkBg : Tw.white;
        border = dark ? Tw.darkBorder : Tw.gray300;
        ring = Lc.blue500;
      case LcInputTone.soft:
        bg = dark ? Tw.darkBg : Lc.lightBg;
        border = null;
        ring = Lc.ring40;
      case LcInputTone.bare:
        bg = null;
        border = null;
        ring = Colors.transparent;
    }
    if (widget.error) border = dark ? Tw.red500 : Tw.red400;
    if (focused && widget.focusBorder && border != null && !widget.error) border = Tw.primary500;
    if (widget.tone == LcInputTone.white && focused) border = dark ? Tw.darkBorder : Tw.gray300;

    final textColor = widget.textColor ?? (dark ? Tw.white : Tw.gray900);
    final style = twText(widget.fontSize, color: textColor, lineHeight: widget.lineHeight);

    final field = TextField(
      controller: widget.controller,
      focusNode: _focus,
      autofocus: widget.autofocus,
      enabled: widget.enabled,
      minLines: widget.minLines,
      maxLines: widget.maxLines,
      keyboardType: widget.number
          ? const TextInputType.numberWithOptions(signed: true, decimal: true)
          : (multi ? TextInputType.multiline : TextInputType.text),
      inputFormatters: widget.number ? [FilteringTextInputFormatter.allow(RegExp(r'[-0-9.eE]'))] : null,
      textInputAction: multi ? TextInputAction.newline : TextInputAction.done,
      onChanged: widget.onChanged,
      onSubmitted: multi ? null : widget.onSubmitted,
      style: style,
      cursorColor: dark ? Tw.white : Tw.gray900,
      cursorWidth: 1.5,
      decoration: InputDecoration(
        isCollapsed: true, contentPadding: EdgeInsets.zero,
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
        hintText: widget.placeholder,
        hintStyle: style.copyWith(color: widget.hintColor ?? (dark ? Tw.gray500 : Tw.gray400)),
      ),
    );

    if (widget.tone == LcInputTone.bare) return Opacity(opacity: widget.enabled ? 1 : .5, child: field);

    return MouseRegion(
      cursor: SystemMouseCursors.text,
      child: GestureDetector(
        onTap: _focus.requestFocus,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: widget.prefixIcon == null
              ? widget.padding
              : widget.padding.copyWith(left: widget.prefixLeft + 16 + widget.prefixGap),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(widget.radius),
            border: border == null ? null : Border.all(color: border),
            boxShadow: focused ? [BoxShadow(color: ring, spreadRadius: 2)] : null,
          ),
          child: Stack(clipBehavior: Clip.none, alignment: Alignment.centerLeft, children: [
            if (widget.suffix != null)
              Row(children: [Expanded(child: field), widget.suffix!])
            else
              field,
            if (widget.prefixIcon != null)
              Positioned(
                left: -(widget.prefixGap + 16),
                top: 0,
                bottom: 0,
                child: Center(child: Icon(widget.prefixIcon, size: widget.fontSize < 14 ? 14 : 16, color: widget.prefixColor)),
              ),
          ]),
        ),
      ),
    );
  }
}

// ── Dropdowns ────────────────────────────────────────────────────────────────

/// A dropdown row that takes keyboard focus: arrows move between rows,
/// Enter/Space pick one. [builder] gets hover-or-focus.
class LcMenuItem extends StatelessWidget {
  const LcMenuItem({super.key, required this.onTap, required this.builder, this.focusNode});

  final VoidCallback? onTap;
  final Widget Function(bool highlighted) builder;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => LcFocusable(
        focusNode: focusNode,
        onActivate: onTap,
        cursor: onTap == null ? SystemMouseCursors.forbidden : null,
        builder: (hover, focused) => builder(hover || focused),
      );
}

/// Wraps a dropdown's rows: Up/Down move focus between them (looping), and
/// [initial] (or the first row) takes focus when it opens.
class LcMenuPanel extends StatefulWidget {
  const LcMenuPanel({super.key, required this.child, this.initial});

  final Widget child;
  final FocusNode? initial;

  @override
  State<LcMenuPanel> createState() => _LcMenuPanelState();
}

class _LcMenuPanelState extends State<LcMenuPanel> {
  final _scope = FocusScopeNode(debugLabel: 'livechat menu');
  Timer? _focusTimer;

  @override
  void initState() {
    super.initState();
    // After the Popover's own autofocus has been applied.
    _focusTimer = Timer(Duration.zero, () {
      if (!mounted) return;
      final target = widget.initial;
      if (target != null && target.context != null) {
        target.requestFocus();
      } else {
        _scope.requestFocus();
        _scope.nextFocus();
      }
    });
  }

  @override
  void dispose() {
    _focusTimer?.cancel();
    _scope.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Shortcuts(
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.arrowDown): NextFocusIntent(),
          SingleActivator(LogicalKeyboardKey.arrowUp): PreviousFocusIntent(),
          SingleActivator(LogicalKeyboardKey.tab): NextFocusIntent(),
          SingleActivator(LogicalKeyboardKey.tab, shift: true): PreviousFocusIntent(),
        },
        child: FocusScope(node: _scope, child: widget.child),
      );
}

class LcOption<T> {
  const LcOption(this.value, this.label);

  final T value;
  final String label;
}

/// A `<select>`: the closed control drawn by [trigger], a white dropdown of
/// options. Keyboard: Enter/Space/Down open, arrows move, Enter picks, Esc
/// closes.
class LcSelect<T> extends StatefulWidget {
  const LcSelect({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    required this.trigger,
    this.panelWidth,
    this.matchWidth = true,
  });

  final T value;
  final List<LcOption<T>> options;
  final ValueChanged<T> onChanged;
  final Widget Function(String label, bool open, bool hover, bool focused) trigger;
  final double? panelWidth;
  final bool matchWidth;

  @override
  State<LcSelect<T>> createState() => _LcSelectState<T>();
}

class _LcSelectState<T> extends State<LcSelect<T>> {
  final _popover = GlobalKey<PopoverState>();
  final _trigger = FocusNode(debugLabel: 'select');
  late List<FocusNode> _nodes = _makeNodes();

  List<FocusNode> _makeNodes() => [for (final _ in widget.options) FocusNode()];

  @override
  void didUpdateWidget(LcSelect<T> old) {
    super.didUpdateWidget(old);
    if (old.options.length != widget.options.length) {
      for (final n in _nodes) {
        n.dispose();
      }
      _nodes = _makeNodes();
    }
  }

  @override
  void dispose() {
    _trigger.dispose();
    for (final n in _nodes) {
      n.dispose();
    }
    super.dispose();
  }

  void _pick(T v, VoidCallback close) {
    close();
    _trigger.requestFocus();
    widget.onChanged(v);
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final selected = widget.options.where((o) => o.value == widget.value).firstOrNull ?? widget.options.firstOrNull;
    final index = selected == null ? -1 : widget.options.indexOf(selected);
    return LayoutBuilder(builder: (context, box) {
      return Popover(
        key: _popover,
        offset: const Offset(0, 4),
        anchor: (context, toggle, open) => Shortcuts(
          shortcuts: const {SingleActivator(LogicalKeyboardKey.arrowDown): ActivateIntent()},
          child: LcFocusable(
            focusNode: _trigger,
            onActivate: toggle,
            builder: (hover, focused) => widget.trigger(selected?.label ?? '', open, hover, focused),
          ),
        ),
        panel: (context, close) => PopoverCard(
          width: widget.panelWidth ?? (widget.matchWidth && box.hasBoundedWidth ? box.maxWidth : null),
          radius: 6,
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 280, minWidth: 64),
            child: LcMenuPanel(
              initial: index >= 0 ? _nodes[index] : null,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final (i, o) in widget.options.indexed)
                    LcMenuItem(
                      focusNode: _nodes[i],
                      onTap: () => _pick(o.value, close),
                      builder: (h) => Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        color: h ? Lc.blue600 : (o.value == widget.value ? (dark ? Tw.gray700 : Tw.gray100) : null),
                        child: Text(o.label,
                            style: twText(14, color: h ? Tw.white : (dark ? Tw.gray100 : Tw.gray900))),
                      ),
                    ),
                ]),
              ),
            ),
          ),
        ),
      );
    });
  }
}

/// The closed `<select>` look: `px-3 py-2(.5) text-sm border rounded-lg`.
Widget lcSelectBox(
  BuildContext context, {
  required String label,
  required bool open,
  required bool focused,
  LcInputTone tone = LcInputTone.gray,
  EdgeInsets padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
  bool expand = true,
}) {
  final dark = context.isDark;
  final white = tone == LcInputTone.white;
  final bg = white ? (dark ? Tw.darkBg : Tw.white) : (dark ? Tw.gray800 : Tw.gray50);
  final border = white ? (dark ? Tw.darkBorder : Tw.gray300) : (dark ? Tw.gray700 : Tw.gray200);
  final ring = white ? Lc.blue500 : Tw.primary500;
  return Container(
    padding: padding,
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: border),
      boxShadow: open || focused ? [BoxShadow(color: ring, spreadRadius: 2)] : null,
    ),
    child: Row(mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min, children: [
      if (expand)
        Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: twText(14, color: dark ? Tw.white : Tw.gray900)))
      else
        Text(label, style: twText(14, color: dark ? Tw.white : Tw.gray900)),
      const SizedBox(width: 8),
      Icon(LucideIcons.chevronDown, size: 14, color: dark ? Tw.gray300 : Tw.gray700),
    ]),
  );
}

/// A [Popover] whose panel opens below the trigger, or above it when there
/// is not enough room — the pages' `spaceBelow < dropdownH` flip — with its
/// right edge on the trigger's (`left: rect.right - 192`).
class LcFlipMenu extends StatefulWidget {
  const LcFlipMenu({super.key, required this.anchor, required this.panel, required this.panelHeight, this.alignRight = true});

  final Widget Function(BuildContext context, VoidCallback toggle, bool open) anchor;
  final Widget Function(BuildContext context, VoidCallback close) panel;
  final double panelHeight;
  final bool alignRight;

  @override
  State<LcFlipMenu> createState() => _LcFlipMenuState();
}

class _LcFlipMenuState extends State<LcFlipMenu> {
  final _key = GlobalKey<PopoverState>();
  bool _above = false;

  void _toggle(BuildContext anchorContext) {
    final pop = _key.currentState;
    if (pop == null) return;
    if (pop.isOpen) {
      pop.close();
      return;
    }
    final box = anchorContext.findRenderObject();
    var above = false;
    if (box is RenderBox && box.hasSize) {
      final bottom = box.localToGlobal(Offset(0, box.size.height)).dy;
      above = MediaQuery.sizeOf(context).height - bottom < widget.panelHeight;
    }
    if (above == _above) {
      pop.open();
      return;
    }
    setState(() => _above = above);
    WidgetsBinding.instance.addPostFrameCallback((_) => _key.currentState?.open());
  }

  @override
  Widget build(BuildContext context) {
    final right = widget.alignRight;
    return Popover(
      key: _key,
      targetAnchor: _above ? (right ? Alignment.topRight : Alignment.topLeft) : (right ? Alignment.bottomRight : Alignment.bottomLeft),
      followerAnchor: _above ? (right ? Alignment.bottomRight : Alignment.bottomLeft) : (right ? Alignment.topRight : Alignment.topLeft),
      offset: Offset(0, _above ? -4 : 4),
      anchor: (context, _, open) => Builder(builder: (anchorContext) => widget.anchor(anchorContext, () => _toggle(anchorContext), open)),
      panel: widget.panel,
    );
  }
}

// ── Info tooltip ─────────────────────────────────────────────────────────────

/// The `group-hover` tip above an Info icon: `bg-gray-900 text-white text-xs
/// px-3 py-1.5 rounded-lg`.
class LcInfoTip extends StatelessWidget {
  const LcInfoTip({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: message,
        preferBelow: false,
        verticalOffset: 14,
        waitDuration: Duration.zero,
        textAlign: TextAlign.center,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: Tw.gray900, borderRadius: BorderRadius.circular(8), boxShadow: Tw.shadowLg),
        textStyle: twText(12, color: Tw.white),
        child: const MouseRegion(child: Icon(LucideIcons.info, size: 14, color: Tw.gray400)),
      );
}

// ── Modal frame ──────────────────────────────────────────────────────────────

/// The pages' `fixed inset-0 bg-black/60 backdrop-blur-sm` overlays. Esc
/// closes unless the body marked itself busy ([lcSetBusy]); the backdrop
/// closes only where the web's does ([dismissOnBackdrop]). Toasts shown from
/// inside land above the backdrop.
Future<T?> showLcDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  Alignment alignment = Alignment.center,
  Color barrierColor = const Color(0x99000000),
  bool dismissOnBackdrop = false,
  EdgeInsets padding = EdgeInsets.zero,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 150),
    pageBuilder: (context, _, _) => SafeArea(child: _LcDialogFrame(
      alignment: alignment,
      barrierColor: barrierColor,
      dismissOnBackdrop: dismissOnBackdrop,
      padding: padding,
      child: Builder(builder: builder),
    )),
    transitionBuilder: (context, animation, _, child) => FadeTransition(opacity: animation, child: child),
  );
}

/// Marks the open [showLcDialog] busy: Esc and the backdrop stop closing it.
void lcSetBusy(BuildContext context, bool busy) => WoxeloDialogBusy.of(context)?.value = busy;

class _LcDialogFrame extends StatefulWidget {
  const _LcDialogFrame({
    required this.alignment,
    required this.barrierColor,
    required this.dismissOnBackdrop,
    required this.padding,
    required this.child,
  });

  final Alignment alignment;
  final Color barrierColor;
  final bool dismissOnBackdrop;
  final EdgeInsets padding;
  final Widget child;

  @override
  State<_LcDialogFrame> createState() => _LcDialogFrameState();
}

class _LcDialogFrameState extends State<_LcDialogFrame> {
  final _busy = ValueNotifier(false);
  final _focus = FocusNode(debugLabel: 'livechat dialog');

  @override
  void initState() {
    super.initState();
    // Keeps Esc inside this route even before a field takes focus.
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
                      onTap: widget.dismissOnBackdrop ? _close : null,
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                        child: ColoredBox(color: widget.barrierColor),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: Padding(
                      padding: widget.padding,
                      child: Align(alignment: widget.alignment, child: widget.child),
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

/// A dialog's own content stops taps reaching the backdrop.
class LcDialogCard extends StatelessWidget {
  const LcDialogCard({super.key, required this.child, required this.width, this.radius = 12, this.padding, this.maxHeight});

  final Widget child;
  final double width;
  final double radius;
  final EdgeInsets? padding;
  final double? maxHeight;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return GestureDetector(
      onTap: () {},
      child: Container(
        width: width,
        constraints: maxHeight == null ? null : BoxConstraints(maxHeight: maxHeight!),
        padding: padding,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: dark ? Tw.gray900 : Tw.white,
          borderRadius: BorderRadius.circular(radius),
          boxShadow: Tw.shadow2xl,
        ),
        child: child,
      ),
    );
  }
}

// ── Page header ──────────────────────────────────────────────────────────────

/// `h1 text-3xl font-bold` + `p text-sm font-medium` subtitle, with an
/// optional button on the right (`sm:flex-row sm:justify-between`).
class LcPageHeader extends StatelessWidget {
  const LcPageHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.subtitleGap = 8,
    this.subtitleLight = Tw.gray500,
    this.trailing,
  });

  final String title;
  final String subtitle;
  final double subtitleGap;
  final Color subtitleLight;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return PhoneStack(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: twText(30, lineHeight: 36, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
          SizedBox(height: subtitleGap),
          Text(subtitle, style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray400 : subtitleLight)),
        ]),
      ),
      if (trailing != null) ...[const SizedBox(width: 16), trailing!],
    ]);
  }
}

/// `inline-flex items-center gap-2 px-4 py-2 bg-primary-600 hover:bg-primary-700
/// text-white text-sm font-semibold rounded-full shadow`.
class LcPrimaryPill extends StatelessWidget {
  const LcPrimaryPill({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.iconSize = 16,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    this.radius = 999,
    this.shadow = Tw.shadow,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final double iconSize;
  final EdgeInsets padding;
  final double radius;
  final List<BoxShadow>? shadow;

  @override
  Widget build(BuildContext context) => LcFocusable(
        onActivate: onTap,
        builder: (hover, focused) => AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: padding,
          decoration: BoxDecoration(
            color: hover ? Tw.primary700 : Tw.primary600,
            borderRadius: BorderRadius.circular(radius),
            boxShadow: [...?shadow, if (focused) const BoxShadow(color: Tw.primary300, spreadRadius: 2)],
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: iconSize, color: Tw.white), const SizedBox(width: 8)],
            Text(label, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
          ]),
        ),
      );
}
