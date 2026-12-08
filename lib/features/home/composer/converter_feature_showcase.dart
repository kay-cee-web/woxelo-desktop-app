import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';

/// builder-launcher/ConverterFeatureShowcase.jsx — what an App Converter build
/// ships with: a trust row, then six cards that pop a detail panel beside them
/// on hover. Grid steps 2 → 3 → 6 at the sm/lg breakpoints; the panel is lg-only.
@immutable
class ConverterFeature {
  const ConverterFeature({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.colorEnd,
    required this.tag,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final Color colorEnd;
  final String tag;
  final String description;
}

const converterFeatures = <ConverterFeature>[
  ConverterFeature(
    icon: LucideIcons.bell,
    title: /*tr*/ 'Push Notifications',
    subtitle: 'Firebase FCM',
    color: Color(0xFFF59E0B),
    colorEnd: Color(0xFFF97316),
    tag: /*tr*/ 'Engagement',
    description:
        /*tr*/ 'Keep users engaged with real-time push notifications via Firebase Cloud Messaging. Send targeted messages, offers, and alerts directly to devices — even when your app is closed. Segment audiences by behavior or location for optimal delivery.',
  ),
  ConverterFeature(
    icon: LucideIcons.dollarSign,
    title: /*tr*/ 'AdMob Ads',
    subtitle: 'Google AdMob',
    color: Color(0xFFEF4444),
    colorEnd: Color(0xFFEC4899),
    tag: /*tr*/ 'Monetization',
    description:
        /*tr*/ 'Monetize with Google AdMob — banners, interstitials, rewarded videos, and native ads. Smart optimization shows highest-paying ads automatically. Track impressions, CTR, eCPM, and revenue in real time.',
  ),
  ConverterFeature(
    icon: LucideIcons.fingerprint,
    title: /*tr*/ 'Biometric Auth',
    subtitle: 'Touch & Face ID',
    color: Color(0xFF8B5CF6),
    colorEnd: Color(0xFF6366F1),
    tag: /*tr*/ 'Security',
    description:
        /*tr*/ 'Fingerprint (Touch ID), facial recognition (Face ID), and iris scanning built in. Bank-level device encryption — users authenticate in under 1 second. Perfect for finance, healthcare, or any sensitive data app.',
  ),
  ConverterFeature(
    icon: LucideIcons.panelLeft,
    title: /*tr*/ 'Drawer Menu',
    subtitle: /*tr*/ 'Navigation',
    color: Color(0xFF10B981),
    colorEnd: Color(0xFF059669),
    tag: 'UX',
    description:
        /*tr*/ 'A sleek slide-out drawer with unlimited nested categories, custom icons, profile sections, and notification badges. Users navigate your full content library without cluttering the main UI. Supports swipe gestures.',
  ),
  ConverterFeature(
    icon: LucideIcons.link2,
    title: /*tr*/ 'Deep Links',
    subtitle: /*tr*/ 'Universal Links',
    color: Color(0xFFF97316),
    colorEnd: Color(0xFFDC2626),
    tag: /*tr*/ 'Marketing',
    description:
        /*tr*/ 'Open specific in-app content directly from emails, SMS, social media, or QR codes. Deferred deep linking remembers the destination even before install. Track attribution and improve campaign conversion by up to 2×.',
  ),
  ConverterFeature(
    icon: LucideIcons.layers,
    title: /*tr*/ 'Splash Screen',
    subtitle: /*tr*/ 'Custom Branding',
    color: Color(0xFFEAB308),
    colorEnd: Color(0xFFD97706),
    tag: /*tr*/ 'Branding',
    description:
        /*tr*/ "Your brand's first impression — logo, colors, animations, and tagline on launch. Masks loading time, prevents raw content flash, and reinforces identity every time the app opens. Supports seasonal and event-specific variants.",
  ),
];

const _trustPoints = [/*tr*/ 'No code required', /*tr*/ 'Android & iOS', /*tr*/ 'Launch in minutes'];

/// Columns in the widest layout — also what the panel's flip rule assumes.
const _wideColumns = 6;

const _checkSvg =
    '<svg viewBox="0 0 24 24" fill="none"><path d="M5 13l4 4L19 7" stroke="#3669EC" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"/></svg>';

/// `#rrggbb` + two hex digits of alpha, as the web concatenates them.
Color _a(Color c, int hexAlpha) => c.withAlpha(hexAlpha);

/// CSS `linear-gradient(<deg>, …)` direction as Flutter alignments.
(Alignment, Alignment) _cssAngle(double deg) {
  final r = deg * math.pi / 180;
  final x = math.sin(r), y = -math.cos(r);
  return (Alignment(-x, -y), Alignment(x, y));
}

class ConverterFeatureShowcase extends StatefulWidget {
  const ConverterFeatureShowcase({super.key, this.padding = EdgeInsets.zero});

  /// The web passes `pt-6 lg:pt-10`; use [ConverterFeatureShowcase.homePadding]
  /// for the same gap.
  final EdgeInsetsGeometry padding;

  /// `pt-6 lg:pt-10` for the window width.
  static EdgeInsets homePadding(BuildContext context) =>
      EdgeInsets.only(top: MediaQuery.sizeOf(context).width >= 1024 ? 40 : 24);

  @override
  State<ConverterFeatureShowcase> createState() => _ConverterFeatureShowcaseState();
}

class _ConverterFeatureShowcaseState extends State<ConverterFeatureShowcase> {
  int? _hovered;

  void _setHovered(int? i) {
    if (_hovered != i) setState(() => _hovered = i);
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final viewport = MediaQuery.sizeOf(context).width;
    final columns = viewport >= 1024 ? 6 : (viewport >= 640 ? 3 : 2);
    final panels = viewport >= 1024;

    return Padding(
      padding: widget.padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Trust row
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 28,
              runSpacing: 8,
              children: [
                for (final point in _trustPoints)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SvgPicture.string(_checkSvg, width: 14, height: 14),
                      const SizedBox(width: 6),
                      Text(
                        point.tr,
                        style: TextStyle(
                          fontSize: 12,
                          height: 16 / 12,
                          color: dark ? AppColors.gray400 : AppColors.gray600,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          // Feature cards
          Builder(builder: (context) {
            const gap = 12.0;
            final rows = <Widget>[];
            for (var start = 0; start < converterFeatures.length; start += columns) {
              final cells = <Widget>[];
              for (var c = 0; c < columns; c++) {
                final i = start + c;
                if (c > 0) cells.add(const SizedBox(width: gap));
                cells.add(Expanded(
                  child: i < converterFeatures.length
                      ? _FeatureCard(
                          index: i,
                          feature: converterFeatures[i],
                          active: _hovered == i,
                          showPanel: panels,
                          onHover: _setHovered,
                        )
                      : const SizedBox.shrink(),
                ));
              }
              if (rows.isNotEmpty) rows.add(const SizedBox(height: gap));
              rows.add(IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: cells),
              ));
            }
            return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
          }),
        ],
      ),
    );
  }
}

class _FeatureCard extends StatefulWidget {
  const _FeatureCard({
    required this.index,
    required this.feature,
    required this.active,
    required this.showPanel,
    required this.onHover,
  });

