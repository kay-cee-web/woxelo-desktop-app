import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/popover.dart';
import '../../../core/widgets/tw_breakpoints.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../projects/widgets/react_project_card.dart';

/// Building blocks shared by the course and course-category screens: the
/// Tailwind colours they use that [Tw] lacks, the inputs and `<select>`s in
/// each modal's own skin, the modal frame, the header and the stat cards.

abstract final class Tc {
  static const purple100 = Color(0xFFF3E8FF);
  static const purple400 = Color(0xFFC084FC);
  static const purple600 = Color(0xFF9333EA);
  static const purple900 = Color(0xFF581C87);
  static const teal50 = Color(0xFFF0FDFA);
  static const teal100 = Color(0xFFCCFBF1);
  static const teal200 = Color(0xFF99F6E4);
  static const teal300 = Color(0xFF5EEAD4);
  static const teal400 = Color(0xFF2DD4BF);
  static const teal600 = Color(0xFF0D9488);
  static const teal700 = Color(0xFF0F766E);
  static const teal800 = Color(0xFF115E59);
  static const teal900 = Color(0xFF134E4A);
  static const orange100 = Color(0xFFFFEDD5);
  static const orange400 = Color(0xFFFB923C);
  static const orange600 = Color(0xFFEA580C);
  static const orange900 = Color(0xFF7C2D12);
  static const cyan100 = Color(0xFFCFFAFE);
  static const cyan400 = Color(0xFF22D3EE);
  static const cyan600 = Color(0xFF0891B2);
  static const cyan900 = Color(0xFF164E63);
  static const violet50 = Color(0xFFF5F3FF);
  static const violet200 = Color(0xFFDDD6FE);
  static const violet300 = Color(0xFFC4B5FD);
  static const violet400 = Color(0xFFA78BFA);
  static const violet600 = Color(0xFF7C3AED);
  static const violet700 = Color(0xFF6D28D9);
  static const violet800 = Color(0xFF5B21B6);
  static const violet950 = Color(0xFF2E1065);
  static const green50 = Color(0xFFF0FDF4);
  static const green100 = Color(0xFFDCFCE7);
  static const green200 = Color(0xFFBBF7D0);
  static const green400 = Color(0xFF4ADE80);
  static const green500 = Color(0xFF22C55E);
  static const green600 = Color(0xFF16A34A);
  static const green700 = Color(0xFF15803D);
  static const green800 = Color(0xFF166534);
  static const green900 = Color(0xFF14532D);
  static const blue100 = Color(0xFFDBEAFE);
  static const blue400 = Color(0xFF60A5FA);
  static const blue600 = Color(0xFF2563EB);
  static const blue900 = Color(0xFF1E3A8A);
  static const red100 = Color(0xFFFEE2E2);
  static const emerald100 = Color(0xFFD1FAE5);
  static const emerald400 = Color(0xFF34D399);
  static const emerald600 = Color(0xFF059669);
  static const emerald900 = Color(0xFF064E3B);
  static const amber100 = Color(0xFFFEF3C7);
}

// ── Inputs ───────────────────────────────────────────────────────────────────

/// One `className` worth of input styling.
class FieldSkin {
  const FieldSkin({
    required this.fill,
    required this.border,
    required this.text,
    this.radius = 8,
    this.fontSize = 16,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    this.ring = AppColors.primary500,
  });

  final Color fill;
  final Color border;
  final Color text;
  final double radius;
  final double fontSize;
  final EdgeInsets padding;
  final Color ring;

  /// CreateCourseModal: `px-4 py-3 border-gray-300 rounded-lg bg-white dark:bg-dark-card`.
  factory FieldSkin.wizard(bool dark) => FieldSkin(
        fill: dark ? Tw.darkCard : Tw.white,
        border: dark ? Tw.darkBorder : Tw.gray300,
        text: dark ? Tw.white : Tw.gray900,
      );

  /// CreateCourseCategoryModal: as [wizard] with `text-sm`.
  factory FieldSkin.category(bool dark) => FieldSkin(
        fill: dark ? Tw.darkCard : Tw.white,
        border: dark ? Tw.darkBorder : Tw.gray300,
        text: dark ? Tw.white : Tw.gray900,
        fontSize: 14,
      );

