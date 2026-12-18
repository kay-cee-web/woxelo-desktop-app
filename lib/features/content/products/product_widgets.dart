import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/popover.dart';
import '../../../core/widgets/tw_breakpoints.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, TwButton;
import '../widgets/content_collection.dart' show Pulse;

/// Pieces both product pages and their modals share: the page header with
/// the pages' own button colours, the stat cards, the Tailwind form controls,
/// the right-hand sheet the modals open in, and the web Toast.

// ── Page header ──────────────────────────────────────────────────────────────

/// The header block of product-management/page.jsx and
/// products-categories/page.jsx. Unlike [ContentPageHeader] the primary pill is
/// `bg-primary-600 hover:bg-primary-700` and each page has its own subtitle
/// and secondary-text shade, so it is drawn here.
class ProductsPageHeader extends StatelessWidget {
  const ProductsPageHeader({
    super.key,
    required this.crumb,
    required this.title,
    required this.subtitle,
    required this.subtitleLight,
    required this.secondaryLabel,
    required this.secondaryText,
    required this.onSecondary,
    required this.primaryLabel,
    required this.onPrimary,
  });

  final String crumb;
  final String title;
  final String subtitle;

  /// text-gray-700 (products) or text-gray-800 (categories).
  final Color subtitleLight;
  final String secondaryLabel;

  /// text-primary-700 (products) or text-primary-600 (categories).
  final Color secondaryText;
  final VoidCallback onSecondary;
  final String primaryLabel;
  final VoidCallback onPrimary;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 48),
      child: PhoneStack(gap: 12, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Breadcrumb(items: [Crumb(crumb)]),
            Text(title,
                style: TextStyle(
                    fontSize: 30, height: 36 / 30, fontWeight: FontWeight.w700, color: dark ? Colors.white : Tw.gray900)),
            const SizedBox(height: 4),
            Text(subtitle,
                style: TextStyle(
                    fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500, color: dark ? Tw.gray400 : subtitleLight)),
          ]),
        ),
        const SizedBox(width: 16),
        Hoverable(
          onTap: onSecondary,
          builder: (hover) {
            final bg = hover
                ? (dark ? Tw.primary700.withValues(alpha: .1) : Tw.primary700)
                : (dark ? Tw.darkCard : Tw.primary50);
            final fg = hover ? Colors.white : (dark ? Tw.primary400 : secondaryText);
            return AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(LucideIcons.list, size: 20, color: fg),
                const SizedBox(width: 8),
                Text(secondaryLabel, style: TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600, color: fg)),
              ]),
            );
          },
        ),
        const SizedBox(width: 12),
        Hoverable(
          onTap: onPrimary,
          builder: (hover) => AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: hover ? Tw.primary700 : Tw.primary600,
              borderRadius: BorderRadius.circular(999),
              boxShadow: Tw.shadowLg,
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(LucideIcons.plus, size: 20, color: Colors.white),
              const SizedBox(width: 8),
              Text(primaryLabel,
                  style: const TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600, color: Colors.white)),
            ]),
          ),
        ),
      ]),
    );
  }
}

// ── Stat cards ───────────────────────────────────────────────────────────────

/// The inline SVG paths the pages draw in their stat tiles (viewBox 24).
abstract final class StatIcons {
  static const box = 'M21 7l-9-5-9 5 9 5 9-5zm-9 7l-9-5v10l9 5 9-5V9l-9 5z';
  static const check = 'M9 16.17L4.83 12l-1.42 1.41L9 19 21 7l-1.41-1.41z';
  static const dollar =
      'M12 1C5.9 1 1 5.9 1 12s4.9 11 11 11 11-4.9 11-11S18.1 1 12 1zm1 17.9V19h-2v-1.1c-1.7-.3-3-1.8-3-3.6h2c0 1 .8 1.8 1.8 1.8h.4c1 0 1.8-.8 1.8-1.8 0-.7-.4-1.3-1-1.6l-2.2-.9c-1.3-.5-2.2-1.8-2.2-3.2 0-1.8 1.3-3.3 3-3.6V5h2v1.1c1.7.3 3 1.8 3 3.6h-2c0-1-.8-1.8-1.8-1.8h-.4c-1 0-1.8.8-1.8 1.8 0 .7.4 1.3 1 1.6l2.2.9c1.3.5 2.2 1.8 2.2 3.2 0 1.8-1.3 3.3-3 3.6z';
  static const person = 'M12 12c2.7 0 5-2.3 5-5s-2.3-5-5-5-5 2.3-5 5 2.3 5 5 5zm0 2c-3.3 0-10 1.7-10 5v3h20v-3c0-3.3-6.7-5-10-5z';
  static const alert =
      'M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2zm1 15h-2v-2h2v2zm0-4h-2V7h2v6z';
  static const lines = 'M4 6h16v2H4zm0 5h16v2H4zm0 5h16v2H4z';
}

