import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../projects/widgets/react_project_card.dart' show Tw, twText, SpinIcon, DashedBorderPainter, TwButton;

/// The tailwind.config.js tokens the gallery's markup uses (light-*, dark-*,
/// accent-*), resolved for the current brightness.
class G {
  G._(this.dark);

  factory G.of(BuildContext context) => G._(context.isDark);

  final bool dark;

  static const lightBg = Color(0xFFF3F5F7);
  static const lightText = Color(0xFF5E6E7C);
  static const lightBorder = Color(0xFFE7EAEE);
  static const darkBg = AppColors.darkPage;
  static const darkCard = AppColors.darkCard;
  static const darkBorder = AppColors.darkBorder;
  static const darkText = AppColors.darkText;
  static const darkBold = AppColors.darkBold;
  static const accentPink = Color(0xFFFB7185);
  static const accentGreen = Color(0xFF10B981);
  static const accentBlue = Color(0xFF3B82F6);
  static const primary950 = AppColors.primary700; // 700–950 are all #1d1d67

  /// `bg-light-bg dark:bg-dark-bg`
  Color get bg => dark ? darkBg : lightBg;

  /// `bg-white dark:bg-dark-card`
  Color get card => dark ? darkCard : Colors.white;

  /// `border-light-border dark:border-dark-border`
  Color get border => dark ? darkBorder : lightBorder;

  /// `text-light-text dark:text-dark-text`
  Color get text => dark ? darkText : lightText;

  /// `text-gray-900 dark:text-dark-bold`
  Color get bold => dark ? darkBold : Tw.gray900;

  /// `bg-primary-50 dark:bg-primary-950`
  Color get primaryTint => dark ? primary950 : Tw.primary50;
}

/// `bg-gradient-to-r from-primary-700 to-primary-600`
const kHeaderGradient = LinearGradient(colors: [Tw.primary700, Tw.primary600]);

/// Opens one of the gallery's `fixed inset-0` overlays as its own route:
/// dimmed backdrop, Esc closes, and a local ScaffoldMessenger so toasts show
/// above the overlay rather than behind it.
Future<T?> showGalleryOverlay<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  Color barrierColor = const Color(0x80000000),
  bool dismissOnBarrier = false,
  EdgeInsets padding = const EdgeInsets.all(16),
  double lift = 10,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 120),
    pageBuilder: (context, _, _) => SafeArea(child: _OverlayFrame(
      barrierColor: barrierColor,
      dismissOnBarrier: dismissOnBarrier,
      padding: padding,
      lift: lift,
      child: Builder(builder: builder),
    )),
    transitionBuilder: (context, animation, _, child) => FadeTransition(opacity: animation, child: child),
  );
}

class _OverlayFrame extends StatelessWidget {
  const _OverlayFrame({
    required this.barrierColor,
    required this.dismissOnBarrier,
    required this.padding,
    required this.lift,
    required this.child,
  });