  /// AddModuleModal / AddLessonModal: `border-gray-200 rounded-xl bg-gray-50 dark:bg-dark-bg`.
  factory FieldSkin.soft(bool dark) => FieldSkin(
        fill: dark ? Tw.darkBg : Tw.gray50,
        border: dark ? Tw.darkBorder : Tw.gray200,
        text: dark ? Tw.white : Tw.gray900,
        radius: 12,
      );

  /// PricingSettingsStep: `border-gray-200 dark:border-gray-700 rounded-xl bg-white dark:bg-gray-800 text-sm`.
  factory FieldSkin.pricing(bool dark) => FieldSkin(
        fill: dark ? Tw.gray800 : Tw.white,
        border: dark ? Tw.gray700 : Tw.gray200,
        text: dark ? Tw.white : Tw.gray900,
        radius: 12,
        fontSize: 14,
      );

  /// The wizard's "New Category" modal: `px-4 py-2.5 rounded-xl dark:bg-dark-bg text-sm`.
  factory FieldSkin.compact(bool dark) => FieldSkin(
        fill: dark ? Tw.darkBg : Tw.white,
        border: dark ? Tw.darkBorder : Tw.gray300,
        text: dark ? Tw.white : Tw.gray900,
        radius: 12,
        fontSize: 14,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      );

  double get lineHeight => fontSize == 14 ? 20 : 24;
}

