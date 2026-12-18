import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/popover.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, WoxeloDialogBusy, twText;
import 'integrations_catalog.dart';

// ── Colours (tailwind.config.js light-* / dark-* / accent-green) ─────────────

const kLightBg = Color(0xFFF3F5F7);
const kLightText = Color(0xFF5E6E7C);
const kAccentGreen = Color(0xFF10B981);
const kRed100 = Color(0xFFFEE2E2);

/// The page's surface colours, light or dark.
class IntTone {
  IntTone(BuildContext context) : dark = context.isDark;

  final bool dark;

  /// bg-light-bg / dark:bg-dark-bg
  Color get bg => dark ? AppColors.darkPage : kLightBg;

  /// bg-white / dark:bg-dark-card
  Color get card => dark ? AppColors.darkCard : Tw.white;

  /// border-light-border / dark:border-dark-border
  Color get border => dark ? AppColors.darkBorder : AppColors.lightBorder;

  /// text-light-text / dark:text-dark-text
  Color get text => dark ? AppColors.darkText : kLightText;

  /// text-gray-900 / dark:text-dark-bold
  Color get bold => dark ? AppColors.darkBold : Tw.gray900;
}

/// `text-[11px]` etc.: a bare font size inherits the body's 1.5 line height.
TextStyle arbText(double size, {FontWeight? weight, Color? color, bool mono = false}) => TextStyle(
      fontSize: size,
      height: 1.5,
      fontWeight: weight,
      color: color,
      fontFamily: mono ? 'Consolas' : null,
      fontFamilyFallback: mono ? const ['SF Mono', 'Menlo', 'Monaco', 'Courier New', 'monospace'] : null,
    );

// ── IntegrationLogo ──────────────────────────────────────────────────────────

/// The brand mark on a white plate (in dark mode too), or the lucide icon on
/// an 18 (hex, ~9 %) accent tint when there is no logo or it fails to load.
class IntegrationLogo extends StatelessWidget {
  const IntegrationLogo({super.key, required this.svc, this.size = 44, this.radius = 12, this.iconSize = 20});

  final IntegrationService svc;
  final double size;
  final double radius;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final t = IntTone(context);
    Widget fallback() => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: svc.accentColor.withValues(alpha: 0x18 / 255),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: t.border),
          ),
          child: Icon(svc.icon, size: iconSize, color: svc.accentColor),
        );
    if (svc.logo == null) return fallback();
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      // object-contain p-1.5 inside the 1px border.
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Tw.white,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: t.border),
      ),
      child: Image.asset(
        svc.logo!,
        fit: BoxFit.contain,
        semanticLabel: '{name} logo'.trf({'name': svc.title.tr}),
        errorBuilder: (_, _, _) => Center(child: Icon(svc.icon, size: iconSize, color: svc.accentColor)),
      ),
    );
  }
}

// ── Active badge ─────────────────────────────────────────────────────────────

/// `text-[10px] font-semibold text-accent-green bg-accent-green/10 border
/// border-accent-green/20 px-2 py-0.5 rounded-full` with a 9px check.
class ActiveBadge extends StatelessWidget {
  const ActiveBadge({super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: kAccentGreen.withValues(alpha: .1),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: kAccentGreen.withValues(alpha: .2)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(LucideIcons.check, size: 9, color: kAccentGreen),
          const SizedBox(width: 4),
          Text('Active'.tr, style: arbText(10, weight: FontWeight.w600, color: kAccentGreen)),
        ]),
      );
}

// ── Modal close button ───────────────────────────────────────────────────────

/// `p-1.5 rounded-lg border text-light-text hover:bg-light-bg`.
class ModalCloseButton extends StatelessWidget {
  const ModalCloseButton({super.key, required this.onTap, this.iconSize = 16, this.disabled = false, this.dimWhenDisabled = false});

  final VoidCallback onTap;
  final double iconSize;
  final bool disabled;

  /// `disabled:opacity-50` — only the disconnect modal's button has it.
  final bool dimWhenDisabled;

  @override
  Widget build(BuildContext context) {
    final t = IntTone(context);
    return Opacity(
      opacity: disabled && dimWhenDisabled ? .5 : 1,
      child: Hoverable(
        tooltip: 'Close'.tr,
        onTap: disabled ? null : onTap,
        builder: (hover) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: hover ? t.bg : null,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: t.border),
          ),
          child: Icon(LucideIcons.x, size: iconSize, color: t.text),
        ),
      ),
    );
  }
}

/// A `flex-1 px-4 py-2.5 rounded-lg text-sm` modal action.
class ModalButton extends StatelessWidget {
  const ModalButton({
    super.key,
    required this.label,
    required this.onTap,
    this.primary,
    this.primaryHover,
    this.busy = false,
    this.busyLabel,
    this.disabled = false,
    this.disabledOpacity,
  });

  final String label;
  final VoidCallback onTap;

  /// Filled colour; null draws the bordered Cancel button.
  final Color? primary;
  final Color? primaryHover;
  final bool busy;
  final String? busyLabel;
  final bool disabled;
  final double? disabledOpacity;