/// purple / teal / orange / blue tiles: (light bg, dark bg, light fg, dark fg).
enum StatTone {
  purple(Color(0xFFF3E8FF), Color(0x4D581C87), Color(0xFF9333EA), Color(0xFFC084FC)),
  teal(Color(0xFFCCFBF1), Color(0x4D134E4A), Color(0xFF0D9488), Color(0xFF2DD4BF)),
  orange(Color(0xFFFFEDD5), Color(0x4D7C2D12), Color(0xFFEA580C), Color(0xFFFB923C)),
  blue50(Color(0xFFEFF6FF), Color(0x4D1E3A8A), Color(0xFF2563EB), Color(0xFF60A5FA)),
  blue100(Color(0xFFDBEAFE), Color(0x4D1E3A8A), Color(0xFF2563EB), Color(0xFF60A5FA));

  const StatTone(this.bg, this.darkBg, this.fg, this.darkFg);
  final Color bg;
  final Color darkBg;
  final Color fg;
  final Color darkFg;
}

class StatData {
  const StatData(this.title, this.value, this.path, this.tone);
  final String title;
  final String value;
  final String path;
  final StatTone tone;
}

/// `grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-6`.
class StatsGrid extends StatelessWidget {
  const StatsGrid({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final cols = twColumns(context, md: 2, lg: 4);
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += cols) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 24));
      rows.add(Row(children: [
        for (var c = 0; c < cols; c++) ...[
          if (c > 0) const SizedBox(width: 24),
          Expanded(child: i + c < children.length ? children[i + c] : const SizedBox()),
        ],
      ]));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }
}

BoxDecoration _statBox(bool dark, {bool hover = false}) => BoxDecoration(
      color: dark ? Tw.darkCard : Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
      boxShadow: hover ? Tw.shadow : null,
    );

/// One stat card: `rounded-xl px-6 py-10 hover:shadow cursor-pointer border`.
class StatCard extends StatelessWidget {
  const StatCard({super.key, required this.data, this.roundIcon = false});

  final StatData data;

  /// rounded-full (categories) instead of rounded-xl (products).
  final bool roundIcon;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: () {},
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        decoration: _statBox(dark, hover: hover),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(data.title,
                  style: TextStyle(
                      fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600, color: dark ? Tw.gray400 : Tw.gray600)),
              const SizedBox(height: 4),
              Text(data.value,
                  style: TextStyle(
                      fontSize: 30, height: 36 / 30, fontWeight: FontWeight.w700, color: dark ? Colors.white : Tw.gray900)),
            ]),
          ),
          Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: dark ? data.tone.darkBg : data.tone.bg,
              borderRadius: BorderRadius.circular(roundIcon ? 999 : 12),
            ),
            child: SvgPicture.string(
              '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="${data.path}"/></svg>',
              width: 26,
              height: 26,
              colorFilter: ColorFilter.mode(dark ? data.tone.darkFg : data.tone.fg, BlendMode.srcIn),
            ),
          ),
        ]),
      ),
    );
  }
}

/// StatsShimmer from product-management/page.jsx.
class StatsShimmer extends StatelessWidget {
  const StatsShimmer({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final c = dark ? Tw.gray700 : Tw.gray200;
    Widget bar(double w, double h, [double r = 8]) =>
        Container(width: w, height: h, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(r)));
    return Pulse(
      child: StatsGrid(children: [
        for (var i = 0; i < 4; i++)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
            decoration: _statBox(dark),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  bar(80, 12),
                  const SizedBox(height: 12),
                  bar(48, 32),
                ]),
              ),
              bar(56, 56, 12),
            ]),
          ),
      ]),
    );
  }
}

// ── Form controls ────────────────────────────────────────────────────────────

