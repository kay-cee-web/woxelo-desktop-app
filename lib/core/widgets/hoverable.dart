import 'package:flutter/material.dart';

/// A click target that knows when the pointer is over it, for the web app's
/// `hover:` styles. Shows the hand cursor like a web button.
class Hoverable extends StatefulWidget {
  const Hoverable({super.key, required this.builder, this.onTap, this.tooltip});

  final Widget Function(bool hover) builder;
  final VoidCallback? onTap;
  final String? tooltip;

  @override
  State<Hoverable> createState() => _HoverableState();
}

class _HoverableState extends State<Hoverable> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final child = MouseRegion(
      cursor: widget.onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: widget.onTap, child: widget.builder(_hover)),
    );
    return widget.tooltip == null ? child : Tooltip(message: widget.tooltip!, child: child);
  }
}

/// `hover:scale-105` / `hover:scale-110`.
class HoverScale extends StatelessWidget {
  const HoverScale({super.key, required this.child, required this.onTap, this.scale = 1.05, this.tooltip});

  final Widget child;
  final VoidCallback onTap;
  final double scale;
  final String? tooltip;

  @override
  Widget build(BuildContext context) => Hoverable(
        onTap: onTap,
        tooltip: tooltip,
        builder: (hover) => AnimatedScale(
          scale: hover ? scale : 1,
          duration: const Duration(milliseconds: 200),
          child: child,
        ),
      );
}