  @override
  Widget build(BuildContext context) {
    final t = IntTone(context);
    final filled = primary != null;
    return Opacity(
      opacity: disabled && disabledOpacity != null ? disabledOpacity! : 1,
      child: Hoverable(
        onTap: disabled ? null : onTap,
        builder: (hover) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 42,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: filled ? (hover && !disabled ? primaryHover : primary) : (hover ? t.bg : null),
            borderRadius: BorderRadius.circular(8),
            border: filled ? null : Border.all(color: t.border),
          ),
          child: busy
              ? Row(mainAxisSize: MainAxisSize.min, children: [
                  const _Spin(),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(busyLabel ?? label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: twText(14, weight: FontWeight.w600, color: Tw.white)),
                  ),
                ])
              : Text(label,
                  style: twText(14,
                      weight: filled ? FontWeight.w600 : FontWeight.w500, color: filled ? Tw.white : t.text)),
        ),
      ),
    );
  }
}

class _Spin extends StatefulWidget {
  const _Spin();

  @override
  State<_Spin> createState() => _SpinState();
}

class _SpinState extends State<_Spin> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RotationTransition(turns: _c, child: const Icon(LucideIcons.loaderCircle, size: 14, color: Tw.white));
}

// ── Dialog frame ─────────────────────────────────────────────────────────────

/// `fixed inset-0 bg-black/60 backdrop-blur-sm flex items-center
/// justify-center p-4`: backdrop click and Esc close it unless the body has
/// marked itself busy with [WoxeloDialogBusy].
Future<T?> showIntegrationDialog<T>(BuildContext context, {required WidgetBuilder builder}) =>
    showGeneralDialog<T>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 120),
      pageBuilder: (context, _, _) => SafeArea(child: _IntegrationDialogFrame(child: Builder(builder: builder))),
      transitionBuilder: (context, animation, _, child) => FadeTransition(opacity: animation, child: child),
    );

class _IntegrationDialogFrame extends StatefulWidget {
  const _IntegrationDialogFrame({required this.child});

  final Widget child;

  @override
  State<_IntegrationDialogFrame> createState() => _IntegrationDialogFrameState();
}

class _IntegrationDialogFrameState extends State<_IntegrationDialogFrame> {
  final _busy = ValueNotifier(false);
  final _focus = FocusNode(debugLabel: 'integration dialog');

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