/// `block text-sm font-semibold text-gray-900 dark:text-white mb-2`, with an
/// optional red asterisk or grey note.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.required = false, this.note, this.bottom = 8});

  final String text;
  final bool required;
  final String? note;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Text.rich(TextSpan(
        style: TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600, color: dark ? Colors.white : Tw.gray900),
        children: [
          TextSpan(text: text),
          if (required) const TextSpan(text: ' *', style: TextStyle(color: Tw.red500)),
          if (note != null) TextSpan(text: ' $note', style: const TextStyle(color: Tw.gray400, fontWeight: FontWeight.w400)),
        ],
      )),
    );
  }
}

/// The input box every field uses: `px-4 py-3 border rounded-lg text-sm
/// focus:ring-2 focus:ring-primary-500`.
BoxDecoration webFieldBox(BuildContext context, {required bool focused, bool hover = false, Color? border, bool hoverPrimary = false}) {
  final dark = context.isDark;
  final base = border ?? (dark ? Tw.darkBorder : Tw.gray300);
  return BoxDecoration(
    color: dark ? Tw.darkBg : Colors.white,
    borderRadius: BorderRadius.circular(8),
    border: Border.all(color: hover && hoverPrimary ? Tw.primary600 : base),
    boxShadow: focused ? const [BoxShadow(color: Tw.primary500, spreadRadius: 2)] : null,
  );
}

class WebInput extends StatefulWidget {
  const WebInput({
    super.key,
    required this.controller,
    this.hint,
    this.rows = 1,
    this.onSubmitted,
    this.onChanged,
    this.fontSize = 14,
    this.hoverPrimary = false,
    this.autofocus = false,
    this.bare = false,
  });

  final TextEditingController controller;
  final String? hint;

  /// 1 for `<input>`, the `rows` attribute for a `<textarea>`.
  final int rows;
  final VoidCallback? onSubmitted;
  final ValueChanged<String>? onChanged;
  final double fontSize;

  /// `hover:border-primary-600`.
  final bool hoverPrimary;
  final bool autofocus;

  /// No border/ring (the description editor draws its own frame).
  final bool bare;

  @override
  State<WebInput> createState() => _WebInputState();
}

class _WebInputState extends State<WebInput> {
  final _focus = FocusNode();
  bool _hover = false;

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
    final lineHeight = widget.fontSize == 14 ? 20.0 : 24.0;
    final field = TextField(
      controller: widget.controller,
      focusNode: _focus,
      autofocus: widget.autofocus,
      minLines: widget.rows,
      maxLines: widget.rows,
      onChanged: widget.onChanged,
      onSubmitted: widget.rows == 1 && widget.onSubmitted != null ? (_) => widget.onSubmitted!() : null,
      textInputAction: widget.rows == 1 ? TextInputAction.done : TextInputAction.newline,
      keyboardType: widget.rows == 1 ? TextInputType.text : TextInputType.multiline,
      cursorColor: dark ? Colors.white : Tw.gray900,
      style: TextStyle(fontSize: widget.fontSize, height: lineHeight / widget.fontSize, color: dark ? Colors.white : Tw.gray900),
      decoration: InputDecoration(
        isCollapsed: true,
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        hintText: widget.hint,
        hintStyle: TextStyle(fontSize: widget.fontSize, height: lineHeight / widget.fontSize, color: Tw.gray400),
      ),
    );
    if (widget.bare) return field;
    return MouseRegion(
      cursor: SystemMouseCursors.text,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        decoration: webFieldBox(context, focused: _focus.hasFocus, hover: _hover, hoverPrimary: widget.hoverPrimary),
        child: field,
      ),
    );
  }
}

class SelectOption {
  const SelectOption(this.value, this.label, {this.disabled = false});
  final String value;
  final String label;
  final bool disabled;
}

/// A `<select>` drawn like the web's: the input box with a chevron, opening a
/// list as wide as the field. Keyboard: Enter/Space opens, arrows move, Esc
/// closes.
class WebSelect extends StatefulWidget {
  const WebSelect({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.hoverPrimary = false,
    this.border,
    this.dense = false,
  });

  final String value;
  final List<SelectOption> options;
  final ValueChanged<String> onChanged;
  final bool hoverPrimary;

  /// The plain `border` class (Tailwind's default gray-200) where the web
  /// gives no colour.
  final Color? border;

  /// `px-3 py-1 text-sm rounded` — the editor toolbar's paragraph select.
  final bool dense;

