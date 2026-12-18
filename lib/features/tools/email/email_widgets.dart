import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/popover.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../../core/widgets/tw_breakpoints.dart';
import '../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, WoxeloDialogBusy, twText;

/// Pieces shared by the four Email Marketing pages (mail-accounts,
/// contact-lists, email-campaigns, email-automation): the Tailwind colours
/// they use, the page header, stat cards, form fields, the modal frame and the
/// keyboard-navigable dropdown list.

// ── Tailwind colours not in [Tw] ─────────────────────────────────────────────

abstract final class Ec {
  static const green100 = Color(0xFFDCFCE7);
  static const green400 = Color(0xFF4ADE80);
  static const green700 = Color(0xFF15803D);
  static const green900 = Color(0xFF14532D);

  static const yellow100 = Color(0xFFFEF9C3);
  static const yellow300 = Color(0xFFFDE047);
  static const yellow400 = Color(0xFFFACC15);
  static const yellow700 = Color(0xFFA16207);
  static const yellow800 = Color(0xFF854D0E);
  static const yellow900 = Color(0xFF713F12);

  static const orange50 = Color(0xFFFFF7ED);
  static const orange100 = Color(0xFFFFEDD5);
  static const orange300 = Color(0xFFFDBA74);
  static const orange400 = Color(0xFFFB923C);
  static const orange600 = Color(0xFFEA580C);
  static const orange700 = Color(0xFFC2410C);
  static const orange900 = Color(0xFF7C2D12);

  static const red100 = Color(0xFFFEE2E2);

  static const emerald100 = Color(0xFFD1FAE5);

  static const blue100 = Color(0xFFDBEAFE);
  static const blue400 = Color(0xFF60A5FA);
  static const blue600 = Color(0xFF2563EB);

  static const purple50 = Color(0xFFFAF5FF);
  static const purple400 = Color(0xFFC084FC);
  static const purple600 = Color(0xFF9333EA);
  static const purple900 = Color(0xFF581C87);

  static const indigo500 = Color(0xFF6366F1);
  static const indigo700 = Color(0xFF4338CA);
  static const teal300 = Color(0xFF5EEAD4);
  static const teal400 = Color(0xFF2DD4BF);

  static const draftBg = Color(0xFFEFE3D8);
  static const draftFg = Color(0xFF7B4B2A);
  static const draftBgDark = Color(0xFF3A2A1F);
  static const draftFgDark = Color(0xFFD2A679);
}

/// `x/20`, `x/30` … opacity modifiers.
Color tw(Color c, double opacity) => c.withValues(alpha: opacity);

// ── JS rendering helpers ─────────────────────────────────────────────────────

/// What `{value}` renders in JSX: nothing for null/booleans, numbers without a
/// trailing `.0`.
String jsText(Object? v) {
  if (v == null || v is bool) return '';
  return jsToString(v);
}

/// `String(v)` / `v.toString()`.
String jsToString(Object? v) {
  if (v == null) return 'null';
  if (v is double) {
    if (v.isNaN) return 'NaN';
    if (v == v.truncateToDouble() && v.abs() < 1e21) return v.toInt().toString();
    return '$v';
  }
  if (v is Map) return '[object Object]';
  if (v is List) return v.map((e) => e == null ? '' : jsToString(e)).join(',');
  return '$v';
}

/// `value ?? fallback` then rendered.
String jsOr(Object? v, Object fallback) => jsText(v ?? fallback);

/// Number(x) for the `row.open_rate ?? 0` style reads.
num jsNum(Object? v) {
  if (v is num) return v;
  if (v == null || v == false) return 0;
  if (v == true) return 1;
  return num.tryParse('$v'.trim()) ?? double.nan;
}