  void _dismiss() {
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
          bindings: {const SingleActivator(LogicalKeyboardKey.escape): _dismiss},
          child: Focus(
            focusNode: _focus,
            // Toasts raised from inside the dialog show above its backdrop.
            child: ScaffoldMessenger(
              child: Scaffold(
                backgroundColor: Colors.transparent,
                body: Stack(children: [
                  Positioned.fill(
                    child: GestureDetector(
                      onTap: _dismiss,
                      child: ClipRect(
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                          child: const ColoredBox(color: Color(0x99000000)),
                        ),
                      ),
                    ),
                  ),
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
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

void setIntegrationDialogBusy(BuildContext context, bool busy) => WoxeloDialogBusy.of(context)?.value = busy;

// ── Form controls ────────────────────────────────────────────────────────────

/// The shell every control shares: `w-full px-4 py-2.5 rounded-lg border
/// text-sm bg-light-bg dark:bg-dark-bg`, red-400/red-600 border on error and
/// `focus:ring-2 focus:ring-primary-600/30`.
BoxDecoration _controlDecoration(IntTone t, {required bool error, required bool focused}) => BoxDecoration(
      color: t.bg,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: error ? (t.dark ? Tw.red600 : Tw.red400) : t.border),
      boxShadow: focused ? [BoxShadow(color: Tw.primary600.withValues(alpha: .3), spreadRadius: 2)] : null,
    );

/// A text or password `<input>`; passwords get the eye toggle inside `pr-10`.
class IntegrationInput extends StatefulWidget {
  const IntegrationInput({
    super.key,
    required this.field,
    required this.value,
    required this.onChanged,
    required this.onSubmitted,
    this.error = false,
    this.enabled = true,
    this.autofocus = false,
  });

  final IntegrationField field;
  final String value;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmitted;
  final bool error;
  final bool enabled;
  final bool autofocus;

  @override
  State<IntegrationInput> createState() => _IntegrationInputState();
}

class _IntegrationInputState extends State<IntegrationInput> {
  late final _controller = TextEditingController(text: widget.value);
  final _focus = FocusNode();
  bool _revealed = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void didUpdateWidget(covariant IntegrationInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != _controller.text) _controller.text = widget.value;
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = IntTone(context);
    final f = widget.field;
    final password = f.kind == FieldKind.password;
    return Container(
      decoration: _controlDecoration(t, error: widget.error, focused: _focus.hasFocus),
      child: Stack(alignment: Alignment.centerRight, children: [
        TextField(
          controller: _controller,
          focusNode: _focus,
          enabled: widget.enabled,
          autofocus: widget.autofocus,
          obscureText: password && !_revealed,
          obscuringCharacter: '•',
          enableSuggestions: !password,
          autocorrect: false,
          onChanged: widget.onChanged,
          onSubmitted: (_) => widget.onSubmitted(),
          textInputAction: TextInputAction.done,
          cursorColor: t.bold,
          cursorWidth: 1,
          style: twText(14, color: widget.enabled ? t.bold : t.bold.withValues(alpha: .6)),
          decoration: InputDecoration(
            isDense: true,
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            disabledBorder: InputBorder.none,
            hoverColor: Colors.transparent,
            hintText: f.placeholder.trf(f.placeholderValues),
            hintStyle: twText(14, color: t.text),
            contentPadding: EdgeInsets.fromLTRB(16, 10, password ? 40 : 16, 10),
          ),
        ),
        if (password)
          Positioned(
            right: 12,
            child: Hoverable(
              tooltip: _revealed
                  ? 'Hide {field}'.trf({'field': f.label.tr})
                  : 'Show {field}'.trf({'field': f.label.tr}),
              onTap: () => setState(() => _revealed = !_revealed),
              builder: (hover) => Icon(
                _revealed ? LucideIcons.eyeOff : LucideIcons.eye,
                size: 15,
                color: hover ? (t.dark ? Tw.gray300 : Tw.gray700) : t.text,
              ),
            ),
          ),
      ]),
    );
  }
}

/// The native `<select>`: the placeholder is its first, empty option.
class IntegrationSelect extends StatefulWidget {
  const IntegrationSelect({
    super.key,
    required this.field,
    required this.value,
    required this.onChanged,
    this.error = false,
    this.enabled = true,
  });

  final IntegrationField field;
  final String value;
  final ValueChanged<String> onChanged;
  final bool error;
  final bool enabled;

  @override
  State<IntegrationSelect> createState() => _IntegrationSelectState();
}

class _IntegrationSelectState extends State<IntegrationSelect> {
  double _width = 300;

  @override
  Widget build(BuildContext context) {
    final t = IntTone(context);
    final f = widget.field;
    final options = [FieldOption('', f.placeholder), ...f.options];
    // Labels come from the catalog's /*tr*/ data (model names pass through).
    String label(FieldOption o) => o.value.isEmpty ? o.label.trf(f.placeholderValues) : o.label.tr;
    final current = options.firstWhere((o) => o.value == widget.value, orElse: () => options.first);
    return Popover(
      offset: const Offset(0, 4),
      anchor: (context, toggle, open) => LayoutBuilder(builder: (context, constraints) {
        _width = constraints.maxWidth;
        return Hoverable(
          onTap: widget.enabled ? toggle : null,
          builder: (_) => Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: _controlDecoration(t, error: widget.error, focused: open),
            child: Row(children: [
              Expanded(
                child: Text(label(current),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: twText(14, color: widget.enabled ? t.bold : t.bold.withValues(alpha: .6))),
              ),
              Icon(LucideIcons.chevronDown, size: 16, color: t.text),
            ]),
          ),
        );
      }),
      panel: (context, close) => PopoverCard(
        width: _width,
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
                    onTap: () {
                      close();
                      widget.onChanged(o.value);
                    },
                    builder: (hover) => Container(
                      color: o.value == current.value
                          ? (t.dark ? Tw.gray800 : Tw.gray100)
                          : (hover ? (t.dark ? Tw.gray800 : Tw.gray50) : null),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      child: Text(label(o),
                          style: twText(14, color: o.value.isEmpty ? t.text : (t.dark ? Tw.gray200 : Tw.gray900))),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// `<input type="date">`: shows mm/dd/yyyy, holds `yyyy-MM-dd`.
class IntegrationDateInput extends StatelessWidget {
  const IntegrationDateInput({
    super.key,
    required this.value,
    required this.onChanged,
    this.error = false,
    this.enabled = true,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final bool error;
  final bool enabled;

  Future<void> _pick(BuildContext context) async {
    final initial = DateTime.tryParse(value) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
    );
    if (picked != null) onChanged(DateFormat('yyyy-MM-dd').format(picked));
  }

  @override
  Widget build(BuildContext context) {
    final t = IntTone(context);
    final parsed = DateTime.tryParse(value);
    return Hoverable(
      onTap: enabled ? () => _pick(context) : null,
      builder: (_) => Container(
        height: 42,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: _controlDecoration(t, error: error, focused: false),
        child: Row(children: [
          Expanded(
            child: Text(parsed == null ? 'mm/dd/yyyy' : DateFormat('MM/dd/yyyy').format(parsed),
                style: twText(14, color: parsed == null ? t.text : t.bold)),
          ),
          if (parsed != null && enabled) ...[
            Hoverable(
              tooltip: 'Clear date'.tr,
              onTap: () => onChanged(''),
              builder: (hover) =>
                  Icon(LucideIcons.x, size: 15, color: hover ? (t.dark ? Tw.gray300 : Tw.gray700) : t.text),
            ),
            const SizedBox(width: 8),
          ],
          Icon(LucideIcons.calendar, size: 16, color: t.text),
        ]),
      ),
    );
  }
}