  final int index;
  final ConverterFeature feature;
  final bool active;
  final bool showPanel;
  final ValueChanged<int?> onHover;

  @override
  State<_FeatureCard> createState() => _FeatureCardState();
}

class _FeatureCardState extends State<_FeatureCard> {
  final _portal = OverlayPortalController();
  final _link = LayerLink();

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_FeatureCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  /// The portal can't be toggled mid-build, so the panel follows a frame later.
  void _sync() => WidgetsBinding.instance.addPostFrameCallback((_) => _apply());

  void _apply() {
    if (!mounted) return;
    final want = widget.active && widget.showPanel;
    if (want && !_portal.isShowing) {
      _portal.show();
    } else if (!want && _portal.isShowing) {
      _portal.hide();
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final f = widget.feature;
    final active = widget.active;
    final (cardBegin, cardEnd) = _cssAngle(155);
    // The two leftmost cards have no room on their left: their panel opens right.
    final showRight = widget.index % _wideColumns <= 1;

    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.ease,
      transform: Matrix4.translationValues(0, active ? -2 : 0, 0),
      padding: const EdgeInsets.fromLTRB(14, 18, 14, 16),
      decoration: BoxDecoration(
        color: active ? null : (dark ? Colors.white.withValues(alpha: 0.04) : Colors.white),
        gradient: active
            ? LinearGradient(
                begin: cardBegin,
                end: cardEnd,
                colors: dark ? [_a(f.color, 0x20), _a(f.colorEnd, 0x0d)] : [_a(f.color, 0x12), _a(f.colorEnd, 0x07)],
              )
            : null,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          width: 1.5,
          color: active
              ? _a(f.color, 0x50)
              : (dark ? Colors.white.withValues(alpha: 0.07) : Colors.black.withValues(alpha: 0.06)),
        ),
        boxShadow: active
            ? [
                BoxShadow(color: _a(f.color, 0x1c), blurRadius: 32, offset: const Offset(0, 12)),
                BoxShadow(color: _a(f.color, 0x18), spreadRadius: 1),
              ]
            : dark
                ? const []
                : const [BoxShadow(color: Color(0x12000000), blurRadius: 3, offset: Offset(0, 1))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.ease,
            width: 42,
            height: 42,
            margin: const EdgeInsets.only(bottom: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
              color: active ? null : (dark ? Colors.white.withValues(alpha: 0.07) : _a(f.color, 0x16)),
              gradient: active
                  ? LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [f.color, f.colorEnd])
                  : null,
              boxShadow: active
                  ? [BoxShadow(color: _a(f.color, 0x48), blurRadius: 14, offset: const Offset(0, 4))]
                  : const [],
            ),
            child: Icon(f.icon, size: 18, color: active ? Colors.white : f.color),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              f.subtitle.tr.toUpperCase(),
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
                color: active
                    ? f.color
                    : (dark ? Colors.white.withValues(alpha: 0.35) : Colors.black.withValues(alpha: 0.35)),
              ),
            ),
          ),
          Text(
            f.title.tr,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              height: 1.3,
              color: dark ? Colors.white : AppColors.gray900,
            ),
          ),
        ],
      ),
    );

    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: (context) => CompositedTransformFollower(
          link: _link,
          targetAnchor: showRight ? Alignment.centerRight : Alignment.centerLeft,
          followerAnchor: showRight ? Alignment.centerLeft : Alignment.centerRight,
          offset: Offset(showRight ? 14.5 : -14.5, 0), // calc(100% + 16px) off the padding box
          child: Align(
            alignment: showRight ? Alignment.centerLeft : Alignment.centerRight,
            child: MouseRegion(
              onEnter: (_) => widget.onHover(widget.index),
              onExit: (_) => widget.onHover(null),
              child: _DetailPanel(index: widget.index, feature: f, showRight: showRight),
            ),
          ),
        ),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => widget.onHover(widget.index),
          onExit: (_) => widget.onHover(null),
          child: card,
        ),
      ),
    );
  }
}

