import 'package:flutter/material.dart';

import '../../../core/i18n/i18n.dart';
import '../builder/builder_modes.dart';
import 'hero_palette.dart';

/// Port of builder-launcher/BuilderHeroIntro.jsx — the hero's badge / headline /
/// subheading, driven by the active builder mode. Colours come from the shared
/// hero palette ([heroText]).
class BuilderHeroIntro extends StatelessWidget {
  const BuilderHeroIntro({super.key, required this.mode, required this.hero});

  final BuilderMode mode;
  final HeroText hero;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).textTheme.bodyMedium!;
    final width = MediaQuery.sizeOf(context).width;
    // text-2xl sm:text-3xl lg:text-4xl / text-sm sm:text-base
    final (titleSize, titleLine) = width >= 1024
        ? (36.0, 40.0)
        : width >= 640
            ? (30.0, 36.0)
            : (24.0, 32.0);
    final (subSize, subLine) = width >= 640 ? (16.0, 24.0) : (14.0, 20.0);

    // text-center mb-6
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // inline-flex … mb-3
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Center(child: _Badge(text: mode.badge.tr, hero: hero, base: base)),
          ),
          // h1 … font-bold mb-2, gradient clipped to text. The h1 is a block, so
          // the gradient spans the full column width, not just the glyphs.
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (bounds) => hero.titleGradient.createShader(Offset.zero & bounds.size),
              child: Text(
                mode.title.tr,
                textAlign: TextAlign.center,
                style: base.copyWith(
                  fontSize: titleSize,
                  height: titleLine / titleSize,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          Text(
            mode.subtitle.tr,
            textAlign: TextAlign.center,
            style: base.copyWith(fontSize: subSize, height: subLine / subSize, color: hero.subtitle),
          ),
        ],
      ),
    );
  }
}

/// `px-2.5 py-0.5 rounded-full border` badge with the pinging dot.
class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.hero, required this.base});

  final String text;
  final HeroText hero;
  final TextStyle base;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        decoration: BoxDecoration(
          color: hero.badgeBackground,
          borderRadius: BorderRadius.circular(9999),
          border: Border.all(color: hero.badgeBorder),
          boxShadow: hero.badgeShadow,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _PingDot(dot: hero.badgeDot, ping: hero.badgePing),
            const SizedBox(width: 6),
            // text-[10px] font-semibold tracking-widest uppercase (line-height inherits 1.5)
            Text(
              text.toUpperCase(),
              style: base.copyWith(
                fontSize: 10,
                height: 1.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.0,
                color: hero.badgeText,
              ),
            ),
          ],
        ),
      );
}

/// `h-1.5 w-1.5` dot with Tailwind's `animate-ping` halo behind it.
class _PingDot extends StatefulWidget {
  const _PingDot({required this.dot, required this.ping});

  final Color dot;
  final Color ping;

  @override
  State<_PingDot> createState() => _PingDotState();
}

class _PingDotState extends State<_PingDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 1));

  // @keyframes ping { 75%, 100% { transform: scale(2); opacity: 0 } }
  // with cubic-bezier(0, 0, 0.2, 1); resting opacity is opacity-75.
  static const _ease = Interval(0, 0.75, curve: Cubic(0, 0, 0.2, 1));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduced) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 6,
        height: 6,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _c,
                builder: (context, _) {
                  final t = _ease.transform(_c.value);
                  return Opacity(
                    opacity: 0.75 * (1 - t),
                    child: Transform.scale(
                      scale: 1 + t,
                      child: DecoratedBox(decoration: BoxDecoration(color: widget.ping, shape: BoxShape.circle)),
                    ),
                  );
                },
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(decoration: BoxDecoration(color: widget.dot, shape: BoxShape.circle)),
            ),
          ],
        ),
      );
}
