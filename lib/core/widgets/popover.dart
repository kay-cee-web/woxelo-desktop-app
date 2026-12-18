import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A surface that opens popovers inside itself and closes on outside taps —
/// the Autopilot settings flyout. Popovers under it join its tap group, so a
/// click in their menu is not "outside" it, and [onPopoverOpen] lets it pin
/// itself so a hover-opened surface stays up while a menu is in use.
class PopoverHost extends InheritedWidget {
  const PopoverHost({super.key, required this.tapGroup, this.onPopoverOpen, required super.child});

  final Object tapGroup;
  final VoidCallback? onPopoverOpen;

  static PopoverHost? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<PopoverHost>();

  @override
  bool updateShouldNotify(PopoverHost old) => old.tapGroup != tapGroup || old.onPopoverOpen != onPopoverOpen;
}

/// A panel anchored to a trigger, closed by clicking anywhere else or Esc —
/// the desktop equivalent of the web app's `absolute` dropdowns with their
/// click-outside handlers.
class Popover extends StatefulWidget {
  const Popover({
    super.key,
    required this.anchor,
    required this.panel,
    this.targetAnchor = Alignment.bottomLeft,
    this.followerAnchor = Alignment.topLeft,
    this.offset = const Offset(0, 8),
    this.onOpenChanged,
  });

  /// The trigger. Call `toggle` to open/close.
  final Widget Function(BuildContext context, VoidCallback toggle, bool open) anchor;

  /// The panel. Call `close` to dismiss it from inside.
  final Widget Function(BuildContext context, VoidCallback close) panel;

  final Alignment targetAnchor;
  final Alignment followerAnchor;
  final Offset offset;
  final ValueChanged<bool>? onOpenChanged;

  @override
  State<Popover> createState() => PopoverState();
}

class PopoverState extends State<Popover> {
  final _controller = OverlayPortalController();
  final _link = LayerLink();
  final _group = Object();

  bool get isOpen => _controller.isShowing;

  void open() {
    if (_controller.isShowing) return;
    setState(_controller.show);
    PopoverHost.maybeOf(context)?.onPopoverOpen?.call();
    widget.onOpenChanged?.call(true);
  }

  void close() {
    if (!_controller.isShowing) return;
    setState(_controller.hide);
    widget.onOpenChanged?.call(false);
  }

  void toggle() => isOpen ? close() : open();

  /// Phones: the panel is kept inside the screen (8 px gutters) instead of
  /// hanging off the anchor, so a 480 px dropdown never runs off the right edge.
  Widget _onScreen(BuildContext overlayContext, Widget panel) {
    final screen = MediaQuery.of(overlayContext);
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return const SizedBox.shrink();
    final rect = box.localToGlobal(Offset.zero) & box.size;
    const gutter = 8.0;
    final above = widget.followerAnchor.y > 0;
    final top = above ? screen.padding.top + gutter : rect.bottom + widget.offset.dy.abs();
    final bottom = above
        ? screen.size.height - rect.top + widget.offset.dy.abs()
        : screen.padding.bottom + gutter + screen.viewInsets.bottom;
    return Stack(children: [
      Positioned(
        left: gutter,
        right: gutter,
        top: top,
        bottom: bottom,
        child: Align(
          alignment: Alignment(widget.followerAnchor.x, above ? 1 : -1),
          // A panel taller than the room left (a short phone) scrolls.
          child: SingleChildScrollView(child: panel),
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final host = PopoverHost.maybeOf(context);
    Widget panel(BuildContext context) => PopScope(
          // Android back closes the open panel instead of leaving the page.
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) close();
          },
          child: TapRegion(
          // Inside a host, a tap on this panel is a tap inside the host too.
          groupId: host?.tapGroup,
          child: TapRegion(
            groupId: _group,
            onTapOutside: (_) => close(),
            child: CallbackShortcuts(
              bindings: {const SingleActivator(LogicalKeyboardKey.escape): close},
              child: Focus(autofocus: true, child: widget.panel(context, close)),
            ),
          ),
          ),
        );
    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _controller,
        overlayChildBuilder: (context) => MediaQuery.sizeOf(context).width < 640
            ? _onScreen(context, panel(context))
            : CompositedTransformFollower(
                link: _link,
                targetAnchor: widget.targetAnchor,
                followerAnchor: widget.followerAnchor,
                offset: widget.offset,
                child: Align(alignment: widget.followerAnchor, child: panel(context)),
              ),
        child: TapRegion(groupId: _group, child: widget.anchor(context, toggle, isOpen)),
      ),
    );
  }
}

/// White card with border and shadow-lg, the shell every web dropdown uses.
class PopoverCard extends StatelessWidget {
  const PopoverCard({super.key, required this.child, this.width, this.radius = 12, this.padding});

  final Widget child;
  final double? width;
  final double radius;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: width,
      padding: padding,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1B232D) : Colors.white,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: dark ? const Color(0xFF263240) : const Color(0xFFE5E7EB)),
        boxShadow: const [
          BoxShadow(color: Color(0x1A000000), blurRadius: 15, offset: Offset(0, 10), spreadRadius: -3),
          BoxShadow(color: Color(0x0D000000), blurRadius: 6, offset: Offset(0, 4), spreadRadius: -4),
        ],
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}