class _DetailPanel extends StatelessWidget {
  const _DetailPanel({required this.index, required this.feature, required this.showRight});

  final int index;
  final ConverterFeature feature;
  final bool showRight;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final f = feature;
    final bg = dark ? const Color(0xFF13111F) : Colors.white;

    final panel = Container(
      width: 300,
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 24),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(width: 1.5, color: _a(f.color, 0x40)),
        boxShadow: [
          BoxShadow(
            color: dark ? Colors.black.withValues(alpha: 0.7) : Colors.black.withValues(alpha: 0.18),
            blurRadius: 60,
            offset: const Offset(0, 20),
          ),
          BoxShadow(color: _a(f.color, dark ? 0x18 : 0x14), spreadRadius: 1),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  width: 50,
                  height: 50,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [f.color, f.colorEnd],
                    ),
                    boxShadow: [BoxShadow(color: _a(f.color, 0x50), blurRadius: 20, offset: const Offset(0, 8))],
                  ),
                  child: Icon(f.icon, size: 22, color: Colors.white),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 3),
                  decoration: BoxDecoration(
                    color: _a(f.color, 0x18),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: _a(f.color, 0x35)),
                  ),
                  child: Text(
                    f.tag.tr,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.55, color: f.color),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Text(
              f.subtitle.tr.toUpperCase(),
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
                color: f.color.withValues(alpha: 0.9),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              f.title.tr,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.288,
                height: 1.2,
                color: dark ? Colors.white : AppColors.gray900,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              f.description.tr,
              style: TextStyle(
                fontSize: 13,
                height: 1.78,
                color: dark ? const Color(0xFF9BA8B5) : AppColors.gray600,
              ),
            ),
          ),
          // Position dots
          Row(
            children: [
              for (var di = 0; di < converterFeatures.length; di++) ...[
                if (di > 0) const SizedBox(width: 5),
                Container(
                  width: di == index ? 22 : 7,
                  height: 3,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(99),
                    color: di == index
                        ? f.color
                        : (dark ? Colors.white.withValues(alpha: 0.15) : Colors.black.withValues(alpha: 0.12)),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );

    // Arrow toward the card: border-colour triangle, then a background one inset.
    final arrow = Positioned(
      top: 0,
      bottom: 0,
      // Web positions against the padding box, i.e. inside the 1.5 border.
      left: showRight ? -12.5 : null,
      right: showRight ? null : -12.5,
      child: Center(
        child: CustomPaint(
          size: const Size(14, 24),
          painter: _ArrowPainter(
            outer: _a(f.color, 0x50),
            inner: bg,
            pointsLeft: showRight,
          ),
        ),
      ),
    );

    // cvtPanelIn: .2s cubic-bezier(.22,1,.36,1), fade + scale .96 → 1.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 200),
      curve: const Cubic(0.22, 1, 0.36, 1),
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.scale(scale: 0.96 + 0.04 * t, child: child),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Stack(clipBehavior: Clip.none, children: [panel, arrow]),
      ),
    );
  }
}