  final Color barrierColor;
  final bool dismissOnBarrier;
  final EdgeInsets padding;
  final double lift;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.of(context).maybePop()},
      child: Focus(
        autofocus: true,
        child: ScaffoldMessenger(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: Stack(children: [
              Positioned.fill(
                child: GestureDetector(
                  onTap: dismissOnBarrier ? () => Navigator.of(context).maybePop() : null,
                  child: ColoredBox(color: barrierColor),
                ),
              ),
              Positioned.fill(
                child: Padding(
                  padding: padding,
                  child: Transform.translate(
                    offset: Offset(0, -lift),
                    child: Center(child: Material(type: MaterialType.transparency, child: child)),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The white-on-gradient header the gallery's modals share.
class GradientHeader extends StatelessWidget {
  const GradientHeader({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.onClose,
    this.iconBox = false,
    this.iconBoxAlpha = .15,
    this.iconSize = 20,
    this.titleSize = 18,
    this.subtitleSize = 12,
    this.subtitleOpacity = .75,
    this.padding = const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
    this.closeSize = 20,
    this.closePadding = 6,
    this.iconBoxPadding = 6,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onClose;
  final bool iconBox;
  final double iconBoxAlpha;
  final double iconSize;
  final double titleSize;
  final double subtitleSize;
  final double subtitleOpacity;
  final EdgeInsets padding;
  final double closeSize;
  final double closePadding;
  final double iconBoxPadding;

  @override
  Widget build(BuildContext context) {
    final g = G.of(context);
    Widget leading = Icon(icon, size: iconSize, color: Colors.white);
    if (iconBox) {
      leading = Container(
        padding: EdgeInsets.all(iconBoxPadding),
        decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: iconBoxAlpha), borderRadius: BorderRadius.circular(8)),
        child: leading,
      );
    }
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: kHeaderGradient,
        border: Border(bottom: BorderSide(color: g.border)),
      ),
      child: Row(children: [
        leading,
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(title,
                style: TextStyle(fontSize: titleSize, fontWeight: FontWeight.w700, color: Colors.white, height: 1)),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(subtitle!,
                  style: twText(subtitleSize,
                      color: Colors.white.withValues(alpha: subtitleOpacity))),
            ],
          ]),
        ),
        CloseButtonX(onTap: onClose, size: closeSize, padding: closePadding),
      ]),
    );
  }
}

/// `p-1.5 hover:bg-white/20 rounded-lg` close X on a gradient header.
class CloseButtonX extends StatelessWidget {
  const CloseButtonX({super.key, required this.onTap, this.size = 20, this.padding = 6, this.color = Colors.white});

  final VoidCallback onTap;
  final double size;
  final double padding;
  final Color color;

  @override
  Widget build(BuildContext context) => Hoverable(
        onTap: onTap,
        tooltip: 'Close'.tr,
        builder: (hover) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: EdgeInsets.all(padding),
          decoration: BoxDecoration(
            color: hover ? Colors.white.withValues(alpha: .2) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(LucideIcons.x, size: size, color: color),
        ),
      );
}

/// `bg-primary-600 hover:bg-primary-700 text-white rounded-lg` button.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    this.icon,
    this.leading,
    required this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
    this.fontSize = 14,
    this.weight = FontWeight.w600,
    this.iconSize = 16,
    this.disabledOpacity = .4,
    this.shadow,
  });

  final String label;
  final IconData? icon;
  final Widget? leading;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final double fontSize;
  final FontWeight weight;
  final double iconSize;
  final double disabledOpacity;
  final List<BoxShadow>? shadow;

  @override
  Widget build(BuildContext context) => TwButton(
        onTap: onTap,
        padding: padding,
        color: Tw.primary600,
        hoverColor: Tw.primary700,
        disabledOpacity: disabledOpacity,
        shadow: shadow,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (leading != null) ...[leading!, const SizedBox(width: 8)],
          if (leading == null && icon != null) ...[
            Icon(icon, size: iconSize, color: Colors.white),
            const SizedBox(width: 8),
          ],
          Text(label, style: twText(fontSize, weight: weight, color: Colors.white)),
        ]),
      );
}

/// `px-4 py-2 border rounded-lg text-sm font-medium text-light-text
/// hover:bg-light-bg` — Cancel / Back.
class OutlineButton extends StatelessWidget {
  const OutlineButton({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final g = G.of(context);
    return TwButton(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      border: g.border,
      hoverColor: g.bg,
      child: Text(label, style: twText(14, weight: FontWeight.w500, color: g.text)),
    );
  }
}

/// The small segmented chips (aspect ratio, preview size).
class ChipToggle extends StatelessWidget {
  const ChipToggle({
    super.key,
    required this.label,
    required this.active,
    required this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
  });

  final String label;
  final bool active;
  final VoidCallback onTap;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final g = G.of(context);
    return Hoverable(
      onTap: onTap,
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: padding,
        decoration: BoxDecoration(
          color: active ? Tw.primary600 : g.card,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: active ? Tw.primary600 : (hover ? Tw.primary400 : g.border)),
        ),
        child: Text(label, style: twText(12, weight: FontWeight.w500, color: active ? Colors.white : g.text)),
      ),
    );
  }
}

/// A network image that reports nothing on failure — the web's plain `<img>`.
class NetImage extends StatelessWidget {
  const NetImage(this.url, {super.key, this.fit = BoxFit.cover, this.width, this.height, this.alignment = Alignment.center});

  final String url;
  final BoxFit fit;
  final double? width;
  final double? height;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    if (url.isEmpty) return SizedBox(width: width, height: height);
    return Image.network(
      url,
      fit: fit,
      width: width,
      height: height,
      alignment: alignment,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => SizedBox(width: width, height: height),
    );
  }
}

/// Natural width/height ratios of images by URL, filled in as they load, so
/// `h-auto` tiles and the masonry columns can size themselves.
class ImageAspects {
  static final _known = <String, double>{};
  static final _pending = <String, List<VoidCallback>>{};

  static double? of(String url) => _known[url];

  /// Calls [onKnown] once the ratio for [url] is available (not if it fails).
  static void resolve(String url, VoidCallback onKnown) {
    if (url.isEmpty || _known.containsKey(url)) return;
    final waiting = _pending[url];
    if (waiting != null) {
      waiting.add(onKnown);
      return;
    }
    _pending[url] = [onKnown];
    final stream = NetworkImage(url).resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener((info, _) {
      final w = info.image.width, h = info.image.height;
      if (w > 0 && h > 0) _known[url] = w / h;
      stream.removeListener(listener);
      for (final cb in _pending.remove(url) ?? const <VoidCallback>[]) {
        cb();
      }
    }, onError: (_, _) {
      stream.removeListener(listener);
      _pending.remove(url);
    });
    stream.addListener(listener);
  }
}