DateTime? _parseDate(Object? v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();

/// `new Date(v).toLocaleDateString()` in en-US.
String localeDate(Object? v) {
  final d = _parseDate(v);
  return d == null ? 'Invalid Date'.tr : DateFormat('M/d/yyyy').format(d);
}

/// `new Date(v).toLocaleString()` in en-US.
String localeDateTime(Object? v) {
  final d = _parseDate(v);
  return d == null ? 'Invalid Date'.tr : DateFormat('M/d/yyyy, h:mm:ss a').format(d);
}

// ── statusPill.js ────────────────────────────────────────────────────────────

/// statusPillClass(): (bg, fg) for a status word, light or dark.
(Color, Color) statusPillColors(Object? status, bool dark) {
  final s = (status == null ? '' : jsToString(status)).trim().toLowerCase();
  switch (s) {
    case 'sent' || 'published' || 'active' || 'completed':
      return dark ? (tw(Ec.green900, .3), Ec.green400) : (Ec.green100, Ec.green700);
    case 'pending' || 'scheduled' || 'sending':
      return dark ? (tw(Ec.yellow900, .3), Ec.yellow300) : (Ec.yellow100, Ec.yellow800);
    case 'draft':
      return dark ? (Ec.draftBgDark, Ec.draftFgDark) : (Ec.draftBg, Ec.draftFg);
    case 'paused':
      return dark ? (tw(Ec.orange900, .3), Ec.orange400) : (Ec.orange100, Ec.orange700);
    case 'archived' || 'failed' || 'inactive':
      return dark ? (tw(Tw.red900, .3), Tw.red400) : (Ec.red100, Tw.red700);
  }
  return dark ? (Tw.gray800, Tw.gray300) : (Tw.gray100, Tw.gray600);
}

/// `inline-flex items-center gap-1.5 px-2.5 py-1 rounded-full text-xs font-semibold`.
class EmailPill extends StatelessWidget {
  const EmailPill({super.key, required this.label, required this.bg, required this.fg, this.icon});

  final String label;
  final Color bg;
  final Color fg;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 12, color: fg), const SizedBox(width: 6)],
          Text(label, style: twText(12, weight: FontWeight.w600, color: fg)),
        ]),
      );
}

/// The `w-16 h-1.5 rounded-full` open/click-rate bar plus its `x%` label.
class RateBar extends StatelessWidget {
  const RateBar({super.key, required this.value, required this.fill, this.track, this.medium = true});

  final Object? value;
  final Color fill;

  /// Null: `bg-gray-200` in both themes.
  final Color? track;

  /// `font-medium` on the label.
  final bool medium;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final n = jsNum(value ?? 0);
    final pct = n.isNaN ? 0.0 : (n / 100).clamp(0.0, 1.0).toDouble();
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 64,
        height: 6,
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(color: track ?? Tw.gray200, borderRadius: BorderRadius.circular(999)),
        child: FractionallySizedBox(
          widthFactor: pct,
          heightFactor: 1,
          child: DecoratedBox(decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(999))),
        ),
      ),
      const SizedBox(width: 8),
      Text('${jsText(value ?? 0)}%',
          style: twText(14, weight: medium ? FontWeight.w500 : null, color: dark ? Tw.gray300 : Tw.gray700)),
    ]);
  }
}

// ── Page header ──────────────────────────────────────────────────────────────

/// Breadcrumb, then `flex items-start justify-between mb-8`: a `text-4xl
/// font-bold mb-2` title over the `text-gray-600` subtitle, buttons right.
class EmailPageHeader extends StatelessWidget {
  const EmailPageHeader({super.key, required this.crumb, required this.title, required this.subtitle, this.actions = const []});

  final String crumb;
  final String title;
  final String subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Breadcrumb(items: [Crumb(crumb)]),
      Padding(
        padding: const EdgeInsets.only(bottom: 32),
        child: PhoneStack(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: twText(36, lineHeight: 40, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
              const SizedBox(height: 8),
              Text(subtitle, style: twText(16, color: dark ? Tw.gray400 : Tw.gray600)),
            ]),
          ),
          for (final (i, a) in actions.indexed) ...[if (i > 0) const SizedBox(width: 12), a],
        ]),
      ),
    ]);
  }
}

/// `flex items-center gap-2 px-5 py-2 bg-primary-600 hover:bg-primary-700
/// text-white rounded-full font-semibold shadow-lg`.
class EmailPillButton extends StatelessWidget {
  const EmailPillButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon = LucideIcons.plus,
    this.iconSize = 20,
    this.color = Tw.primary600,
    this.hoverColor = Tw.primary700,
    this.vertical = 8,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData icon;
  final double iconSize;
  final Color color;
  final Color hoverColor;
  final double vertical;

  /// Shows Loader2 in place of the icon.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1 : .5,
      child: Hoverable(
        onTap: onTap,
        builder: (hover) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: EdgeInsets.symmetric(horizontal: 20, vertical: vertical),
          decoration: BoxDecoration(
            color: hover && enabled ? hoverColor : color,
            borderRadius: BorderRadius.circular(999),
            boxShadow: Tw.shadowLg,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (busy) SpinIcon(size: iconSize, color: Tw.white) else Icon(icon, size: iconSize, color: Tw.white),
            const SizedBox(width: 8),
            Text(label, style: twText(16, weight: FontWeight.w600, color: Tw.white)),
          ]),
        ),
      ),
    );
  }
}

// ── Stats ────────────────────────────────────────────────────────────────────

