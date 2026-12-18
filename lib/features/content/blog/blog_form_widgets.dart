import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/popover.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, WoxeloDialogBusy, twText;

/// Field chrome shared by the blog forms: the `px-4 py-2.5 rounded-xl border
/// border-gray-300 dark:border-dark-border bg-white dark:bg-dark-bg text-sm
/// focus:ring-2 focus:ring-primary-500` inputs, labels, selects and the
/// right-aligned `fixed inset-0 bg-black/50 flex justify-end` modal frame.

// ── Modal frame ──────────────────────────────────────────────────────────────

/// Opens [builder] over a `bg-black/50` backdrop, aligned like the web's
/// `flex items-center justify-end` overlays. The backdrop does not close it
/// (the web's doesn't); Esc does, unless the body marks itself busy through
/// [WoxeloDialogBusy]. Toasts shown from inside land above the backdrop.
Future<T?> showBlogDialog<T>(BuildContext context, {required WidgetBuilder builder, Alignment alignment = Alignment.centerRight}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: false,
    barrierColor: const Color(0x80000000),
    transitionDuration: const Duration(milliseconds: 150),
    pageBuilder: (context, _, _) => SafeArea(child: _BlogDialogFrame(alignment: alignment, child: Builder(builder: builder))),
    transitionBuilder: (context, animation, _, child) => FadeTransition(opacity: animation, child: child),
  );
}

class _BlogDialogFrame extends StatefulWidget {
  const _BlogDialogFrame({required this.alignment, required this.child});

  final Alignment alignment;
  final Widget child;

  @override
  State<_BlogDialogFrame> createState() => _BlogDialogFrameState();
}

class _BlogDialogFrameState extends State<_BlogDialogFrame> {
  final _busy = ValueNotifier(false);
  final _focus = FocusNode(debugLabel: 'blog dialog');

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
                body: Align(alignment: widget.alignment, child: widget.child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tells the frame to ignore Esc while a request runs.
void setDialogBusy(BuildContext context, bool busy) => WoxeloDialogBusy.of(context)?.value = busy;

// ── Labels ───────────────────────────────────────────────────────────────────

/// `block text-sm font-semibold text-gray-700 dark:text-gray-300 mb-1.5`.
class BlogLabel extends StatelessWidget {
  const BlogLabel(this.text, {super.key, this.required = false, this.strong = false, this.bottom = 6});

  final String text;
  final bool required;

  /// `text-gray-900 dark:text-white` (the category page modal).
  final bool strong;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final color = strong ? (dark ? Tw.white : Tw.gray900) : (dark ? Tw.gray300 : Tw.gray700);
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Text.rich(TextSpan(
        style: twText(14, weight: FontWeight.w600, color: color),
        children: [
          TextSpan(text: text),
          if (required) const TextSpan(text: ' *', style: TextStyle(color: Tw.red500)),
        ],
      )),
    );
  }
}

/// `mt-1 text-xs text-gray-400 dark:text-gray-500`.
class BlogHint extends StatelessWidget {
  const BlogHint(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(text, style: twText(12, color: context.isDark ? Tw.gray500 : Tw.gray400)),
      );
}

/// `p-3 rounded-lg bg-red-50 dark:bg-red-900/20 text-red-600 dark:text-red-400 text-sm`.
class BlogErrorBox extends StatelessWidget {
  const BlogErrorBox(this.message, {super.key, this.padding = const EdgeInsets.all(12)});

  final String message;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: dark ? Tw.red900.withValues(alpha: .2) : Tw.red50,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(message, style: twText(14, color: dark ? Tw.red400 : Tw.red600)),
    );
  }
}

// ── Field frame ──────────────────────────────────────────────────────────────

class FieldStyle {
  const FieldStyle({
    this.radius = 12,
    this.vertical = 10,
    this.horizontal = 16,
    this.hoverBorder,
    this.lightBorder = Tw.gray300,
    this.darkBorder = Tw.darkBorder,
    this.ring = Tw.primary500,
  });

  /// rounded-xl px-4 py-2.5 (blog post form).
  static const post = FieldStyle();

