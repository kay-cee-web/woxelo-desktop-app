import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/widgets/hoverable.dart';
import '../projects/widgets/react_project_card.dart' show Tw, twText;
import 'ai_message_text.dart';

/// chat/CollapsibleMessage.jsx: a chat message body (through [AiMessageText])
/// that clamps long content behind "See more / See less". The toggle appears
/// only when the content is actually taller than the clamp (plus 8px), so a
/// short message never shows a pointless "See more".
///
/// Render it inside the message bubble. [isUser] picks the light-on-dark text
/// tone, the white toggle and a 160px clamp (260 for AI replies).
///
/// [style] is the web's `className` (default `text-sm`); [toggleColor] /
/// [toggleHoverColor] its `toggleClassName`.
class CollapsibleMessage extends StatefulWidget {
  const CollapsibleMessage({
    super.key,
    required this.text,
    this.isUser = false,
    this.tone,
    this.style,
    this.toggleColor,
    this.toggleHoverColor,
    this.collapsedHeight,
    this.linkButtons = false,
    this.onLinkTap,
    this.autopilotId,
    this.selectable = true,
  });

  final String text;
  final bool isUser;
  final MessageTone? tone;
  final TextStyle? style;
  final Color? toggleColor;
  final Color? toggleHoverColor;
  final double? collapsedHeight;

  /// Passed through to [AiMessageText].
  final bool linkButtons;
  final ValueChanged<String>? onLinkTap;
  final Object? autopilotId;
  final bool selectable;

  @override
  State<CollapsibleMessage> createState() => _CollapsibleMessageState();
}

class _CollapsibleMessageState extends State<CollapsibleMessage> {
  bool _expanded = false;
  bool _overflowing = false;

  void _onOverflow(bool overflowing) {
    if (!mounted || overflowing == _overflowing) return;
    setState(() => _overflowing = overflowing);
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = widget.collapsedHeight ?? (widget.isUser ? 160 : 260);
    final tone = widget.tone ?? (widget.isUser ? MessageTone.dark : MessageTone.light);
    final toggle = widget.toggleColor ?? (widget.isUser ? Colors.white.withValues(alpha: .8) : Tw.primary600);
    final toggleHover = widget.toggleHoverColor ?? (widget.isUser ? Colors.white : Tw.primary700);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ClampBox(
          maxHeight: maxHeight,
          clamp: !_expanded,
          onOverflow: _onOverflow,
          child: AiMessageText(
            text: widget.text,
            tone: tone,
            style: widget.style,
            linkButtons: widget.linkButtons,
            onLinkTap: widget.onLinkTap,
            autopilotId: widget.autopilotId,
            selectable: widget.selectable,
          ),
        ),
        if (_overflowing)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Hoverable(
              onTap: () => setState(() => _expanded = !_expanded),
              builder: (hover) {
                final c = hover ? toggleHover : toggle;
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(_expanded ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 14, color: c),
                    const SizedBox(width: 4),
                    Text(_expanded ? 'See less'.tr : 'See more'.tr, style: twText(12, weight: FontWeight.w500, color: c)),
                  ],
                );
              },
            ),
          ),
      ],
    );
  }
}

/// Lays its child out at full height, reports whether that is more than
/// [maxHeight] + 8 (the web's `scrollHeight > maxHeight + 8`), and when it is
/// and [clamp] is on, shows only the top [maxHeight] pixels.
class _ClampBox extends SingleChildRenderObjectWidget {
  const _ClampBox({required this.maxHeight, required this.clamp, required this.onOverflow, required super.child});

  final double maxHeight;
  final bool clamp;
  final ValueChanged<bool> onOverflow;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderClampBox(maxHeight, clamp, onOverflow);

  @override
  void updateRenderObject(BuildContext context, _RenderClampBox renderObject) {
    renderObject
      ..maxHeight = maxHeight
      ..clamp = clamp
      ..onOverflow = onOverflow;
  }
}

class _RenderClampBox extends RenderProxyBox {
  _RenderClampBox(this._maxHeight, this._clamp, this.onOverflow);

  ValueChanged<bool> onOverflow;
  bool? _reported;
  bool _clipped = false;

  double _maxHeight;
  set maxHeight(double v) {
    if (v == _maxHeight) return;
    _maxHeight = v;
    markNeedsLayout();
  }

  bool _clamp;
  set clamp(bool v) {
    if (v == _clamp) return;
    _clamp = v;
    markNeedsLayout();
  }

  final _clipLayer = LayerHandle<ClipRectLayer>();

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(constraints.copyWith(minHeight: 0, maxHeight: double.infinity), parentUsesSize: true);
    final full = child.size.height;
    final overflowing = full > _maxHeight + 8;
    _clipped = overflowing && _clamp;
    size = constraints.constrain(Size(child.size.width, _clipped ? _maxHeight : full));
    if (_reported != overflowing) {
      _reported = overflowing;
      WidgetsBinding.instance.addPostFrameCallback((_) => onOverflow(overflowing));
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    if (!_clipped) {
      _clipLayer.layer = null;
      context.paintChild(child!, offset);
      return;
    }
    _clipLayer.layer = context.pushClipRect(
      needsCompositing,
      offset,
      Offset.zero & size,
      (context, offset) => context.paintChild(child!, offset),
      oldLayer: _clipLayer.layer,
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (_clipped && !(Offset.zero & size).contains(position)) return false;
    return super.hitTestChildren(result, position: position);
  }

  @override
  Rect? describeApproximatePaintClip(RenderObject child) => _clipped ? Offset.zero & size : null;

  @override
  void dispose() {
    _clipLayer.layer = null;
    super.dispose();
  }
}
