import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/popover.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, twText;

/// ui/HoverFlyout.jsx: a card that opens beside a sidebar row.
///
/// Hovering the row opens it after 90 ms; leaving the row and the card
/// closes it 180 ms later. Clicking the row pins it (clicking again closes):
/// once pinned, only the panel's ✕, Escape, a click outside, or another
/// panel being pinned closes it. Only one flyout is pinned at a time, and
/// while one is, hovering other rows opens nothing.
///
/// The card is centred on the row, then pulled back inside the window; a
/// card taller than the window is pinned to the top and scrolls itself.
class HoverFlyout extends StatefulWidget {
  const HoverFlyout({
    super.key,
    required this.builder,
    required this.panel,
    required this.width,
    this.label,
  });

  /// The row. `open` styles it as active while the card shows.
  final Widget Function(BuildContext context, bool open) builder;

  /// The card's content; `close` and `pin` are the web's panel props.
  final Widget Function(BuildContext context, VoidCallback close, VoidCallback pin) panel;

  /// The card's width given the window width (e.g. min(980, window - 300)).
  final double Function(double windowWidth) width;
  final String? label;

  @override
  State<HoverFlyout> createState() => HoverFlyoutState();
}

class HoverFlyoutState extends State<HoverFlyout> {
  static const openDelay = Duration(milliseconds: 90);
  static const closeDelay = Duration(milliseconds: 180);
  static const _gap = 12.0;
  static const _edge = 12.0;

  /// pinnedCloses: the close of whichever flyout is pinned.
  static final Set<VoidCallback> _pinned = {};

  final _overlay = OverlayPortalController();
  final _tapGroup = Object();
  Timer? _openTimer;
  Timer? _closeTimer;
  bool _open = false;
  bool _isPinned = false;

  bool get isOpen => _open;
  bool get isPinned => _isPinned;

  @override
  void dispose() {
    _clearTimers();
    _pinned.remove(close);
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  void _clearTimers() {
    _openTimer?.cancel();
    _closeTimer?.cancel();
    _openTimer = null;
    _closeTimer = null;
  }

  void _show() {
    if (_open) return;
    _overlay.show();
    HardwareKeyboard.instance.addHandler(_onKey);
    setState(() => _open = true);
  }

  void close() {
    _clearTimers();
    _pinned.remove(close);
    HardwareKeyboard.instance.removeHandler(_onKey);
    if (!mounted) return;
    if (_overlay.isShowing) _overlay.hide();
    if (_open || _isPinned) {
      setState(() {
        _open = false;
        _isPinned = false;
      });
    }
  }

  /// Pins it open (from the row's click, the panel, or elsewhere in the app).
  void pin() {
    if (_isPinned) return;
    // Anyone already pinned loses the slot to this one.
    for (final other in [..._pinned]) {
      if (other != close) other();
    }
    _pinned.add(close);
    setState(() => _isPinned = true);
  }

  /// openOn: opened from somewhere else (a chat's channel chip) — pinned,
  /// because the pointer did not ask for it and must not take it away.
  void pinOpen() {
    _clearTimers();
    pin();
    _show();
  }

  bool _onKey(KeyEvent event) {
    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape && _open) {
      close();
      return true;
    }
    return false;
  }

  void _scheduleOpen() {
    if (_open || _pinned.isNotEmpty) return;
    _closeTimer?.cancel();
    _openTimer ??= Timer(openDelay, () {
      _openTimer = null;
      if (mounted) _show();
    });
  }

  void _scheduleClose() {
    if (_isPinned) return;
    _openTimer?.cancel();
    _openTimer = null;
    _closeTimer?.cancel();
    _closeTimer = Timer(closeDelay, close);
  }

  void _onRowTap() {
    if (_isPinned) {
      close();
      return;
    }
    pinOpen();
  }