/// An `<input>` / `<textarea>` bound to a plain value, `focus:ring-2`.
class CInput extends StatefulWidget {
  const CInput({
    super.key,
    required this.value,
    required this.onChanged,
    required this.skin,
    this.hint,
    this.lines = 1,
    this.grow = false,
    this.minHeight,
    this.number = false,
    this.decimal = false,
    this.prefix,
    this.prefixWidth = 0,
    this.prefixLeft = 16,
    this.autofocus = false,
    this.onSubmitted,
    this.borderless = false,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final FieldSkin skin;
  final String? hint;

  /// `rows`. With [grow] the box starts at this many and grows with the text.
  final int lines;
  final bool grow;
  final double? minHeight;
  final bool number;
  final bool decimal;

  /// Absolutely placed adornment on the left (`$`, link icon), with the
  /// input's left padding widened to [prefixWidth].
  final Widget? prefix;
  final double prefixWidth;
  final double prefixLeft;
  final bool autofocus;
  final VoidCallback? onSubmitted;

  /// The TinyMCE-framed textarea draws its own border.
  final bool borderless;

  @override
  State<CInput> createState() => _CInputState();
}

class _CInputState extends State<CInput> {
  late final _controller = TextEditingController(text: widget.value);
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void didUpdateWidget(CInput old) {
    super.didUpdateWidget(old);
    if (widget.value != _controller.text) {
      _controller.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final s = widget.skin;
    final multiline = widget.lines > 1 || widget.grow;
    final focused = _focus.hasFocus;
    final field = TextField(
      controller: _controller,
      focusNode: _focus,
      autofocus: widget.autofocus,
      minLines: multiline ? widget.lines : 1,
      maxLines: multiline ? (widget.grow ? null : widget.lines) : 1,
      keyboardType: widget.number
          ? TextInputType.numberWithOptions(decimal: widget.decimal)
          : (multiline ? TextInputType.multiline : TextInputType.text),
      inputFormatters: widget.number
          ? [FilteringTextInputFormatter.allow(widget.decimal ? RegExp(r'[0-9.]') : RegExp(r'[0-9]'))]
          : null,
      onChanged: widget.onChanged,
      onSubmitted: multiline || widget.onSubmitted == null ? null : (_) => widget.onSubmitted!(),
      cursorColor: dark ? Tw.white : Tw.gray900,
      style: TextStyle(fontSize: s.fontSize, height: s.lineHeight / s.fontSize, color: s.text),
      decoration: InputDecoration(
        isCollapsed: true, contentPadding: EdgeInsets.zero,
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        hintText: widget.hint,
        hintMaxLines: multiline ? 4 : 1,
        hintStyle: TextStyle(fontSize: s.fontSize, height: s.lineHeight / s.fontSize, color: Tw.gray400),
      ),
    );
    final padded = Padding(
      padding: s.padding.copyWith(left: widget.prefix != null ? widget.prefixWidth : s.padding.left),
      child: field,
    );
    final body = Stack(alignment: Alignment.centerLeft, children: [
      padded,
      if (widget.prefix != null) Positioned(left: widget.prefixLeft, child: IgnorePointer(child: widget.prefix!)),
    ]);
    if (widget.borderless) {
      return ConstrainedBox(
        constraints: BoxConstraints(minHeight: widget.minHeight ?? 0),
        child: ColoredBox(color: s.fill, child: body),
      );
    }
    return MouseRegion(
      cursor: SystemMouseCursors.text,
      child: GestureDetector(
        onTap: _focus.requestFocus,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          constraints: BoxConstraints(minHeight: widget.minHeight ?? 0),
          alignment: multiline ? Alignment.topLeft : Alignment.centerLeft,
          decoration: BoxDecoration(
            color: s.fill,
            borderRadius: BorderRadius.circular(s.radius),
            border: Border.all(color: s.border),
            boxShadow: focused ? [BoxShadow(color: s.ring, spreadRadius: 2)] : null,
          ),
          child: body,
        ),
      ),
    );
  }
}

class CSelectOption {
  const CSelectOption(this.value, this.label);
  final String value;
  final String label;
}

/// A `<select>` drawn in its form's skin. Like a controlled React select, a
/// value with no matching option shows the first option.
class CSelect extends StatefulWidget {
  const CSelect({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    required this.skin,
    this.chevron = true,
    this.enabled = true,
  });

  final String value;
  final List<CSelectOption> options;
  final ValueChanged<String> onChanged;
  final FieldSkin skin;

  /// False for `appearance-none` selects.
  final bool chevron;
  final bool enabled;

  @override
  State<CSelect> createState() => _CSelectState();
}

class _CSelectState extends State<CSelect> {
  double _width = 240;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final s = widget.skin;
    final current = widget.options.where((o) => o.value == widget.value).firstOrNull ?? widget.options.firstOrNull;
    return Popover(
      offset: const Offset(0, 4),
      anchor: (context, toggle, open) => LayoutBuilder(builder: (context, box) {
        if (box.maxWidth.isFinite) _width = box.maxWidth;
        return Focus(
          onKeyEvent: (node, event) {
            if (widget.enabled &&
                event is KeyDownEvent &&
                (event.logicalKey == LogicalKeyboardKey.enter || event.logicalKey == LogicalKeyboardKey.space)) {
              toggle();
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: Builder(builder: (context) {
            final focused = Focus.of(context).hasFocus;
            return Hoverable(
              onTap: widget.enabled
                  ? () {
                      Focus.of(context).requestFocus();
                      toggle();
                    }
                  : null,
              builder: (_) => AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: s.padding,
                decoration: BoxDecoration(
                  color: s.fill,
                  borderRadius: BorderRadius.circular(s.radius),
                  border: Border.all(color: s.border),
                  boxShadow: open || focused ? [BoxShadow(color: s.ring, spreadRadius: 2)] : null,
                ),
                child: Row(children: [
                  Expanded(
                    child: Text(current?.label ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: s.fontSize, height: s.lineHeight / s.fontSize, color: s.text)),
                  ),
                  if (widget.chevron) ...[
                    const SizedBox(width: 8),
                    Icon(LucideIcons.chevronDown, size: 16, color: dark ? Tw.gray400 : Tw.gray600),
                  ],
                ]),
              ),
            );
          }),
        );
      }),
      panel: (context, close) => PopoverCard(
        width: _width,
        radius: 8,
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 280),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final o in widget.options)
                TwButton(
                  onTap: () {
                    close();
                    widget.onChanged(o.value);
                  },
                  radius: 0,
                  color: o.value == current?.value ? (dark ? Tw.gray800 : Tw.primary50) : null,
                  hoverColor: dark ? Tw.gray800 : Tw.gray100,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Text(o.label,
                      style: TextStyle(
                        fontSize: s.fontSize,
                        fontWeight: o.value == current?.value ? FontWeight.w500 : FontWeight.w400,
                        color: dark ? Tw.gray200 : Tw.gray800,
                      )),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// `block text-sm font-semibold mb-2` with the red asterisk.
class CLabel extends StatelessWidget {
  const CLabel(this.text, {super.key, this.required = false, this.color, this.note, this.gap = 8});

  final String text;
  final bool required;
  final Color? color;

  /// A normal-weight grey aside such as "(leave blank to keep current)".
  final String? note;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Padding(
      padding: EdgeInsets.only(bottom: gap),
      child: Text.rich(
        TextSpan(children: [
          TextSpan(text: text),
          if (required) const TextSpan(text: ' *', style: TextStyle(color: Tw.red500)),
          if (note != null)
            TextSpan(text: ' $note', style: const TextStyle(fontWeight: FontWeight.w400, color: Tw.gray400)),
        ]),
        style: TextStyle(
            fontSize: 14,
            height: 20 / 14,
            fontWeight: FontWeight.w600,
            color: color ?? (dark ? Tw.white : Tw.gray900)),
      ),
    );
  }
}

/// A plain icon button with a tooltip (`p-1.5 rounded-lg`, hover tint).
class CIconButton extends StatelessWidget {
  const CIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    required this.color,
    required this.hoverColor,
    this.hoverBg,
    this.size = 16,
    this.padding = 6,
    this.radius = 8,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final Color color;
  final Color hoverColor;
  final Color? hoverBg;
  final double size;
  final double padding;
  final double radius;

  @override
  Widget build(BuildContext context) => Hoverable(
        tooltip: tooltip,
        onTap: onTap,
        builder: (hover) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: EdgeInsets.all(padding),
          decoration: BoxDecoration(
            color: hover ? hoverBg : null,
            borderRadius: BorderRadius.circular(radius),
          ),
          child: Icon(icon, size: size, color: hover ? hoverColor : color),
        ),
      );
}

// ── Modal frame ──────────────────────────────────────────────────────────────

/// The web's `fixed inset-0 bg-black/50 flex items-center justify-…` overlay.
/// None of these modals close on a backdrop click (their overlays have no
/// onClick); Esc closes them, as a desktop dialog should. Each one carries its
/// own ScaffoldMessenger so a toast raised inside it shows above the backdrop.
Future<T?> showCourseOverlay<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  Alignment alignment = Alignment.center,
  EdgeInsets margin = EdgeInsets.zero,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 150),
    pageBuilder: (context, _, _) => SafeArea(child: _OverlayFrame(alignment: alignment, margin: margin, builder: builder)),
    transitionBuilder: (context, animation, _, child) => FadeTransition(opacity: animation, child: child),
  );
}