  @override
  State<WebSelect> createState() => _WebSelectState();
}

class _WebSelectState extends State<WebSelect> {
  final _key = GlobalKey<PopoverState>();
  final _focus = FocusNode();
  double _width = 200;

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

  String get _label {
    for (final o in widget.options) {
      if (o.value == widget.value) return o.label;
    }
    return widget.options.isEmpty ? '' : widget.options.first.label;
  }

  void _step(int delta) {
    final enabled = widget.options.where((o) => !o.disabled).toList();
    if (enabled.isEmpty) return;
    final i = enabled.indexWhere((o) => o.value == widget.value);
    final next = (i + delta).clamp(0, enabled.length - 1);
    widget.onChanged(enabled[next].value);
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return LayoutBuilder(builder: (context, box) {
      if (box.maxWidth.isFinite) _width = box.maxWidth;
      return Popover(
        key: _key,
        offset: const Offset(0, 4),
        anchor: (context, toggle, open) => Focus(
          focusNode: _focus,
          onKeyEvent: (node, event) {
            if (event is! KeyDownEvent) return KeyEventResult.ignored;
            final k = event.logicalKey;
            if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.space) {
              toggle();
              return KeyEventResult.handled;
            }
            if (k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.arrowUp) {
              _step(k == LogicalKeyboardKey.arrowDown ? 1 : -1);
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: Hoverable(
            onTap: () {
              _focus.requestFocus();
              toggle();
            },
            builder: (hover) => AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              padding: widget.dense
                  ? const EdgeInsets.symmetric(horizontal: 12, vertical: 4)
                  : const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: widget.dense
                  ? BoxDecoration(
                      color: dark ? Tw.darkBg : Colors.white,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: dark ? Tw.darkBorder : Tw.gray300),
                    )
                  : webFieldBox(context,
                      focused: open || _focus.hasFocus,
                      hover: hover,
                      hoverPrimary: widget.hoverPrimary,
                      border: widget.border),
              child: Row(mainAxisSize: widget.dense ? MainAxisSize.min : MainAxisSize.max, children: [
                Flexible(
                  fit: widget.dense ? FlexFit.loose : FlexFit.tight,
                  child: Text(_label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 14,
                          height: 20 / 14,
                          color: widget.dense ? (dark ? Tw.gray300 : Tw.gray700) : (dark ? Colors.white : Tw.gray900))),
                ),
                const SizedBox(width: 8),
                Icon(LucideIcons.chevronDown, size: 16, color: dark ? Tw.gray400 : Tw.gray500),
              ]),
            ),
          ),
        ),
        panel: (context, close) => PopoverCard(
          width: widget.dense ? 160 : _width,
          radius: 8,
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 300),
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final o in widget.options)
                  Hoverable(
                    onTap: o.disabled
                        ? null
                        : () {
                            close();
                            widget.onChanged(o.value);
                          },
                    builder: (hover) => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      color: o.value == widget.value && !o.disabled
                          ? (dark ? Tw.primary700.withValues(alpha: .35) : Tw.primary50)
                          : hover && !o.disabled
                              ? (dark ? Tw.darkBg : Tw.gray100)
                              : null,
                      child: Text(o.label,
                          style: TextStyle(
                            fontSize: 14,
                            height: 20 / 14,
                            color: o.disabled
                                ? Tw.gray400
                                : o.value == widget.value
                                    ? (dark ? Colors.white : Tw.primary700)
                                    : (dark ? Tw.gray200 : Tw.gray700),
                            fontWeight: o.value == widget.value && !o.disabled ? FontWeight.w600 : FontWeight.w400,
                          )),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      );
    });
  }
}

/// The "Loading projects..." / "Loading categories..." box.
class LoadingField extends StatelessWidget {
  const LoadingField(this.text, {super.key, this.iconSize = 20});

  final String text;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: dark ? Tw.gray800 : Tw.gray50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Tw.gray200),
      ),
      child: Row(children: [
        SpinIcon(size: iconSize, color: Tw.primary600),
        const SizedBox(width: 8),
        Flexible(
          child: Text(text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, height: 20 / 14, color: Tw.gray500)),
        ),
      ]),
    );
  }
}