class _ArrowPainter extends CustomPainter {
  const _ArrowPainter({required this.outer, required this.inner, required this.pointsLeft});

  final Color outer;
  final Color inner;
  final bool pointsLeft;

  @override
  void paint(Canvas canvas, Size size) {
    // Outer: 14 wide, 24 tall. Inner: 11 wide, 20 tall, sharing the far edge
    // offset by 3 (right:-11 vs right:-14), centred vertically.
    Path tri(double baseX, double tipX, double half) {
      final cy = size.height / 2;
      return Path()
        ..moveTo(baseX, cy - half)
        ..lineTo(tipX, cy)
        ..lineTo(baseX, cy + half)
        ..close();
    }

    final w = size.width;
    final Path outerPath, innerPath;
    if (pointsLeft) {
      // Base on the right edge (the panel), tip on the left.
      outerPath = tri(w, 0, 12);
      innerPath = tri(w, 3, 10);
    } else {
      outerPath = tri(0, w, 12);
      innerPath = tri(0, w - 3, 10);
    }
    canvas.drawPath(outerPath, Paint()..color = outer);
    canvas.drawPath(innerPath, Paint()..color = inner);
  }

  @override
  bool shouldRepaint(_ArrowPainter old) =>
      old.outer != outer || old.inner != inner || old.pointsLeft != pointsLeft;
}
