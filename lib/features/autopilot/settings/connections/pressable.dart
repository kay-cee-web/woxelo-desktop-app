import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A `<button>` for the connection rows: hover and keyboard focus (the web's
/// `group-hover` / `group-focus`), Enter/Space to press, a semantic label
/// (the web's `aria-label`), and `disabled:cursor-wait` while busy.
///
/// [onTap] null is a disabled button; [busy] picks the wait cursor for it.
class SettingsPressable extends StatefulWidget {
  const SettingsPressable({
    super.key,
    required this.builder,
    this.onTap,
    this.semanticLabel,
    this.busy = false,
  });

  final Widget Function(bool hover, bool focus) builder;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final bool busy;

  @override
  State<SettingsPressable> createState() => _SettingsPressableState();
}

class _SettingsPressableState extends State<SettingsPressable> {
  bool _hover = false;
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.semanticLabel,
      excludeSemantics: widget.semanticLabel != null,
      child: FocusableActionDetector(
        enabled: enabled,
        mouseCursor: enabled
            ? SystemMouseCursors.click
            : (widget.busy ? SystemMouseCursors.wait : SystemMouseCursors.basic),
        // Hover is tracked by the MouseRegion below (this one's hover
        // highlight follows the focus highlight mode, which a click flips).
        onShowFocusHighlight: (v) => setState(() => _focus = v),
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
            widget.onTap?.call();
            return null;
          }),
        },
        child: MouseRegion(
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: widget.builder(enabled && _hover, enabled && _focus),
          ),
        ),
      ),
    );
  }
}