/// `<input type="datetime-local">`: shows the value the way Chrome does and
/// picks a date, then a time. [value] is `yyyy-MM-ddTHH:mm`.
class DateTimeField extends StatefulWidget {
  const DateTimeField({super.key, required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  State<DateTimeField> createState() => _DateTimeFieldState();
}

class _DateTimeFieldState extends State<DateTimeField> {
  bool _open = false;

  Future<void> _pick() async {
    final current = DateTime.tryParse(widget.value) ?? DateTime.now();
    setState(() => _open = true);
    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(1970),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) {
      if (mounted) setState(() => _open = false);
      return;
    }
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(current));
    if (!mounted) return;
    setState(() => _open = false);
    final t = time ?? TimeOfDay.fromDateTime(current);
    widget.onChanged(isoMinutesOf(DateTime(date.year, date.month, date.day, t.hour, t.minute)));
  }

  static String isoMinutesOf(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}T${two(d.hour)}:${two(d.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final parsed = DateTime.tryParse(widget.value);
    final text = parsed == null ? 'mm/dd/yyyy, --:-- --' : DateFormat('MM/dd/yyyy, hh:mm a').format(parsed);
    return Hoverable(
      onTap: _pick,
      tooltip: 'Pick date and time'.tr,
      builder: (hover) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: webFieldBox(context, focused: _open),
        child: Row(children: [
          Expanded(
            child: Text(text,
                style: TextStyle(
                    fontSize: 14, height: 20 / 14, color: parsed == null ? Tw.gray400 : (dark ? Colors.white : Tw.gray900))),
          ),
          Icon(LucideIcons.calendar, size: 16, color: dark ? Tw.gray300 : Tw.gray700),
        ]),
      ),
    );
  }
}

// ── Side sheet + Toast ───────────────────────────────────────────────────────

/// The modals' `fixed inset-0 bg-black/50 flex justify-end` overlay holding a
/// full-height `max-w-3xl` panel. [slide] = animate-slideInRight, otherwise
/// animate-scaleIn. The backdrop does not close it (the web has no handler).
Future<T?> showSideSheet<T>(BuildContext context, {required WidgetBuilder builder, bool slide = true}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: false,
    barrierColor: const Color(0x80000000),
    transitionDuration: const Duration(milliseconds: 300),
    pageBuilder: (context, _, _) => SafeArea(child: Builder(builder: builder)),
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(parent: animation, curve: Curves.easeOut);
      return slide
          ? SlideTransition(
              position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(curved),
              child: child,
            )
          : FadeTransition(
              opacity: curved,
              child: ScaleTransition(scale: Tween(begin: .95, end: 1.0).animate(curved), child: child),
            );
    },
  );
}

/// Lays out a sheet: the panel on the right, the toast top-right of the
/// window, Esc wired to [onEscape].
class SideSheetFrame extends StatelessWidget {
  const SideSheetFrame({super.key, required this.child, required this.onEscape, this.toast, this.radius = 0});

  final Widget child;
  final VoidCallback onEscape;
  final Widget? toast;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): onEscape},
      child: FocusScope(
        autofocus: true,
        child: Stack(children: [
          Align(
            alignment: Alignment.centerRight,
            child: LayoutBuilder(builder: (context, box) {
              return Container(
                width: box.maxWidth < 768 ? box.maxWidth : 768,
                height: box.maxHeight,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: dark ? Tw.darkCard : Colors.white,
                  borderRadius: BorderRadius.circular(radius),
                  boxShadow: Tw.shadow2xl,
                ),
                child: Material(type: MaterialType.transparency, child: child),
              );
            }),
          ),
          if (toast != null) Positioned(top: 20, right: 24, child: toast!),
        ]),
      ),
    );
  }
}

/// The modal close button: `p-2 hover:bg-gray-100 rounded-lg` with an X.
class SheetCloseButton extends StatelessWidget {
  const SheetCloseButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return TwButton(
      onTap: onTap,
      tooltip: 'Close'.tr,
      padding: const EdgeInsets.all(8),
      hoverColor: dark ? Tw.darkBg : Tw.gray100,
      child: Icon(LucideIcons.x, size: 20, color: dark ? Tw.gray400 : Tw.gray500),
    );
  }
}

class ToastData {
  const ToastData(this.message, {this.error = false});
  final String message;
  final bool error;
}

/// Toast.jsx: white card with a tinted accent bar, icon, message and close,
/// gone after 3 s (paused while hovered).
class WebToast extends StatefulWidget {
  const WebToast({super.key, required this.data, required this.onClose});