/// Mixin for a State that lays out by image ratios it may still be loading.
mixin AspectAware<T extends StatefulWidget> on State<T> {
  double aspectFor(String url, {double? known, double fallback = 1}) {
    if (known != null) return known;
    final ratio = ImageAspects.of(url);
    if (ratio != null) return ratio;
    ImageAspects.resolve(url, () {
      if (mounted) setState(() {});
    });
    return fallback;
  }
}

/// CSS `columns-N gap-4` with `break-inside-avoid` cards: items flow down the
/// first column, then the next, with the columns balanced to the shortest
/// height that fits — the way the browser balances them.
class MasonryColumns extends StatelessWidget {
  const MasonryColumns({
    super.key,
    required this.count,
    required this.columns,
    required this.heightOf,
    required this.itemBuilder,
    this.gap = 16,
    this.extra = 0,
  });

  final int count;
  final int columns;

  /// Item height for a column width (excluding [extra]).
  final double Function(int index, double columnWidth) heightOf;
  final Widget Function(BuildContext context, int index) itemBuilder;
  final double gap;

  /// Fixed height added to every item (borders).
  final double extra;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final colWidth = (constraints.maxWidth - gap * (columns - 1)) / columns;
      final heights = [for (var i = 0; i < count; i++) heightOf(i, colWidth) + extra];
      final split = balanceColumns(heights, columns, gap);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var c = 0; c < columns; c++) ...[
            if (c > 0) SizedBox(width: gap),
            SizedBox(
              width: colWidth,
              child: Column(children: [
                for (var k = 0; k < split[c].length; k++) ...[
                  if (k > 0) SizedBox(height: gap),
                  itemBuilder(context, split[c][k]),
                ],
              ]),
            ),
          ],
        ],
      );
    });
  }
}

/// Sequential column split minimising the tallest column.
List<List<int>> balanceColumns(List<double> heights, int columns, double gap) {
  final result = List.generate(columns, (_) => <int>[]);
  if (heights.isEmpty) return result;
  bool fits(double limit, [List<List<int>>? out]) {
    var col = 0;
    var used = 0.0;
    for (var i = 0; i < heights.length; i++) {
      final next = used == 0 ? heights[i] : used + gap + heights[i];
      if (used > 0 && next > limit + .5) {
        col++;
        if (col >= columns) return false;
        used = heights[i];
      } else {
        used = next;
      }
      out?[col].add(i);
    }
    return true;
  }

  var lo = heights.reduce(math.max);
  var hi = heights.fold<double>(0, (a, b) => a + b) + gap * heights.length;
  for (var n = 0; n < 40; n++) {
    final mid = (lo + hi) / 2;
    if (fits(mid)) {
      hi = mid;
    } else {
      lo = mid;
    }
  }
  fits(hi, result);
  return result;
}

/// Tailwind's viewport breakpoints for `columns-2 md:columns-3 lg:columns-4`.
int responsiveColumns(BuildContext context, {int base = 2, int? sm, int? md, int? lg}) {
  final w = MediaQuery.sizeOf(context).width;
  if (lg != null && w >= 1024) return lg;
  if (md != null && w >= 768) return md;
  if (sm != null && w >= 640) return sm;
  return base;
}

/// The dashed drop zone border.
class DashedBox extends StatelessWidget {
  const DashedBox({super.key, required this.color, required this.child, this.radius = 16, this.fill});

  final Color color;
  final Color? fill;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
        foregroundPainter: DashedBorderPainter(color: color, radius: radius, strokeWidth: 2, dash: 6, gap: 5),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(radius)),
          child: child,
        ),
      );
}

/// `w-full bg-light-border rounded-full h-2` progress bar.
class ProgressBar extends StatelessWidget {
  const ProgressBar({super.key, required this.percent, required this.track});

  final int percent;
  final Color track;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: Container(
          height: 8,
          color: track,
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: (percent.clamp(0, 100)) / 100,
            child: Container(
                decoration:
                    BoxDecoration(color: Tw.primary600, borderRadius: BorderRadius.circular(999))),
          ),
        ),
      );
}

/// A centred spinner block (`min-h-[400px] flex items-center justify-center`).
class CenteredSpinner extends StatelessWidget {
  const CenteredSpinner({super.key, this.minHeight = 400, this.size = 40, this.label, this.labelColor});

  final double minHeight;
  final double size;
  final String? label;
  final Color? labelColor;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: BoxConstraints(minHeight: minHeight),
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SpinIcon(size: size, color: Tw.primary600),
            if (label != null) ...[
              const SizedBox(height: 16),
              Text(label!, style: twText(16, color: labelColor)),
            ],
          ]),
        ),
      );
}