  @override
  Widget build(BuildContext context) {
    return OverlayPortal(
      controller: _overlay,
      overlayChildBuilder: _card,
      child: TapRegion(
        groupId: _tapGroup,
        onTapOutside: (_) {
          // A dialog the panel opened (an invite form) sits above this page's
          // route; clicks in it are not "outside" the panel.
          if (ModalRoute.of(context)?.isCurrent == false) return;
          if (_isPinned) close();
        },
        child: MouseRegion(
          onEnter: (_) => _scheduleOpen(),
          onExit: (_) => _scheduleClose(),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _onRowTap,
            child: Semantics(
              button: true,
              expanded: _open,
              label: widget.label,
              child: widget.builder(context, _open),
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(BuildContext overlayContext) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return const SizedBox.shrink();
    final overlayBox = Overlay.of(context).context.findRenderObject() as RenderBox;
    final rowTopLeft = box.localToGlobal(Offset.zero, ancestor: overlayBox);
    final row = rowTopLeft & box.size;
    final window = overlayBox.size;
    final width = widget.width(window.width);
    final dark = context.isDark;
    final border = dark ? AppColors.darkBorder : Tw.gray200;
    final surface = dark ? AppColors.darkCard : Tw.white;

    return Positioned.fill(
      child: CustomMultiChildLayout(
        delegate: _FlyoutLayout(row: row, gap: _gap, edge: _edge),
        children: [
          LayoutId(
            id: _Slot.card,
            child: TapRegion(
              groupId: _tapGroup,
              child: MouseRegion(
                onEnter: (_) => _closeTimer?.cancel(),
                onExit: (_) => _scheduleClose(),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: width, minWidth: width, maxHeight: window.height - _edge * 2),
                  // shadow-xl outside the clip, so the rounded card keeps it.
                  child: DecoratedBox(
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), boxShadow: Tw.shadowXl),
                    child: Material(
                      color: surface,
                      clipBehavior: Clip.antiAlias,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(color: border),
                      ),
                      // Menus opened inside the panel count as inside it and pin it.
                      child: PopoverHost(
                        tapGroup: _tapGroup,
                        onPopoverOpen: pin,
                        child: widget.panel(overlayContext, close, pin),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          LayoutId(
            id: _Slot.arrow,
            child: IgnorePointer(
              child: Transform.rotate(
                angle: .785398, // 45°
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: surface,
                    border: Border(left: BorderSide(color: border), bottom: BorderSide(color: border)),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum _Slot { card, arrow }

/// Centres the card on the row, clamped to the window, with the arrow
/// pointing at the row (kept 18px from the card's corners).
class _FlyoutLayout extends MultiChildLayoutDelegate {
  _FlyoutLayout({required this.row, required this.gap, required this.edge});

  final Rect row;
  final double gap;
  final double edge;

  @override
  void performLayout(Size size) {
    final card = layoutChild(_Slot.card, BoxConstraints.loose(size));
    final centerY = row.center.dy;
    var top = centerY - card.height / 2;
    final lowest = size.height - card.height - edge;
    top = lowest < edge ? edge : top.clamp(edge, lowest);
    final left = row.right + gap;
    positionChild(_Slot.card, Offset(left, top));
    layoutChild(_Slot.arrow, BoxConstraints.tight(const Size(12, 12)));
    final arrowCenter = (centerY - top).clamp(18.0, (card.height - 18).clamp(18.0, double.infinity));
    // Half the rotated square pokes out of the card's left edge.
    positionChild(_Slot.arrow, Offset(left - 6, top + arrowCenter - 6));
  }

  @override
  bool shouldRelayout(_FlyoutLayout old) => old.row != row;
}

/// FlyoutPanel.jsx: a pinned title (and subtitle) with a ✕, over a body
/// that scrolls on its own.
class FlyoutPanel extends StatelessWidget {
  const FlyoutPanel({super.key, required this.title, required this.child, this.subtitle, this.onClose, this.trailing});

  final String title;
  final String? subtitle;
  final VoidCallback? onClose;
  final Widget child;

  /// Extra header content before the ✕ (not on the web's FlyoutPanel).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray200)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  style: twText(18, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)
                      .copyWith(letterSpacing: -.45)),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle!, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
              ],
            ]),
          ),
          ?trailing,
          if (onClose != null)
            Transform.translate(
              offset: const Offset(6, -4),
              child: Hoverable(
                tooltip: 'Close {title}'.trf({'title': title}),
                onTap: onClose,
                builder: (h) => Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: h ? (dark ? AppColors.darkPage : Tw.gray100) : null,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(LucideIcons.x, size: 16, color: h ? (dark ? Tw.gray200 : Tw.gray600) : Tw.gray400),
                ),
              ),
            ),
        ]),
      ),
      Flexible(
        child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(24, 20, 24, 20), child: child),
      ),
    ]);
  }
}