  final ToastData data;
  final VoidCallback onClose;

  @override
  State<WebToast> createState() => _WebToastState();
}

class _WebToastState extends State<WebToast> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(WebToast old) {
    super.didUpdateWidget(old);
    if (old.data != widget.data) _start();
  }

  void _start() {
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 3), widget.onClose);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final error = widget.data.error;
    return MouseRegion(
      onEnter: (_) => _timer?.cancel(),
      onExit: (_) => _start(),
      child: Material(
        type: MaterialType.transparency,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: (dark ? Tw.gray900 : Colors.white).withValues(alpha: .9),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: error
                    ? (dark ? const Color(0x4DEF4444) : const Color(0x80FECACA))
                    : (dark ? const Color(0x4D22C55E) : const Color(0x80BBF7D0)),
              ),
              boxShadow: Tw.shadowSm,
            ),
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                // -left-1 w-3 gradient bar under a white/70 wash.
                Container(
                  width: 8,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: error
                          ? const [Color(0xFFF87171), Color(0xFFF43F5E)]
                          : const [Color(0xFF4ADE80), Color(0xFF10B981)],
                    ),
                  ),
                  foregroundDecoration: const BoxDecoration(color: Color(0xB3FFFFFF)),
                ),
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 20, 20),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(error ? LucideIcons.circleX : LucideIcons.circleCheck,
                          size: 20,
                          color: error
                              ? (dark ? Tw.red400 : Tw.red500)
                              : (dark ? const Color(0xFF4ADE80) : const Color(0xFF22C55E))),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Text(widget.data.message,
                            style: TextStyle(
                                fontSize: 14,
                                height: 20 / 14,
                                letterSpacing: .35,
                                fontWeight: FontWeight.w600,
                                color: dark ? Colors.white : Tw.gray900)),
                      ),
                      const SizedBox(width: 12),
                      Hoverable(
                        onTap: widget.onClose,
                        tooltip: 'Dismiss'.tr,
                        builder: (hover) => AnimatedScale(
                          scale: hover ? 1.1 : 1,
                          duration: const Duration(milliseconds: 200),
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: hover ? (dark ? const Color(0x80374151) : const Color(0x80E5E7EB)) : null,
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
        ),
      ),
    );
  }
}

/// A State that can raise a [WebToast] inside its sheet.
mixin SheetToast<T extends StatefulWidget> on State<T> {
  ToastData? toast;

  void showSheetToast(String message, {bool error = false}) {
    if (mounted) setState(() => toast = ToastData(message, error: error));
  }

  Widget? get toastWidget {
    final current = toast;
    if (current == null) return null;
    // Keyed per toast so a new message restarts the 3 s timer, and an old
    // timer can never clear a newer message.
    return WebToast(
      key: ObjectKey(current),
      data: current,
      onClose: () {
        if (mounted && identical(toast, current)) setState(() => toast = null);
      },
    );
  }
}

/// The modals' rounded-lg footer buttons (`px-4 py-2 font-semibold`, text-base).
class SheetButton extends StatelessWidget {
  const SheetButton({
    super.key,
    required this.label,
    required this.onTap,
    required this.color,
    required this.hoverColor,
    this.disabledColor,
    this.disabledOpacity = .5,
    this.busy = false,
    this.pill = false,
    this.horizontal = 16,
  });

  final String label;
  final VoidCallback? onTap;
  final Color color;
  final Color hoverColor;

  /// A disabled state drawn as a colour (bg-primary-400) instead of opacity.
  final Color? disabledColor;
  final double disabledOpacity;
  final bool busy;
  final bool pill;
  final double horizontal;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final useColor = !enabled && disabledColor != null;
    return TwButton(
      onTap: onTap,
      padding: EdgeInsets.symmetric(horizontal: horizontal, vertical: 8),
      radius: pill ? 999 : 8,
      color: useColor ? disabledColor : color,
      hoverColor: hoverColor,
      disabledOpacity: useColor ? 1 : disabledOpacity,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (busy) ...[const SpinIcon(size: 16, color: Colors.white), const SizedBox(width: 8)],
        Text(label, style: const TextStyle(fontSize: 16, height: 24 / 16, fontWeight: FontWeight.w600, color: Colors.white)),
      ]),
    );
  }
}