/// `grid grid-cols-N gap-4 mb-8`, rows stretched to their tallest card.
class EmailStatsGrid extends StatelessWidget {
  const EmailStatsGrid({super.key, required this.columns, required this.children});

  final int columns;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    // grid-cols-1 sm:grid-cols-2 lg:grid-cols-N.
    final w = MediaQuery.sizeOf(context).width;
    final columns = w >= 1024 ? this.columns : (w >= 640 ? (this.columns < 2 ? this.columns : 2) : 1);
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += columns) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 16));
      rows.add(IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var c = 0; c < columns; c++) ...[
            if (c > 0) const SizedBox(width: 16),
            Expanded(child: i + c < children.length ? children[i + c] : const SizedBox()),
          ],
        ]),
      ));
    }
    return Padding(padding: const EdgeInsets.only(bottom: 32), child: Column(children: rows));
  }
}

/// `bg-white dark:bg-dark-card rounded-xl border p-5`.
class EmailStatCard extends StatelessWidget {
  const EmailStatCard({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.iconBg,
    this.iconFg,
    this.valueColor,
    this.valueDarkColor = Tw.white,
    this.labelDarkColor = Tw.gray300,
    this.darkBg = Tw.darkCard,
    this.loading = false,
    this.skeletonHeight = 24,
    this.skeletonWidth = 32,
  });

  final String label;
  final String value;

  /// With an icon: `flex items-center gap-4` and a `p-3 rounded-xl` icon box.
  final IconData? icon;
  final Color? iconBg;
  final Color? iconFg;

  /// Coloured value (`text-primary-600` …), the same in both themes.
  final Color? valueColor;
  final Color valueDarkColor;
  final Color labelDarkColor;
  final Color darkBg;
  final bool loading;
  final double skeletonHeight;
  final double skeletonWidth;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (loading)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Pulse(
              child: Container(
                width: skeletonWidth,
                height: skeletonHeight,
                decoration: BoxDecoration(color: dark ? Tw.gray700 : Tw.gray200, borderRadius: BorderRadius.circular(4)),
              ),
            ),
          )
        else
          Text(value,
              style: twText(24,
                  lineHeight: 32,
                  weight: FontWeight.w700,
                  color: valueColor ?? (dark ? valueDarkColor : Tw.gray900))),
        if (icon == null) const SizedBox(height: 4),
        Text(label, style: twText(14, color: dark ? labelDarkColor : Tw.gray500)),
      ],
    );
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: dark ? darkBg : Tw.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
      ),
      child: icon == null
          ? Align(alignment: Alignment.centerLeft, child: text)
          : Row(children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, size: 20, color: iconFg),
              ),
              const SizedBox(width: 16),
              Expanded(child: text),
            ]),
    );
  }
}

// ── animate-pulse / animate-bounce / animate-ping ────────────────────────────

/// `animate-pulse`: opacity 1 → .5 → 1 every 2s.
class Pulse extends StatefulWidget {
  const Pulse({super.key, required this.child});

  final Widget child;

  @override
  State<Pulse> createState() => _PulseState();
}

class _PulseState extends State<Pulse> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();
  static const _curve = Cubic(.4, 0, .6, 1);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, child) {
          final t = _c.value;
          final o = t < .5 ? 1 - .5 * _curve.transform(t * 2) : .5 + .5 * _curve.transform((t - .5) * 2);
          return Opacity(opacity: o, child: child);
        },
        child: widget.child,
      );
}

/// The table placeholder: `flex items-center gap-4 px-6 py-4 border-b`, a
/// 16px square then bars of the given widths.
class SkeletonRows extends StatelessWidget {
  const SkeletonRows({super.key, required this.widths, this.count = 5});

  final List<double> widths;
  final int count;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final block = dark ? Tw.gray700 : Tw.gray200;
    return EmailTableBox(
      child: Column(children: [
        for (var i = 0; i < count; i++)
          Pulse(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              decoration:
                  BoxDecoration(border: Border(bottom: BorderSide(color: dark ? Tw.darkBorder : Tw.gray100))),
              // Placeholder bars: cut off at the edge on a narrow screen.
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const NeverScrollableScrollPhysics(),
                child: Row(children: [
                Container(
                    width: 16, height: 16, decoration: BoxDecoration(color: block, borderRadius: BorderRadius.circular(4))),
                for (final w in widths) ...[
                  const SizedBox(width: 16),
                  Container(
                      width: w, height: 12, decoration: BoxDecoration(color: block, borderRadius: BorderRadius.circular(4))),
                ],
              ]),
              ),
            ),
          ),
      ]),
    );
  }
}

