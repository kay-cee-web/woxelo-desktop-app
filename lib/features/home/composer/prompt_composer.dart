import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/tw_breakpoints.dart';
import '../builder/builder_modes.dart';
import 'builder_models.dart';
import 'composer_pill_dropdown.dart';

/// builder-launcher/PromptComposer.jsx — the Home page's input box.
///
/// Mode switcher, the input, and the action row beneath it (model or platform
/// pill on the left, mic and send on the right). App Converter takes a URL in
/// a single-line field with a static placeholder; every other mode takes a
/// prompt whose placeholder types itself out.
///
/// Collapsed to a one-liner (input + arrow) until it first takes focus, then
/// stays open for the rest of its life. Stateless about the value: the page
/// owns [controller], the mode and the model.
class PromptComposer extends StatefulWidget {
  const PromptComposer({
    super.key,
    required this.mode,
    required this.activeModeId,
    required this.controller,
    this.onModeChange,
    this.modes = builderModeOrder,
    this.startExpanded = false,
    this.onSubmit,
    this.typedPlaceholder,
    this.model,
    this.onModelChange,
    this.platform,
    this.onPlatformChange,
    this.error,
    this.onFocusChange,
    this.busy = false,
    this.onDictate,
  });

  final BuilderMode mode;
  final String activeModeId;
  final ValueChanged<String>? onModeChange;

  /// Which mode tabs to offer, in order.
  final List<String> modes;

  /// Skip the resting one-liner and render open from the first paint.
  final bool startExpanded;
  final TextEditingController controller;
  final VoidCallback? onSubmit;

  /// Typewriter text for prompt modes; ignored when the mode wants a URL.
  final ValueListenable<String>? typedPlaceholder;
  final String? model;
  final ValueChanged<String>? onModelChange;
  final String? platform;
  final ValueChanged<String>? onPlatformChange;

  /// Validation message shown under the input.
  final String? error;
  final ValueChanged<bool>? onFocusChange;
  final bool busy;

  /// The web's DictateButton renders nothing where no speech engine exists —
  /// the case on desktop. Pass a handler to show the mic.
  final VoidCallback? onDictate;

  @override
  State<PromptComposer> createState() => _PromptComposerState();
}

class _PromptComposerState extends State<PromptComposer> {
  static const _maxRows = 8;
  static const _lineHeight = 24.0;
  static const _anim = Duration(milliseconds: 300);

  late final FocusNode _inputFocus = FocusNode(onKeyEvent: _onKey);
  final _inputKey = GlobalKey();
  final _actionsKey = GlobalKey();

  bool _focusWithin = false;
  bool _hasEverFocused = false;

  bool get _hasText => widget.controller.text.trim().isNotEmpty;
  bool get _expanded => widget.startExpanded || _hasEverFocused || _focusWithin || _hasText;

  @override
  void dispose() {
    _inputFocus.dispose();
    super.dispose();
  }

  void _handleFocus(bool focused) {
    if (focused) {
      setState(() {
        _focusWithin = true;
        _hasEverFocused = true;
      });
      widget.onFocusChange?.call(true);
    } else {
      // Once latched the box never folds, and the parent keeps its own latch.
      final latched = _hasEverFocused;
      setState(() => _focusWithin = false);
      if (!latched) widget.onFocusChange?.call(false);
    }
  }

