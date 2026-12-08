import 'package:flutter/widgets.dart';

/// Tailwind's responsive prefixes (`sm:` 640, `md:` 768, `lg:` 1024, `xl:`
/// 1280) test the browser viewport, not the element, so the desktop port
/// tests the window width the same way.
int twColumns(BuildContext context, {int base = 1, int? sm, int? md, int? lg, int? xl}) {
  final w = MediaQuery.sizeOf(context).width;
  if (xl != null && w >= 1280) return xl;
  if (lg != null && w >= 1024) return lg;
  if (md != null && w >= 768) return md;
  if (sm != null && w >= 640) return sm;
  return base;
}