/// `bg-white dark:bg-dark-card rounded-xl border overflow-hidden`.
class EmailTableBox extends StatelessWidget {
  const EmailTableBox({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
      ),
      child: child,
    );
  }
}

/// The bouncing-icon empty state of mail-accounts / contact-lists.
class BouncingEmptyState extends StatefulWidget {
  const BouncingEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.circle,
    required this.circleDark,
    required this.iconColor,
    required this.iconDarkColor,
    required this.dot,
  });

  final IconData icon;
  final String title;
  final String description;
  final Color circle;
  final Color circleDark;
  final Color iconColor;
  final Color iconDarkColor;
  final Color dot;

  @override
  State<BouncingEmptyState> createState() => _BouncingEmptyStateState();
}

class _BouncingEmptyStateState extends State<BouncingEmptyState> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();
  static const _down = Cubic(.8, 0, 1, 1);
  static const _up = Cubic(0, 0, .2, 1);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return EmailTableBox(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 80),
        child: Column(children: [
          AnimatedBuilder(
            animation: _c,
            builder: (_, _) {
              final t = _c.value;
              // translateY(-25%) ↔ 0 on the 80px circle.
              final y = t < .5 ? -20 * (1 - _down.transform(t * 2)) : -20 * _up.transform((t - .5) * 2);
              final ping = (t / .75).clamp(0.0, 1.0);
              final p = _up.transform(ping);
              return SizedBox(
                width: 80,
                height: 80,
                child: Stack(clipBehavior: Clip.none, children: [
                  Transform.translate(
                    offset: Offset(0, y),
                    child: Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: dark ? widget.circleDark : widget.circle),
                      child: Icon(widget.icon, size: 36, color: dark ? widget.iconDarkColor : widget.iconColor),
                    ),
                  ),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: Opacity(
                      opacity: 1 - p,
                      child: Transform.scale(
                        scale: 1 + p,
                        child: Container(
                            width: 12, height: 12, decoration: BoxDecoration(shape: BoxShape.circle, color: widget.dot)),
                      ),
                    ),
                  ),
                ]),
              );
            },
          ),
          const SizedBox(height: 16),
          Text(widget.title, style: twText(18, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray800)),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Text(widget.description,
                textAlign: TextAlign.center, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
          ),
        ]),
      ),
    );
  }
}

// ── Keyboard-navigable dropdown list ─────────────────────────────────────────

class MenuEntry {
  const MenuEntry({required this.label, required this.onSelect, this.selected = false, this.disabled = false});

  final String label;
  final VoidCallback onSelect;
  final bool selected;
  final bool disabled;
}

/// The open list of a dropdown: takes focus, ↑/↓ (and Home/End) move the
/// highlight, Enter/Space picks, Tab closes; Esc is the [Popover]'s.
class MenuList extends StatefulWidget {
  const MenuList({super.key, required this.entries, required this.close, required this.itemBuilder});

  final List<MenuEntry> entries;
  final VoidCallback close;
  final Widget Function(BuildContext context, MenuEntry entry, bool highlighted) itemBuilder;

  @override
  State<MenuList> createState() => _MenuListState();
}

class _MenuListState extends State<MenuList> {
  final _focus = FocusNode(debugLabel: 'menu list');
  int _index = -1;

  @override
  void initState() {
    super.initState();
    _index = widget.entries.indexWhere((e) => e.selected && !e.disabled);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _move(int delta) {
    final n = widget.entries.length;
    if (n == 0) return;
    var i = _index;
    for (var step = 0; step < n; step++) {
      i = i < 0 ? (delta > 0 ? 0 : n - 1) : (i + delta) % n;
      if (i < 0) i += n;
      if (!widget.entries[i].disabled) {
        setState(() => _index = i);
        return;
      }
    }
  }

  void _pick(MenuEntry e) {
    if (e.disabled) return;
    widget.close();
    e.onSelect();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      _move(1);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _move(-1);
    } else if (key == LogicalKeyboardKey.home) {
      _index = -1;
      _move(1);
    } else if (key == LogicalKeyboardKey.end) {
      _index = -1;
      _move(-1);
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space) {
      if (_index >= 0 && _index < widget.entries.length) _pick(widget.entries[_index]);
    } else if (key == LogicalKeyboardKey.tab) {
      widget.close();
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, e) in widget.entries.indexed)
            MouseRegion(
              cursor: e.disabled ? MouseCursor.defer : SystemMouseCursors.click,
              onEnter: (_) {
                if (!e.disabled) setState(() => _index = i);
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _pick(e),
                child: widget.itemBuilder(context, e, i == _index),
              ),
            ),
        ],
      ),
    );
  }
}