  /// Enter sends; Shift+Enter falls through to the field's newline.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final enter = event.logicalKey == LogicalKeyboardKey.enter || event.logicalKey == LogicalKeyboardKey.numpadEnter;
    if (!enter || HardwareKeyboard.instance.isShiftPressed) return KeyEventResult.ignored;
    if (event is KeyDownEvent) widget.onSubmit?.call();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final expanded = _expanded;
        return Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onFocusChange: _handleFocus,
          child: AnimatedContainer(
            duration: _anim,
            curve: Curves.easeOut,
            padding: EdgeInsets.all(expanded ? 8 : 6),
            decoration: BoxDecoration(
              color: dark ? AppColors.darkCard : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: dark ? AppColors.darkBorder : AppColors.gray100),
              // shadow-lg shadow-[#1c2c63]/5
              boxShadow: dark
                  ? null
                  : const [
                      BoxShadow(color: Color(0x0D1C2C63), blurRadius: 15, offset: Offset(0, 10), spreadRadius: -3),
                      BoxShadow(color: Color(0x0D1C2C63), blurRadius: 6, offset: Offset(0, 4), spreadRadius: -4),
                    ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Reveal(open: expanded, child: _modeTabs(dark)),
                if (expanded) ...[
                  _input(dark, expanded),
                  if (widget.error != null) _ErrorNote(message: widget.error!),
                  _actions(dark, expanded),
                ] else
                  // At rest the input and the arrow share one line.
                  Row(
                    children: [
                      Expanded(child: _input(dark, expanded)),
                      const SizedBox(width: 8),
                      _actions(dark, expanded),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ── Mode switcher ──────────────────────────────────────────────────────────

  Widget _modeTabs(bool dark) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: dark ? AppColors.gray800 : AppColors.gray100,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Wrap(
          spacing: 2,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final id in widget.modes)
              if (builderModes[id] != null)
                _ModeTab(
                  mode: builderModes[id]!,
                  active: widget.activeModeId == id,
                  disabled: widget.busy,
                  onTap: () => widget.onModeChange?.call(id),
                ),
          ],
        ),
      ),
    );
  }

  // ── Input ──────────────────────────────────────────────────────────────────

  Widget _input(bool dark, bool expanded) {
    final textStyle = TextStyle(
      fontSize: 14,
      height: _lineHeight / 14,
      color: dark ? Colors.white : AppColors.gray900,
    );
    final hintStyle = textStyle.copyWith(color: dark ? AppColors.gray600 : AppColors.gray300);
    final isUrl = widget.mode.isUrl;

    InputDecoration decoration(String hint) => InputDecoration(
          isCollapsed: true,
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          disabledBorder: InputBorder.none,
          contentPadding: EdgeInsets.zero,
          hintText: hint,
          hintStyle: hintStyle,
          hintMaxLines: 1,
        );

    Widget field(String hint) => TextField(
          controller: widget.controller,
          focusNode: _inputFocus,
          enabled: !widget.busy,
          style: textStyle,
          cursorColor: textStyle.color,
          cursorWidth: 1,
          keyboardType: isUrl ? TextInputType.url : TextInputType.multiline,
          minLines: 1,
          maxLines: isUrl ? 1 : _maxRows,
          decoration: decoration(hint),
        );

    final Widget child;
    if (isUrl) {
      child = AnimatedContainer(
        duration: _anim,
        curve: Curves.easeOut,
        height: expanded ? 48 : 32,
        alignment: Alignment.centerLeft,
        child: field(widget.mode.placeholders.isEmpty ? '' : widget.mode.placeholders.first.tr),
      );
    } else {
      final typed = widget.typedPlaceholder;
      child = AnimatedContainer(
        duration: _anim,
        curve: Curves.easeOut,
        constraints: BoxConstraints(
          minHeight: expanded ? 64 : 24,
          maxHeight: _lineHeight * _maxRows + (expanded ? 8 : 0),
        ),
        padding: EdgeInsets.symmetric(vertical: expanded ? 4 : 0),
        // No `alignment`: an Align here would fill the max height.
        child: typed == null
            ? field('|')
            : ValueListenableBuilder<String>(
                valueListenable: typed,
                builder: (context, text, _) => field('$text|'),
              ),
      );
    }

    return KeyedSubtree(
      key: _inputKey,
      child: Opacity(opacity: widget.busy ? 0.5 : 1, child: child),
    );
  }

  // ── Action row ─────────────────────────────────────────────────────────────

  Widget _actions(bool dark, bool expanded) {
    final showModel = expanded && modeSupportsModel(widget.activeModeId);
    final showPlatform = expanded && modeSupportsPlatform(widget.activeModeId);
    // The keyboard hint means nothing on a phone's on-screen keyboard.
    final showHint = expanded && !widget.mode.isUrl && !kTouchUi && !isPhone(context);

    final left = <Widget>[
      if (showModel)
        ComposerPillDropdown(
          options: builderModels,
          value: widget.model,
          onChanged: widget.onModelChange,
          triggerLabel: modelPillLabel.tr,
          semanticLabel: 'Choose AI model'.tr,
          disabled: widget.busy,
        ),
      if (showPlatform)
        ComposerPillDropdown(
          options: builderPlatforms,
          value: widget.platform,
          onChanged: widget.onPlatformChange,
          semanticLabel: 'Choose target platform'.tr,
          disabled: widget.busy,
        ),
      if (showHint) _NewLineHint(dark: dark),
    ];

    final right = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (expanded && widget.onDictate != null) ...[
          _DictateButton(
            onTap: widget.onDictate!,
            disabled: widget.busy,
            label: widget.mode.isUrl ? 'Dictate a website address'.tr : 'Dictate your prompt'.tr,
          ),
          const SizedBox(width: 8),
        ],
        _SendButton(
          expanded: expanded,
          enabled: _hasText,
          busy: widget.busy,
          onTap: widget.onSubmit,
        ),
      ],
    );

    return KeyedSubtree(
      key: _actionsKey,
      child: Row(
        mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          if (expanded)
            Flexible(
              // Narrow windows scroll the pills sideways instead of overflowing.
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < left.length; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      left[i],
                    ],
                  ],
                ),
              ),
            ),
          if (expanded) const SizedBox(width: 8),
          right,
        ],
      ),
    );
  }
}

/// The `grid-rows-[0fr]` → `[1fr]` + opacity reveal of the mode tabs.
class _Reveal extends StatelessWidget {
  const _Reveal({required this.open, required this.child});