  /// rounded-lg px-4 py-3 border hover:border-primary-600 (category page modal).
  static const category = FieldStyle(radius: 8, vertical: 12, hoverBorder: Tw.primary600, lightBorder: Tw.gray300);

  /// The category page's project `<select>`: bare `border` (gray-200) and
  /// `dark:border-gray-500`.
  static const categoryProject =
      FieldStyle(radius: 8, vertical: 12, hoverBorder: Tw.primary600, lightBorder: Tw.gray200, darkBorder: Tw.gray500);

  /// AI panel prompt: px-3 py-2 rounded-lg border-violet-300 focus:ring-violet-400.
  static const ai = FieldStyle(
      radius: 8, vertical: 8, horizontal: 12, lightBorder: Color(0xFFC4B5FD), darkBorder: Color(0xFF6D28D9), ring: Color(0xFFA78BFA));

  final double radius;
  final double vertical;
  final double horizontal;
  final Color? hoverBorder;
  final Color lightBorder;
  final Color darkBorder;
  final Color ring;
}

class _FieldFrame extends StatelessWidget {
  const _FieldFrame({required this.style, required this.focused, required this.hover, required this.child});

  final FieldStyle style;
  final bool focused;
  final bool hover;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final border = hover && style.hoverBorder != null ? style.hoverBorder! : (dark ? style.darkBorder : style.lightBorder);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      padding: EdgeInsets.symmetric(horizontal: style.horizontal, vertical: style.vertical),
      decoration: BoxDecoration(
        color: dark ? Tw.darkBg : Tw.white,
        borderRadius: BorderRadius.circular(style.radius),
        border: Border.all(color: border),
        boxShadow: focused ? [BoxShadow(color: style.ring, spreadRadius: 2)] : null,
      ),
      child: child,
    );
  }
}

/// A text input / textarea in the web's field chrome.
class BlogTextField extends StatefulWidget {
  const BlogTextField({
    super.key,
    required this.controller,
    this.placeholder,
    this.lines = 1,
    this.style = FieldStyle.post,
    this.onChanged,
    this.onSubmitted,
    this.focusNode,
    this.maxLength,
  });

  final TextEditingController controller;
  final String? placeholder;

  /// `rows`; 1 is a single-line input (Enter calls [onSubmitted]).
  final int lines;
  final FieldStyle style;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final int? maxLength;

  @override
  State<BlogTextField> createState() => _BlogTextFieldState();
}

class _BlogTextFieldState extends State<BlogTextField> {
  late final FocusNode _focus = widget.focusNode ?? FocusNode();
  bool _hover = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  void _onFocus() => setState(() {});

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    if (widget.focusNode == null) _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final multi = widget.lines > 1;
    return MouseRegion(
      cursor: SystemMouseCursors.text,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: _focus.requestFocus,
        child: _FieldFrame(
          style: widget.style,
          focused: _focus.hasFocus,
          hover: _hover,
          child: TextField(
            controller: widget.controller,
            focusNode: _focus,
            minLines: widget.lines,
            maxLines: widget.lines,
            maxLength: widget.maxLength,
            keyboardType: multi ? TextInputType.multiline : TextInputType.text,
            textInputAction: multi ? TextInputAction.newline : TextInputAction.done,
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
              counterText: '',
              hintText: widget.placeholder,
              hintStyle: twText(14, color: Tw.gray400),
            ),
          ),
        ),
      ),
    );
  }
}

// ── <select> ─────────────────────────────────────────────────────────────────

class SelectOption {
  const SelectOption(this.value, this.label, {this.disabled = false});

  final String value;
  final String label;
  final bool disabled;
}

/// A native `<select>` in the field chrome; the open list is a dropdown card.
/// Like a browser, an unmatched value shows the first option's label.
class BlogSelect extends StatelessWidget {
  const BlogSelect({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.style = FieldStyle.post,
    this.enabled = true,
  });