/// Opens a [Popover] from the keyboard: Enter, Space, ↓ or ↑ on the focused
/// trigger. Shows a focus ring through [builder]'s `focused`.
class KeyboardTrigger extends StatefulWidget {
  const KeyboardTrigger({super.key, required this.popover, required this.builder, this.enabled = true, this.tooltip, this.focusNode});

  final GlobalKey<PopoverState> popover;
  final bool enabled;
  final String? tooltip;
  final FocusNode? focusNode;
  final Widget Function(bool hover, bool focused) builder;

  @override
  State<KeyboardTrigger> createState() => _KeyboardTriggerState();
}

class _KeyboardTriggerState extends State<KeyboardTrigger> {
  late final FocusNode _focus = widget.focusNode ?? FocusNode(debugLabel: 'dropdown trigger');
  bool _focused = false;

  @override
  void dispose() {
    if (widget.focusNode == null) _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focus,
      canRequestFocus: widget.enabled,
      onFocusChange: (f) => setState(() => _focused = f),
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent || !widget.enabled) return KeyEventResult.ignored;
        final k = event.logicalKey;
        if (k == LogicalKeyboardKey.enter ||
            k == LogicalKeyboardKey.numpadEnter ||
            k == LogicalKeyboardKey.space ||
            k == LogicalKeyboardKey.arrowDown ||
            k == LogicalKeyboardKey.arrowUp) {
          widget.popover.currentState?.open();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Hoverable(
        tooltip: widget.tooltip,
        onTap: widget.enabled
            ? () {
                _focus.requestFocus();
                widget.popover.currentState?.toggle();
              }
            : null,
        builder: (hover) => widget.builder(hover, _focused),
      ),
    );
  }
}

// ── Form fields ──────────────────────────────────────────────────────────────

/// `block text-sm font-semibold text-gray-700 dark:text-gray-300 mb-1.5`.
class EmailLabel extends StatelessWidget {
  const EmailLabel(this.text, {super.key, this.required = false, this.aside, this.small = false});

  final String text;
  final bool required;

  /// Trailing `text-xs font-normal text-gray-400` note.
  final String? aside;

  /// `block text-xs font-semibold text-gray-600 dark:text-gray-400 mb-1`.
  final bool small;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final style = small
        ? twText(12, weight: FontWeight.w600, color: dark ? Tw.gray400 : Tw.gray600)
        : twText(14, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray700);
    return Padding(
      padding: EdgeInsets.only(bottom: small ? 4 : 6),
      child: Text.rich(TextSpan(style: style, children: [
        TextSpan(text: text),
        if (required) const TextSpan(text: ' *', style: TextStyle(color: Tw.red500)),
        if (aside != null) TextSpan(text: ' $aside', style: twText(12, weight: FontWeight.w400, color: Tw.gray400)),
      ])),
    );
  }
}

/// `text-xs text-red-500 dark:text-red-400 mt-1`.
class EmailFieldError extends StatelessWidget {
  const EmailFieldError(this.message, {super.key});

  final String? message;

  @override
  Widget build(BuildContext context) {
    if (message == null || message!.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(message!, style: twText(12, color: context.isDark ? Tw.red400 : Tw.red500)),
    );
  }
}

/// The modal inputs' chrome: `w-full border rounded-lg text-sm
/// focus:ring-2 focus:ring-primary-500 bg-white dark:bg-dark-card`, red when
/// [error] (`border-red-400 bg-red-50 dark:border-red-500`; the dark
/// background stays dark-card — that class wins in the web's CSS).
class _InputFrame extends StatelessWidget {
  const _InputFrame({
    required this.child,
    required this.focused,
    required this.error,
    required this.padding,
    this.radius = 8,
    this.lightBorder = Tw.gray300,
    this.darkBorder = Tw.gray700,
    this.lightBg = Tw.white,
    this.darkBg = Tw.darkCard,
    this.ringWidth = 2,
  });

  final Widget child;
  final bool focused;
  final bool error;
  final EdgeInsets padding;
  final double radius;
  final Color lightBorder;
  final Color darkBorder;
  final Color lightBg;
  final Color darkBg;
  final double ringWidth;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      padding: padding,
      decoration: BoxDecoration(
        color: dark ? darkBg : (error ? Tw.red50 : lightBg),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: error ? (dark ? Tw.red500 : Tw.red400) : (dark ? darkBorder : lightBorder)),
        boxShadow: focused ? [BoxShadow(color: Tw.primary500, spreadRadius: ringWidth)] : null,
      ),
      child: child,
    );
  }
}