class _OverlayFrame extends StatelessWidget {
  const _OverlayFrame({required this.alignment, required this.margin, required this.builder});

  final Alignment alignment;
  final EdgeInsets margin;
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    return ScaffoldMessenger(
      child: Scaffold(
        backgroundColor: const Color(0x80000000),
        body: CallbackShortcuts(
          bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.of(context).maybePop()},
          child: Focus(
            autofocus: true,
            child: Align(
              alignment: alignment,
              child: Padding(padding: margin, child: Builder(builder: builder)),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Page header and stat cards ───────────────────────────────────────────────

class HeaderButton {
  const HeaderButton({required this.label, required this.icon, required this.onTap});
  final String label;
  final IconData icon;
  final VoidCallback onTap;
}

/// The course pages' header: breadcrumb, `text-3xl font-bold` title,
/// `text-gray-700 font-medium text-sm` subtitle, a `bg-primary-50` pill and a
/// `bg-primary-600 hover:bg-primary-700 shadow-lg` pill; `mb-12`.
class CourseHeader extends StatelessWidget {
  const CourseHeader({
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
  final HeaderButton secondary;
  final HeaderButton primary;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    Widget pill(HeaderButton b, bool isPrimary) => Hoverable(
          onTap: b.onTap,
          builder: (hover) {
            final Color bg;
            final Color fg;
            if (isPrimary) {
              bg = hover ? Tw.primary700 : Tw.primary600;
              fg = Tw.white;
            } else {
              bg = hover ? (dark ? Tw.primary900.withValues(alpha: .1) : Tw.primary700) : (dark ? Tw.darkCard : Tw.primary50);
              fg = hover && !dark ? Tw.white : (dark ? Tw.primary400 : Tw.primary700);
            }
            return AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(999),
                boxShadow: isPrimary ? Tw.shadowLg : null,
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(b.icon, size: 20, color: fg),
                const SizedBox(width: 8),
                Flexible(child: Text(b.label, style: twText(14, weight: FontWeight.w600, color: fg))),
              ]),
            );
          },
        );

    return Padding(
      padding: const EdgeInsets.only(bottom: 48),
      child: PhoneStack(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Breadcrumb(items: crumbs),
            Text(title, style: twText(30, lineHeight: 36, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
            const SizedBox(height: 4),
            Text(subtitle, style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray400 : Tw.gray700)),
          ]),
        ),
        const SizedBox(width: 16),
        Wrap(spacing: 12, runSpacing: 8, children: [
          pill(secondary, false),
          pill(primary, true),
        ]),
      ]),
    );
  }
}