  final bool open;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: open ? 1 : 0),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
      child: child,
      builder: (context, t, child) => ClipRect(
        child: Align(
          alignment: Alignment.topLeft,
          heightFactor: t,
          child: Opacity(opacity: t, child: ExcludeSemantics(excluding: t == 0, child: child)),
        ),
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  const _ModeTab({required this.mode, required this.active, required this.disabled, required this.onTap});

  final BuilderMode mode;
  final bool active;
  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    Widget body(bool hover) {
      final Color fg;
      if (active) {
        fg = dark ? Colors.white : AppColors.primary;
      } else if (dark) {
        fg = hover && !disabled ? AppColors.gray200 : AppColors.gray400;
      } else {
        fg = hover && !disabled ? AppColors.gray700 : AppColors.gray500;
      }
      return Opacity(
        opacity: disabled ? 0.5 : 1,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: active ? (dark ? AppColors.gray700 : Colors.white) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            boxShadow: active
                ? const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))]
                : const [],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(mode.tabIcon, size: 14, color: fg),
              const SizedBox(width: 6),
              Text(mode.label.tr, style: TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w600, color: fg)),
            ],
          ),
        ),
      );
    }

    if (disabled) return MouseRegion(cursor: SystemMouseCursors.forbidden, child: body(false));
    return Semantics(button: true, selected: active, child: Hoverable(onTap: onTap, builder: body));
  }
}

class _ErrorNote extends StatelessWidget {
  const _ErrorNote({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final color = context.isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.red500.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(LucideIcons.circleAlert, size: 14, color: color),
            ),
            const SizedBox(width: 6),
            Expanded(child: Text(message, style: TextStyle(fontSize: 12, height: 16 / 12, color: color))),
          ],
        ),
      ),
    );
  }
}

/// "Shift + Enter for a new line" — one sentence, key names in weight only.
class _NewLineHint extends StatelessWidget {
  const _NewLineHint({required this.dark});

  final bool dark;

  @override
  Widget build(BuildContext context) {
    final key = TextStyle(
      fontSize: 10,
      fontWeight: FontWeight.w600,
      color: dark ? AppColors.gray400 : AppColors.gray500,
    );
    final base = TextStyle(fontSize: 11, height: 16 / 11, color: dark ? AppColors.gray500 : AppColors.gray400);
    // One translatable sentence; the key names are drawn in the key style.
    final keys = {'shift': 'Shift'.tr, 'enter': 'Enter'.tr};
    final sentence = '{shift} + {enter} for a new line'.tr;
    final spans = <InlineSpan>[];
    var last = 0;
    for (final m in RegExp(r'\{(shift|enter)\}').allMatches(sentence)) {
      if (m.start > last) spans.add(TextSpan(text: sentence.substring(last, m.start), style: base));
      spans.add(TextSpan(text: keys[m.group(1)], style: key));
      last = m.end;
    }
    if (last < sentence.length) spans.add(TextSpan(text: sentence.substring(last), style: base));
    return Text.rich(TextSpan(children: spans), maxLines: 1, overflow: TextOverflow.ellipsis);
  }
}

class _SendButton extends StatefulWidget {
  const _SendButton({required this.expanded, required this.enabled, required this.busy, this.onTap});

  final bool expanded;
  final bool enabled;
  final bool busy;
  final VoidCallback? onTap;

  @override
  State<_SendButton> createState() => _SendButtonState();
}

class _SendButtonState extends State<_SendButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final enabled = widget.enabled;
    final hover = _hover && enabled;
    final size = widget.expanded ? 28.0 : 32.0;
    final iconSize = widget.expanded ? 16.0 : 18.0;

    final bg = dark
        ? (hover ? AppColors.gray600 : AppColors.gray700)
        : (hover ? AppColors.gray700 : AppColors.gray200);
    final iconColor = dark ? AppColors.gray300 : (hover ? AppColors.gray200 : AppColors.gray600);

    return Semantics(
      button: true,
      enabled: enabled,
      label: 'Send'.tr,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.forbidden,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? widget.onTap : null,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 150),
            opacity: enabled ? 1 : 0.5,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOut,
              width: size,
              height: size,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
              child: widget.busy
                  ? _Spinner(size: iconSize, color: dark ? AppColors.gray300 : AppColors.gray600)
                  : Icon(LucideIcons.arrowUp, size: iconSize, color: iconColor),
            ),
          ),
        ),
      ),
    );
  }
}

class _DictateButton extends StatelessWidget {
  const _DictateButton({required this.onTap, required this.disabled, required this.label});

  final VoidCallback onTap;
  final bool disabled;
  final String label;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    Widget body(bool hover) {
      final h = hover && !disabled;
      return Opacity(
        opacity: disabled ? 0.5 : 1,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: dark ? (h ? AppColors.gray700 : AppColors.gray800) : (h ? AppColors.gray200 : AppColors.gray100),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(LucideIcons.mic, size: 16, color: dark ? AppColors.gray400 : AppColors.gray600),
        ),
      );
    }

    if (disabled) return body(false);
    return Semantics(button: true, label: label, child: Hoverable(onTap: onTap, tooltip: label, builder: body));
  }
}

/// lucide Loader2 with `animate-spin` (1 s per turn).
class _Spinner extends StatefulWidget {
  const _Spinner({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  State<_Spinner> createState() => _SpinnerState();
}

class _SpinnerState extends State<_Spinner> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 1))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RotationTransition(turns: _c, child: Icon(LucideIcons.loaderCircle, size: widget.size, color: widget.color));
}