class EmailInput extends StatefulWidget {
  const EmailInput({
    super.key,
    required this.controller,
    this.placeholder,
    this.error = false,
    this.enabled = true,
    this.password = false,
    this.lines = 1,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    this.radius = 8,
    this.lightBorder = Tw.gray300,
    this.darkBorder = Tw.gray700,
    this.lightBg = Tw.white,
    this.darkBg = Tw.darkCard,
    this.ringWidth = 2,
    this.digitsOnly = false,
    this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
    this.width,
  });

  final TextEditingController controller;
  final String? placeholder;
  final bool error;
  final bool enabled;

  /// `type="password"`: obscured, with a show/hide toggle.
  final bool password;

  /// `rows`; 1 is an `<input>` (Enter calls [onSubmitted]).
  final int lines;
  final EdgeInsets padding;
  final double radius;
  final Color lightBorder;
  final Color darkBorder;
  final Color lightBg;
  final Color darkBg;
  final double ringWidth;

  /// `type="number" min="0"`.
  final bool digitsOnly;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;
  final double? width;

  @override
  State<EmailInput> createState() => _EmailInputState();
}

class _EmailInputState extends State<EmailInput> {
  final _focus = FocusNode();
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  void _onFocus() => setState(() {});

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final multi = widget.lines > 1;
    final field = TextField(
      controller: widget.controller,
      focusNode: _focus,
      enabled: widget.enabled,
      autofocus: widget.autofocus,
      obscureText: widget.password && !_visible,
      enableSuggestions: !widget.password,
      autocorrect: !widget.password,
      minLines: widget.lines,
      maxLines: widget.lines,
      keyboardType: multi ? TextInputType.multiline : (widget.digitsOnly ? TextInputType.number : TextInputType.text),
      textInputAction: multi ? TextInputAction.newline : TextInputAction.done,
      inputFormatters: widget.digitsOnly ? [FilteringTextInputFormatter.digitsOnly] : null,
      onChanged: widget.onChanged,
      onSubmitted: multi ? null : widget.onSubmitted,
      style: twText(14, color: dark ? Tw.white : Tw.gray900),
      cursorColor: dark ? Tw.white : Tw.gray900,
      decoration: InputDecoration(
        isCollapsed: true, contentPadding: EdgeInsets.zero,
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
        hintText: widget.placeholder,
        hintStyle: twText(14, color: dark ? Tw.gray500 : Tw.gray400),
      ),
    );
    return Opacity(
      opacity: widget.enabled ? 1 : .5,
      child: MouseRegion(
        cursor: widget.enabled ? SystemMouseCursors.text : SystemMouseCursors.forbidden,
        child: GestureDetector(
          onTap: widget.enabled ? _focus.requestFocus : null,
          child: SizedBox(
            width: widget.width,
            child: _InputFrame(
              focused: _focus.hasFocus,
              error: widget.error,
              padding: widget.padding,
              radius: widget.radius,
              lightBorder: widget.lightBorder,
              darkBorder: widget.darkBorder,
              lightBg: widget.lightBg,
              darkBg: widget.darkBg,
              ringWidth: widget.ringWidth,
              child: widget.password
                  ? Row(children: [
                      Expanded(child: field),
                      const SizedBox(width: 8),
                      Hoverable(
                        tooltip: _visible ? 'Hide password'.tr : 'Show password'.tr,
                        onTap: widget.enabled ? () => setState(() => _visible = !_visible) : null,
                        builder: (hover) => Icon(_visible ? LucideIcons.eyeOff : LucideIcons.eye,
                            size: 16,
                            color: hover ? (dark ? Tw.gray200 : Tw.gray700) : (dark ? Tw.gray400 : Tw.gray500)),
                      ),
                    ])
                  : field,
            ),
          ),
        ),
      ),
    );
  }
}

class EmailOption {
  const EmailOption(this.value, this.label);

  final String value;
  final String label;
}

/// A `<select>` in the modal chrome. The open list is keyboard-driven
/// ([MenuList]); like a browser, an unmatched value shows the first label.
class EmailSelect extends StatefulWidget {
  const EmailSelect({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.enabled = true,
    this.error = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    this.radius = 8,
    this.lightBorder = Tw.gray300,
    this.darkBorder = Tw.gray700,
    this.darkBg = Tw.darkCard,
    this.ringWidth = 2,
    this.width,
    this.panelWidth,
  });

  final String value;
  final List<EmailOption> options;
  final ValueChanged<String> onChanged;
  final bool enabled;
  final bool error;
  final EdgeInsets padding;
  final double radius;
  final Color lightBorder;
  final Color darkBorder;
  final Color darkBg;
  final double ringWidth;

  /// Fixed width for the closed field; null fills the parent.
  final double? width;

  /// Width of the open list; null matches the field.
  final double? panelWidth;