class StatCardData {
  const StatCardData({
    required this.title,
    required this.value,
    required this.icon,
    required this.bg,
    required this.darkBg,
    required this.fg,
    required this.darkFg,
  });

  final String title;
  final String value;
  final IconData icon;
  final Color bg;
  final Color darkBg;
  final Color fg;
  final Color darkFg;
}

/// The four stat cards: `grid lg:grid-cols-4 gap-6`, each `rounded-xl px-6 py-10
/// hover:shadow border`, title + `text-3xl` value left, 56px icon tile right.
class StatCards extends StatelessWidget {
  const StatCards({super.key, required this.cards});

  final List<StatCardData> cards;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final columns = twColumns(context, md: 2, lg: 4);
    final rows = <Widget>[];
    for (var i = 0; i < cards.length; i += columns) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 24));
      rows.add(Row(children: [
        for (var c = 0; c < columns; c++) ...[
          if (c > 0) const SizedBox(width: 24),
          Expanded(child: i + c < cards.length ? _StatCard(card: cards[i + c], dark: dark) : const SizedBox()),
        ],
      ]));
    }
    return Column(children: rows);
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.card, required this.dark});

  final StatCardData card;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return Hoverable(
      onTap: () {},
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        decoration: BoxDecoration(
          color: dark ? Tw.darkCard : Tw.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
          boxShadow: hover ? Tw.shadow : null,
        ),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(card.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: twText(14, weight: FontWeight.w600, color: dark ? Tw.gray400 : Tw.gray600)),
              const SizedBox(height: 4),
              Text(card.value, style: twText(30, lineHeight: 36, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
            ]),
          ),
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(color: dark ? card.darkBg : card.bg, borderRadius: BorderRadius.circular(12)),
            child: Icon(card.icon, size: 26, color: dark ? card.darkFg : card.fg),
          ),
        ]),
      ),
    );
  }
}

/// `border-2 border-dashed` around a rounded box.
class DashedBox extends StatelessWidget {
  const DashedBox({super.key, required this.child, required this.color, this.radius = 16, this.width = 2});

  final Widget child;
  final Color color;
  final double radius;
  final double width;

  @override
  Widget build(BuildContext context) => CustomPaint(
        foregroundPainter: _DashedPainter(color: color, radius: radius, width: width),
        child: child,
      );
}

class _DashedPainter extends CustomPainter {
  const _DashedPainter({required this.color, required this.radius, required this.width});

  final Color color;
  final double radius;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final inset = width / 2;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
          Rect.fromLTWH(inset, inset, size.width - width, size.height - width), Radius.circular(radius)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += width * 5) {
        canvas.drawPath(metric.extractPath(d, d + width * 3), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedPainter old) => old.color != color || old.radius != radius;
}
