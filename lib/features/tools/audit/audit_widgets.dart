import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/popover.dart';

/// Tailwind colours the audit page uses that the shared palettes lack.
abstract final class AuditColors {
  static const blue50 = Color(0xFFEFF6FF);
  static const blue100 = Color(0xFFDBEAFE);
  static const blue300 = Color(0xFF93C5FD);
  static const blue400 = Color(0xFF60A5FA);
  static const blue500 = Color(0xFF3B82F6);
  static const blue600 = Color(0xFF2563EB);
  static const blue700 = Color(0xFF1D4ED8);
  static const blue800 = Color(0xFF1E40AF);
  static const blue900 = Color(0xFF1E3A8A);

  static const green50 = Color(0xFFF0FDF4);
  static const green100 = Color(0xFFDCFCE7);
  static const green300 = Color(0xFF86EFAC);
  static const green400 = Color(0xFF4ADE80);
  static const green500 = Color(0xFF22C55E);
  static const green600 = Color(0xFF16A34A);
  static const green700 = Color(0xFF15803D);
  static const green900 = Color(0xFF14532D);

  static const red100 = Color(0xFFFEE2E2);
  static const red400 = Color(0xFFF87171);
  static const red500 = Color(0xFFEF4444);
  static const red600 = Color(0xFFDC2626);
  static const red700 = Color(0xFFB91C1C);
  static const red900 = Color(0xFF7F1D1D);

  static const orange100 = Color(0xFFFFEDD5);
  static const orange400 = Color(0xFFFB923C);
  static const orange500 = Color(0xFFF97316);
  static const orange700 = Color(0xFFC2410C);
  static const orange900 = Color(0xFF7C2D12);

  static const yellow100 = Color(0xFFFEF9C3);
  static const yellow300 = Color(0xFFFDE047);
  static const yellow800 = Color(0xFF854D0E);
  static const yellow900 = Color(0xFF713F12);

  static const lime500 = Color(0xFF84CC16);
  static const sky400 = Color(0xFF38BDF8);
  static const indigo500 = Color(0xFF6366F1);

  static const teal50 = Color(0xFFF0FDFA);
  static const teal200 = Color(0xFF99F6E4);
  static const teal300 = Color(0xFF5EEAD4);
  static const teal400 = Color(0xFF2DD4BF);
  static const teal500 = Color(0xFF14B8A6);
  static const teal600 = Color(0xFF0D9488);
  static const teal800 = Color(0xFF115E59);
  static const teal900 = Color(0xFF134E4A);

  static const emerald50 = Color(0xFFECFDF5);
  static const emerald300 = Color(0xFF6EE7B7);
  static const emerald500 = Color(0xFF10B981);
  static const emerald900 = Color(0xFF064E3B);

  /// primary-800 / primary-900: tailwind.config.js has 700–950 all #1d1d67.
  static const primary800 = AppColors.primary700;

  static const shadowSm = [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))];
  static const shadowMd = [
    BoxShadow(color: Color(0x1A000000), blurRadius: 6, offset: Offset(0, 4), spreadRadius: -1),
    BoxShadow(color: Color(0x1A000000), blurRadius: 4, offset: Offset(0, 2), spreadRadius: -2),
  ];
  static const shadowLg = [
    BoxShadow(color: Color(0x1A000000), blurRadius: 15, offset: Offset(0, 10), spreadRadius: -3),
    BoxShadow(color: Color(0x1A000000), blurRadius: 6, offset: Offset(0, 4), spreadRadius: -4),
  ];
  static const shadowXl = [
    BoxShadow(color: Color(0x1A000000), blurRadius: 25, offset: Offset(0, 20), spreadRadius: -5),
    BoxShadow(color: Color(0x1A000000), blurRadius: 10, offset: Offset(0, 8), spreadRadius: -6),
  ];
  static const shadow2xl = [BoxShadow(color: Color(0x40000000), blurRadius: 50, offset: Offset(0, 25), spreadRadius: -12)];
}

/// A Tailwind text class: size / line height in px.
TextStyle tw(double size, double lineHeight, {FontWeight? weight, Color? color, double? spacing, TextDecoration? decoration}) =>
    TextStyle(
      fontSize: size,
      height: lineHeight / size,
      fontWeight: weight,
      color: color,
      letterSpacing: spacing,
      decoration: decoration,
      decorationColor: color,
    );

/// A CSS grid of equal columns: each row stretches to its tallest cell.
class GridRows extends StatelessWidget {
  const GridRows({super.key, required this.columns, required this.children, this.gap = 0, this.rowGap});

  final int columns;
  final double gap;
  final double? rowGap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += columns) {
      if (rows.isNotEmpty) rows.add(SizedBox(height: rowGap ?? gap));
      rows.add(IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var c = 0; c < columns; c++) ...[
            if (c > 0) SizedBox(width: gap),
            Expanded(child: i + c < children.length ? children[i + c] : const SizedBox()),
          ],
        ]),
      ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }
}

/// lucide CheckCircle2 with `fill-primary-700 text-white`: a navy disc under
/// a white outline and tick.
class FilledCheckCircle extends StatelessWidget {
  const FilledCheckCircle({super.key, this.size = 20});

  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: Stack(alignment: Alignment.center, children: [
          Container(
            width: size * 20 / 24,
            height: size * 20 / 24,
            decoration: const BoxDecoration(color: AppColors.primary700, shape: BoxShape.circle),
          ),
          Icon(LucideIcons.circleCheck, size: size, color: Colors.white),
        ]),
      );
}

// ── Shimmer (the modals' `.shimmer` class) ───────────────────────────────────