  final String value;
  final List<SelectOption> options;
  final ValueChanged<String> onChanged;
  final FieldStyle style;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final selected = options.where((o) => o.value == value).firstOrNull ?? options.firstOrNull;
    return LayoutBuilder(builder: (context, box) {
      return Popover(
        offset: const Offset(0, 4),
        anchor: (context, toggle, open) => Hoverable(
          onTap: enabled ? toggle : null,
          builder: (hover) => _FieldFrame(
            style: style,
            focused: open,
            hover: hover,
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
        panel: (context, close) => PopoverCard(
          width: box.maxWidth,
          radius: 8,
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 280),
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
                              onChanged(o.value);
                            },
                      builder: (hover) => Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        color: o.value == value && !o.disabled
                            ? (dark ? const Color(0x331D1D67) : Tw.primary50)
                            : hover && !o.disabled
                                ? (dark ? Tw.darkBorder : Tw.gray100)
                                : null,
                        child: Row(children: [
                          Expanded(
                            child: Text(o.label,
                                style: twText(14,
                                    weight: o.value == value && !o.disabled ? FontWeight.w600 : null,
                                    color: o.disabled
                                        ? Tw.gray400
                                        : o.value == value
                                            ? (dark ? Tw.primary300 : Tw.primary700)
                                            : (dark ? Tw.gray200 : Tw.gray800))),
                          ),
                          if (o.value == value && !o.disabled)
                            Icon(LucideIcons.check, size: 14, color: dark ? Tw.primary300 : Tw.primary700),
                        ]),
                      ),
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

// ── <input type="datetime-local"> ────────────────────────────────────────────

/// Holds `YYYY-MM-DDTHH:mm` (or '') like the browser control; shows it the
/// way Chrome does (`11/25/2026, 03:30 PM`) and picks with the date then the
/// time picker.
class BlogDateTimeField extends StatelessWidget {
  const BlogDateTimeField({super.key, required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  static DateTime? parse(String v) => v.isEmpty ? null : DateTime.tryParse(v);

  static String format(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}'
      'T${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  Future<void> _pick(BuildContext context) async {
    final current = parse(value) ?? DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date == null || !context.mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(current));
    if (time == null) return;
    onChanged(format(DateTime(date.year, date.month, date.day, time.hour, time.minute)));
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final parsed = parse(value);
    return Hoverable(
      onTap: () => _pick(context),
      builder: (hover) => _FieldFrame(
        style: FieldStyle.post,
        focused: false,
        hover: hover,
        child: Row(children: [
          Expanded(
            child: Text(
              parsed == null ? 'mm/dd/yyyy, --:-- --' : DateFormat('MM/dd/yyyy, hh:mm a').format(parsed),
              style: twText(14, color: dark ? Tw.white : Tw.gray900),
            ),
          ),
          if (parsed != null) ...[
            Hoverable(
              tooltip: 'Clear'.tr,
              onTap: () => onChanged(''),
              builder: (h) => Icon(LucideIcons.x, size: 16, color: h ? (dark ? Tw.gray200 : Tw.gray700) : Tw.gray400),
            ),
            const SizedBox(width: 8),
          ],
          Icon(LucideIcons.calendar, size: 16, color: dark ? Tw.gray300 : Tw.gray700),
        ]),
      ),
    );
  }
}

/// `p-2 rounded-lg text-gray-400 hover:text-gray-600 hover:bg-gray-100` close button.
class BlogCloseButton extends StatelessWidget {
  const BlogCloseButton({super.key, required this.onTap, this.size = 20, this.padding = 8, this.tone = false});

  final VoidCallback? onTap;
  final double size;
  final double padding;

  /// `text-gray-500 dark:text-gray-400` resting colour (category page modal).
  final bool tone;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      tooltip: 'Close'.tr,
      onTap: onTap,
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: EdgeInsets.all(padding),
        decoration: BoxDecoration(
          color: hover ? (dark ? (tone ? Tw.darkBg : Tw.darkBorder) : Tw.gray100) : null,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(LucideIcons.x,
            size: size,
            color: tone
                ? (dark ? Tw.gray400 : Tw.gray500)
                : hover
                    ? (dark ? Tw.gray200 : Tw.gray600)
                    : Tw.gray400),
      ),
    );
  }
}