  @override
  State<EmailSelect> createState() => _EmailSelectState();
}

class _EmailSelectState extends State<EmailSelect> {
  final _popover = GlobalKey<PopoverState>();
  final _focus = FocusNode(debugLabel: 'select');
  bool _open = false;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final selected = widget.options.where((o) => o.value == widget.value).firstOrNull ?? widget.options.firstOrNull;
    Widget body(double? panelWidth) => Popover(
          key: _popover,
          offset: const Offset(0, 4),
          onOpenChanged: (open) {
            setState(() => _open = open);
            if (!open && mounted) _focus.requestFocus();
          },
          anchor: (context, toggle, open) => KeyboardTrigger(
            popover: _popover,
            focusNode: _focus,
            enabled: widget.enabled,
            builder: (hover, focused) => Opacity(
              opacity: widget.enabled ? 1 : .5,
              child: SizedBox(
                width: widget.width,
                child: _InputFrame(
                  focused: focused || _open,
                  error: widget.error,
                  padding: widget.padding,
                  radius: widget.radius,
                  lightBorder: widget.lightBorder,
                  darkBorder: widget.darkBorder,
                  darkBg: widget.darkBg,
                  ringWidth: widget.ringWidth,
                  child: Row(mainAxisSize: widget.width == null ? MainAxisSize.max : MainAxisSize.min, children: [
                    Flexible(
                      fit: widget.width == null ? FlexFit.tight : FlexFit.loose,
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
            width: panelWidth,
            radius: 8,
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: SingleChildScrollView(
                child: MenuList(
                  close: close,
                  entries: [
                    for (final o in widget.options)
                      MenuEntry(label: o.label, selected: o.value == widget.value, onSelect: () => widget.onChanged(o.value)),
                  ],
                  itemBuilder: (context, e, highlighted) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    color: highlighted ? (dark ? Tw.darkBorder : Tw.gray100) : null,
                    child: Row(children: [
                      Expanded(
                        child: Text(e.label,
                            style: twText(14,
                                weight: e.selected ? FontWeight.w600 : null,
                                color: e.selected ? (dark ? Tw.primary300 : Tw.primary700) : (dark ? Tw.gray200 : Tw.gray800))),
                      ),
                      if (e.selected) Icon(LucideIcons.check, size: 14, color: dark ? Tw.primary300 : Tw.primary700),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        );
    if (widget.width != null || widget.panelWidth != null) return body(widget.panelWidth ?? widget.width);
    return LayoutBuilder(builder: (context, box) => body(box.maxWidth));
  }
}

/// A Tailwind checkbox (`w-4 h-4 text-primary-600 rounded`).
class EmailCheckbox extends StatelessWidget {
  const EmailCheckbox({super.key, required this.value, required this.onChanged, this.tooltip});

  final bool value;
  final ValueChanged<bool> onChanged;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      tooltip: tooltip,
      onTap: () => onChanged(!value),
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        width: 16,
        height: 16,
        decoration: BoxDecoration(
          color: value ? Tw.primary600 : (dark ? Tw.gray700 : Tw.white),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
              color: value ? Tw.primary600 : (hover ? Tw.primary500 : (dark ? Tw.gray600 : Tw.gray300))),
        ),
        child: value ? const Icon(LucideIcons.check, size: 12, color: Tw.white) : null,
      ),
    );
  }
}

// ── Modal frame ──────────────────────────────────────────────────────────────

/// The web's `fixed inset-0 z-50 flex bg-black/50 backdrop-blur-sm p-4`
/// overlays. The backdrop does not close them (the web's has no handler);
/// Esc does, unless the body marks itself busy with [setEmailDialogBusy].
/// Toasts raised inside land above the backdrop.
Future<T?> showEmailDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  Alignment alignment = Alignment.center,
  EdgeInsets padding = const EdgeInsets.all(16),
  Color barrierColor = const Color(0x80000000),
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 150),
    pageBuilder: (context, _, _) => SafeArea(child: _EmailDialogFrame(
      alignment: alignment,
      padding: padding,
      barrierColor: barrierColor,
      child: Builder(builder: builder),
    )),
    transitionBuilder: (context, animation, _, child) => FadeTransition(opacity: animation, child: child),
  );
}

void setEmailDialogBusy(BuildContext context, bool busy) => WoxeloDialogBusy.of(context)?.value = busy;

class _EmailDialogFrame extends StatefulWidget {
  const _EmailDialogFrame({required this.alignment, required this.padding, required this.barrierColor, required this.child});

  final Alignment alignment;
  final EdgeInsets padding;
  final Color barrierColor;
  final Widget child;

  @override
  State<_EmailDialogFrame> createState() => _EmailDialogFrameState();
}

class _EmailDialogFrameState extends State<_EmailDialogFrame> {
  final _busy = ValueNotifier(false);
  final _focus = FocusNode(debugLabel: 'email dialog');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Keeps Esc inside this route even before a field takes focus.
      if (mounted && !_focus.hasFocus) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _busy.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: _busy,
      builder: (context, busy, child) => PopScope(canPop: !busy, child: child!),
      child: WoxeloDialogBusy(
        notifier: _busy,
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): () {
              if (!_busy.value) Navigator.of(context).maybePop();
            },
          },
          child: Focus(
            focusNode: _focus,
            child: ScaffoldMessenger(
              child: Scaffold(
                backgroundColor: Colors.transparent,
                body: Stack(children: [
                  Positioned.fill(
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                      child: ColoredBox(color: widget.barrierColor),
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

/// `bg-white dark:bg-dark-card shadow-2xl border` card, scrolling when taller
/// than [maxHeight].
class EmailModalCard extends StatelessWidget {
  const EmailModalCard({
    super.key,
    required this.width,
    required this.child,
    this.radius = 16,
    this.maxHeight,
    this.height,
    this.darkColor = Tw.darkCard,
  });

  final double width;
  final Widget child;
  final double radius;
  final double? maxHeight;
  final double? height;
  final Color darkColor;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Material(
      type: MaterialType.transparency,
      child: Container(
        width: width,
        height: height,
        constraints: maxHeight == null ? null : BoxConstraints(maxHeight: maxHeight!),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: dark ? darkColor : Tw.white,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
          boxShadow: Tw.shadow2xl,
        ),
        child: height != null ? child : SingleChildScrollView(child: child),
      ),
    );
  }
}

/// `p-2 hover:bg-gray-100 dark:hover:bg-gray-700 rounded-lg` close X.
class EmailCloseButton extends StatelessWidget {
  const EmailCloseButton({super.key, required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Opacity(
      opacity: onTap == null ? .5 : 1,
      child: Hoverable(
        tooltip: 'Close'.tr,
        onTap: onTap,
        builder: (hover) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: hover && onTap != null ? (dark ? Tw.gray700 : Tw.gray100) : null,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(LucideIcons.x, size: 20, color: dark ? Tw.gray400 : Tw.gray500),
        ),
      ),
    );
  }
}

/// `flex items-center justify-between px-6 pt-6 pb-4 border-b`: a `p-2
/// rounded-xl` tinted icon, `text-xl font-bold` title, `text-xs` subtitle.
class EmailModalHeader extends StatelessWidget {
  const EmailModalHeader({
    super.key,
    required this.icon,
    required this.iconBg,
    required this.iconBgDark,
    required this.iconFg,
    required this.iconFgDark,
    required this.title,
    required this.subtitle,
    required this.onClose,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconBgDark;
  final Color iconFg;
  final Color iconFgDark;
  final String title;
  final String subtitle;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: dark ? Tw.gray700 : Tw.gray100))),
      child: Row(children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: dark ? iconBgDark : iconBg, borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, size: 20, color: dark ? iconFgDark : iconFg),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: twText(20, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
            Text(subtitle, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
          ]),
        ),
        EmailCloseButton(onTap: onClose),
      ]),
    );
  }
}

/// `flex gap-3 pt-2`: the `flex-1 py-2.5 bg-primary-600 rounded-xl` submit
/// (spinner while [loading]) and the grey Cancel.
class EmailModalActions extends StatelessWidget {
  const EmailModalActions({
    super.key,
    required this.submitLabel,
    required this.onSubmit,
    required this.onCancel,
    this.loading = false,
  });

  final String submitLabel;
  final VoidCallback? onSubmit;
  final VoidCallback? onCancel;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(children: [
        Expanded(
          child: Hoverable(
            onTap: loading ? null : onSubmit,
            builder: (hover) => AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: loading ? Tw.primary400 : (hover ? Tw.primary700 : Tw.primary600),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                if (loading) ...[const SpinIcon(size: 16, color: Tw.white), const SizedBox(width: 8)],
                Flexible(
                  child: Text(submitLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: twText(16, weight: FontWeight.w600, color: Tw.white)),
                ),
              ]),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Opacity(
            opacity: onCancel == null ? .5 : 1,
            child: Hoverable(
              onTap: onCancel,
              builder: (hover) => AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(vertical: 10),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: hover && onCancel != null ? (dark ? Tw.gray600 : Tw.gray200) : (dark ? Tw.gray700 : Tw.gray100),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text('Cancel'.tr, style: twText(16, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray700)),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