/// One clock for every shimmer bar in a modal, so their delays line up.
class ShimmerClock extends InheritedNotifier<Animation<double>> {
  const ShimmerClock({super.key, required Animation<double> super.notifier, required super.child});

  static Animation<double>? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShimmerClock>()?.notifier;
}

/// `h-3 rounded-full shimmer` with an animation delay: a 1000px tile of
/// #e5e7eb → #f3f4f6 → #e5e7eb sliding from -1000px to 1000px every 2s.
class ShimmerBar extends StatelessWidget {
  const ShimmerBar({super.key, required this.height, this.delay = 0, this.widthFactor = 1});

  final double height;

  /// Seconds.
  final double delay;
  final double widthFactor;

  @override
  Widget build(BuildContext context) {
    final clock = ShimmerClock.of(context);
    final dark = context.isDark;
    return FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: widthFactor,
      child: SizedBox(
        height: height,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: CustomPaint(
            painter: _ShimmerPainter(clock: clock, delay: delay, dark: dark),
          ),
        ),
      ),
    );
  }
}

class _ShimmerPainter extends CustomPainter {
  _ShimmerPainter({required this.clock, required this.delay, required this.dark}) : super(repaint: clock);

  /// Elapsed seconds, unbounded.
  final Animation<double>? clock;
  final double delay;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final t = (clock?.value ?? 0) - delay;
    // Before its delay the animation has not started: background-position 0.
    final x = t < 0 ? 0.0 : -1000 + 2000 * ((t % 2) / 2);
    final edge = dark ? const Color(0xFF374151) : const Color(0xFFE5E7EB);
    final mid = dark ? const Color(0xFF4B5563) : const Color(0xFFF3F4F6);
    final paint = Paint()
      ..shader = ui.Gradient.linear(Offset(x, 0), Offset(x + 1000, 0), [edge, mid, edge], [0, .5, 1], TileMode.repeated);
    canvas.drawRect(Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(_ShimmerPainter old) => old.delay != delay || old.dark != dark || old.clock != clock;
}

// ── Keyboard-navigable menu ──────────────────────────────────────────────────

class MenuEntry {
  const MenuEntry({required this.label, required this.onSelect, this.icon, this.selected = false});

  final String label;
  final IconData? icon;
  final VoidCallback onSelect;
  final bool selected;
}

/// A dropdown list for [Popover] panels: arrows move, Enter/Space picks,
/// Esc (handled by the popover) closes. Hover moves the highlight too.
class KeyMenu extends StatefulWidget {
  const KeyMenu({
    super.key,
    required this.entries,
    required this.close,
    required this.itemBuilder,
    this.padding = EdgeInsets.zero,
  });

  final List<MenuEntry> entries;
  final VoidCallback close;
  final EdgeInsetsGeometry padding;
  final Widget Function(BuildContext context, MenuEntry entry, bool highlighted) itemBuilder;

  @override
  State<KeyMenu> createState() => _KeyMenuState();
}

class _KeyMenuState extends State<KeyMenu> {
  final _focus = FocusNode(debugLabel: 'audit menu');
  late int _index = widget.entries.indexWhere((e) => e.selected);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _pick(int i) {
    widget.close();
    widget.entries[i].onSelect();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final n = widget.entries.length;
    if (n == 0) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      setState(() => _index = (_index + 1) % n);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      setState(() => _index = _index <= 0 ? n - 1 : _index - 1);
    } else if (key == LogicalKeyboardKey.home) {
      setState(() => _index = 0);
    } else if (key == LogicalKeyboardKey.end) {
      setState(() => _index = n - 1);
    } else if ((key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter || key == LogicalKeyboardKey.space) &&
        _index >= 0) {
      _pick(_index);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focus,
      onKeyEvent: _onKey,
      child: Padding(
        padding: widget.padding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, e) in widget.entries.indexed)
              MouseRegion(
                cursor: SystemMouseCursors.click,
                onEnter: (_) => setState(() => _index = i),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _pick(i),
                  child: widget.itemBuilder(context, e, i == _index),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The row-actions `⋯` dropdown: `w-48 rounded-xl border shadow-lg py-2`,
/// items `px-4 py-2 text-sm hover:bg-gray-50 dark:hover:bg-dark-bg`.
class ActionMenuPanel extends StatelessWidget {
  const ActionMenuPanel({super.key, required this.entries, required this.close});

  final List<MenuEntry> entries;
  final VoidCallback close;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return PopoverCard(
      width: 192,
      child: KeyMenu(
        entries: entries,
        close: close,
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemBuilder: (context, e, hi) => Container(
          color: hi ? (dark ? AppColors.darkPage : AppColors.gray50) : null,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(children: [
            if (e.icon != null) ...[
              Icon(e.icon, size: 16, color: dark ? Colors.white : Colors.black),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(e.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tw(14, 20, color: dark ? Colors.white : Colors.black)),
            ),
          ]),
        ),
      ),
    );
  }
}

/// An icon-only control with a hover background and a tooltip.
class IconHoverButton extends StatelessWidget {
  const IconHoverButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    required this.size,
    required this.padding,
    required this.color,
    required this.hoverBg,
    this.radius = 8,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final double size;
  final double padding;
  final Color color;
  final Color hoverBg;
  final double radius;

  @override
  Widget build(BuildContext context) => Hoverable(
        tooltip: tooltip,
        onTap: onTap,
        builder: (hover) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: EdgeInsets.all(padding),
          decoration: BoxDecoration(color: hover ? hoverBg : null, borderRadius: BorderRadius.circular(radius)),
          child: Icon(icon, size: size, color: color),
        ),
      );
}
