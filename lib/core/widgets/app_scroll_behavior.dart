import 'package:flutter/material.dart';

/// Flutter gives sideways scrollers no scrollbar, so with a plain mouse the end
/// of a tab row or a wide table cannot be reached. Here they always show one
/// when there is more to see, as `overflow-x-auto` does in a browser.
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails details) {
    if (axisDirectionToAxis(details.direction) == Axis.vertical) {
      return super.buildScrollbar(context, child, details);
    }
    return switch (getPlatform(context)) {
      TargetPlatform.linux || TargetPlatform.macOS || TargetPlatform.windows =>
        Scrollbar(controller: details.controller, thumbVisibility: true, child: child),
      _ => child,
    };
  }
}
