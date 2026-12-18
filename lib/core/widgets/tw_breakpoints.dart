import 'package:flutter/widgets.dart';

/// Tailwind's responsive prefixes (`sm:` 640, `md:` 768, `lg:` 1024, `xl:`
/// 1280) test the browser viewport, not the element, so the desktop port
/// tests the window width the same way.
/// PAGE_INSET: `px-4 sm:px-6 lg:px-8`, by window width.
double pageInset(BuildContext context) {
  final w = MediaQuery.sizeOf(context).width;
  return w >= 1024 ? 32 : (w >= 640 ? 24 : 16);
}

/// Below Tailwind's `sm:` (640): a phone held upright.
bool isPhone(BuildContext context) => MediaQuery.sizeOf(context).width < 640;

/// `flex flex-col sm:flex-row`: a Row that stacks into a Column on phones.
///
/// Write [children] as for the Row (Expanded/Flexible and `SizedBox(width:)`
/// gaps included). On a phone the flex wrappers and width-only gaps are
/// dropped, and the children are laid out top to bottom [gap] apart; anything
/// still wider than the screen scrolls sideways rather than overflowing.
class PhoneStack extends StatelessWidget {
  const PhoneStack({
    super.key,
    required this.children,
    this.gap = 16,
    this.crossAxisAlignment = CrossAxisAlignment.center,
    this.mainAxisAlignment = MainAxisAlignment.start,
    this.phoneStretch = false,
  });

  final List<Widget> children;
  final double gap;
  final CrossAxisAlignment crossAxisAlignment;
  final MainAxisAlignment mainAxisAlignment;

  /// Phones: children take the full width (search boxes, full-width buttons).
  final bool phoneStretch;

  @override
  Widget build(BuildContext context) {
    if (!isPhone(context)) {
      return Row(crossAxisAlignment: crossAxisAlignment, mainAxisAlignment: mainAxisAlignment, children: children);
    }
    final items = <Widget>[
      for (final c in children)
        if (!(c is SizedBox && c.height == null && c.child == null) && c is! Spacer)
          c is Flexible
              ? c.child
              // A Wrap breaks onto more lines by itself given the width.
              : (phoneStretch || c is Wrap ? c : SingleChildScrollView(scrollDirection: Axis.horizontal, child: c)),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: phoneStretch ? CrossAxisAlignment.stretch : CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < items.length; i++) ...[if (i > 0) SizedBox(height: gap), items[i]],
      ],
    );
  }
}

int twColumns(BuildContext context, {int base = 1, int? sm, int? md, int? lg, int? xl}) {
  final w = MediaQuery.sizeOf(context).width;
  if (xl != null && w >= 1280) return xl;
  if (lg != null && w >= 1024) return lg;
  if (md != null && w >= 768) return md;
  if (sm != null && w >= 640) return sm;
  return base;
}
