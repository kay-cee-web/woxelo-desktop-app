import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// Port of hero-sky/heroBackdrops.js + HeroBackdrop.jsx +
/// RotatingHeroBackdrop.jsx + useRotatingIndex.js.
///
/// Each entry in [heroBackdrops] is a complete, *still* backdrop: the vertical
/// band gradient plus pattern and glow layers painted over it. The only motion
/// is [RotatingHeroBackdrop] cross-fading one entry into the next.
///
/// The CSS backgrounds are reproduced with a CustomPainter: grids and dots as
/// tiled rects/ovals, repeating linear/radial/conic gradients as the stripes,
/// rings and wedges they produce, and the pattern/glow masks as a `dstIn`
/// vertical alpha gradient over each layer.

// ══════════════════════════════════════════════════════════════════════════
// HERO_BACKDROP_SETTINGS — the dials.
// ══════════════════════════════════════════════════════════════════════════

abstract final class HeroBackdropSettings {
  /// false: the backdrop for the current clock window is shown and no timer is
  /// scheduled for the rest of the visit.
  static const rotate = true;

  /// How long one backdrop is held — 5 hours, measured in UTC windows.
  static const interval = Duration(hours: 5);

  /// Cross-fade length.
  static const fade = Duration(milliseconds: 1500);

  /// Every pattern/glow alpha is multiplied by this, per theme.
  static const intensityLight = 0.35;
  static const intensityDark = 0.28;
}

/// SURFACE — where every band has to land: the app surface.
const _surfaceLight = Color(0xFFF9FAFB);
const _surfaceDark = Color(0xFF131920);

/// The brand ramp, as raw channels (tailwind primary-*).
const _blue = (54, 105, 236); // primary-600
const _navy = (29, 29, 103); // primary-700
const _sky = (96, 136, 236); // primary-400
const _pale = (184, 204, 245); // primary-200

typedef _Rgb = (int, int, int);

Color _rgba(_Rgb c, double alpha) =>
    Color.fromRGBO(c.$1, c.$2, c.$3, ((alpha * 1000).round() / 1000).clamp(0.0, 1.0));

/// makeInk — per-theme ink; every alpha is multiplied by the intensity.
class _Ink {
  const _Ink(this._accent, this._accentAlt, this._deep, this._hair, this._scale);

  final _Rgb _accent;
  final _Rgb _accentAlt;
  final _Rgb _deep;
  final _Rgb _hair;
  final double _scale;

  Color accent(double a) => _rgba(_accent, a * _scale);
  Color accentAlt(double a) => _rgba(_accentAlt, a * _scale);
  Color deep(double a) => _rgba(_deep, a * _scale);

  /// Hairline for grids, rings and stripes.
  Color hair([double a = 1]) => _rgba(_hair, 0.05 * a * _scale);
}

const _inkLight = _Ink(_blue, _sky, _navy, _navy, HeroBackdropSettings.intensityLight);
const _inkDark = _Ink(_sky, _pale, _blue, _pale, HeroBackdropSettings.intensityDark);

_Ink _ink(bool dark) => dark ? _inkDark : _inkLight;

// ── Bands ───────────────────────────────────────────────────────────────────

/// One band, both themes. Light: white → three tints → surface. Dark: two
/// tints → dark.bg.
@immutable
class HeroBand {
  const HeroBand(this.light, this.dark);

  final List<Color> light;
  final List<Color> dark;

  LinearGradient gradient(bool isDark) => isDark
      ? LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [dark[0], dark[1], _surfaceDark],
          stops: const [0, 0.48, 1],
        )
      : LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [const Color(0xFFFFFFFF), light[0], light[1], light[2], _surfaceLight],
          stops: const [0, 0.24, 0.52, 0.78, 1],
        );
}

/// TINTS — five near-neighbours on the blue ramp.
abstract final class _Tints {
  static const core = HeroBand(
    [Color(0xFFFBFCFF), Color(0xFFF4F7FE), Color(0xFFE9F0FC)],
    [Color(0xFF171F2C), Color(0xFF141B26)],
  );
  static const indigo = HeroBand(
    [Color(0xFFFBFBFF), Color(0xFFF3F4FD), Color(0xFFE7E9FA)],
    [Color(0xFF181A2B), Color(0xFF151725)],
  );
  static const sky = HeroBand(
    [Color(0xFFFCFDFF), Color(0xFFF2F8FE), Color(0xFFE6F0FB)],
    [Color(0xFF141D2A), Color(0xFF121924)],
  );
  static const steel = HeroBand(
    [Color(0xFFFBFCFD), Color(0xFFF2F4F9), Color(0xFFE6EBF5)],
    [Color(0xFF171A21), Color(0xFF14171D)],
  );
  static const peri = HeroBand(
    [Color(0xFFFDFDFF), Color(0xFFF6F6FD), Color(0xFFECEDFA)],
    [Color(0xFF1A1B2C), Color(0xFF161726)],
  );
}

// ── Layer primitives (the CSS background-image functions in use) ─────────────

/// A paint operation that fills [Rect.fromLTWH(0, 0, size)].
typedef _Paint = void Function(Canvas canvas, Size size);

enum _Mask {
  /// PATTERN_MASK: transparent 0%, #000 18%, #000 62%, transparent 96%.
  pattern,

  /// GLOW_MASK: #000 0%, #000 62%, transparent 96%.
  glow,
}

/// One masked layer of a backdrop (a `pattern(...)` or `glow(...)` style).
@immutable
class HeroBackdropLayer {
  const HeroBackdropLayer._(this._mask, this._paints);

  final _Mask _mask;

  /// Stacked like a comma-separated background-image list (first on top).
  final List<_Paint> _paints;
}

HeroBackdropLayer _pattern(List<_Paint> paints) => HeroBackdropLayer._(_Mask.pattern, paints);
HeroBackdropLayer _glow(List<_Paint> paints) => HeroBackdropLayer._(_Mask.glow, paints);

Color _clear(Color c) => c.withValues(alpha: 0);

/// CSS angle (0deg = to top, clockwise) → unit direction in canvas space.
Offset _dir(double deg) {
  final r = deg * math.pi / 180;
  return Offset(math.sin(r), -math.cos(r));
}

/// Length of a CSS linear-gradient line for [deg] across [size].
double _gradLength(Size size, double deg) {
  final r = deg * math.pi / 180;
  return (size.width * math.sin(r)).abs() + (size.height * math.cos(r)).abs();
}

/// `linear-gradient(c 1px, transparent 1px)` (horizontal hairlines) and
/// `linear-gradient(90deg, c 1px, transparent 1px)` (vertical), tiled at
/// [cell] px from the top-left — the grid layers.
_Paint _grid(Color color, double cell) => (canvas, size) {
      final paint = Paint()..color = color;
      for (var y = 0.0; y < size.height; y += cell) {
        canvas.drawRect(Rect.fromLTWH(0, y, size.width, 1), paint);
      }
      for (var x = 0.0; x < size.width; x += cell) {
        canvas.drawRect(Rect.fromLTWH(x, 0, 1, size.height), paint);
      }
    };

/// `radial-gradient(c Rpx, transparent R+0.1px)` tiled in [w]x[h] cells,
/// optionally offset by `background-position`. The default ellipse shape
/// stretches the dot vertically by h/w.
_Paint _dots(Color color, double radius, double w, double h, [Offset position = Offset.zero]) =>
    (canvas, size) {
      final paint = Paint()..color = color;
      final rx = radius;
      final ry = radius * h / w;
      final x0 = (position.dx % w) - w;
      final y0 = (position.dy % h) - h;
      for (var y = y0; y < size.height + h; y += h) {
        for (var x = x0; x < size.width + w; x += w) {
          final c = Offset(x + w / 2, y + h / 2);
          canvas.drawOval(Rect.fromCenter(center: c, width: rx * 2, height: ry * 2), paint);
        }
      }
    };

/// `repeating-linear-gradient(<deg>, c 0 1px, transparent 1px <period>px)`.
_Paint _stripes(double deg, Color color, double period) => (canvas, size) {
      final len = _gradLength(size, deg);
      final d = _dir(deg);
      final center = size.center(Offset.zero);
      final diag = size.longestSide * 2 + len;
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(math.atan2(d.dy, d.dx));
      final paint = Paint()..color = color;
      // The repeat is anchored at the gradient start (-len/2) and extends both ways.
      final start = -len / 2;
      final first = start - ((start + diag / 2) / period).ceil() * period;
      for (var t = first; t < diag / 2; t += period) {
        canvas.drawRect(Rect.fromLTWH(t, -diag / 2, 1, diag), paint);
      }
      canvas.restore();
    };

/// `repeating-radial-gradient(RX% RY% at X% Y%, transparent 0 Apx, c Apx Bpx)`:
/// 1px rings every [period] px along the horizontal radius, ellipse ratio RY/RX.
_Paint _rings({
  required double rx,
  required double ry,
  required Alignment at,
  required double gap,
  required double period,
  required Color color,
}) =>
    (canvas, size) {
      final c = Offset(size.width * (at.x + 1) / 2, size.height * (at.y + 1) / 2);
      final ratio = (ry * size.height) / (rx * size.width);
      // Farthest corner, in the un-squashed (circle) space.
      double far = 0;
      for (final p in [Offset.zero, Offset(size.width, 0), Offset(0, size.height), Offset(size.width, size.height)]) {
        final dx = p.dx - c.dx;
        final dy = (p.dy - c.dy) / ratio;
        far = math.max(far, math.sqrt(dx * dx + dy * dy));
      }
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.scale(1, ratio);
      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1;
      for (var r = gap + 0.5; r < far + period; r += period) {
        canvas.drawCircle(Offset.zero, r, paint);
      }
      canvas.restore();
    };

/// `radial-gradient(RX% RY% at X% Y%, stops…)` — explicit-size ellipse.
/// [stops] are fractions of the radius. Pass [circle] for `circle Npx at …`.
_Paint _radial({
  required Alignment at,
  double rx = 0,
  double ry = 0,
  double? circle,
  required List<Color> colors,
  required List<double> stops,
}) =>
    (canvas, size) {
      final c = Offset(size.width * (at.x + 1) / 2, size.height * (at.y + 1) / 2);
      final radiusX = circle ?? rx * size.width;
      final radiusY = circle ?? ry * size.height;
      if (radiusX <= 0 || radiusY <= 0) return;
      final m = Matrix4.identity()
        ..translateByDouble(c.dx, c.dy, 0, 1)
        ..scaleByDouble(1, radiusY / radiusX, 1, 1)
        ..translateByDouble(-c.dx, -c.dy, 0, 1);
      final paint = Paint()
        ..shader = ui.Gradient.radial(c, radiusX, colors, stops, TileMode.clamp, m.storage);
      canvas.drawRect(Offset.zero & size, paint);
    };

/// `radial-gradient(RX% RY% at X% Y%, c 0%, transparent E%)` — the glow shape.
_Paint _blob(Alignment at, double rx, double ry, Color color, double end) =>
    _radial(at: at, rx: rx, ry: ry, colors: [color, _clear(color)], stops: [0, end]);

/// `radial-gradient(circle Rpx at X% Y%, c 0%, transparent 70%)`.
_Paint _disc(Alignment at, double r, Color color) =>
    _radial(at: at, circle: r, colors: [color, _clear(color)], stops: const [0, 0.7]);

/// `linear-gradient(<deg>, stops…)`.
_Paint _linear(double deg, List<Color> colors, List<double> stops) => (canvas, size) {
      final len = _gradLength(size, deg);
      final d = _dir(deg) * (len / 2);
      final center = size.center(Offset.zero);
      final paint = Paint()..shader = ui.Gradient.linear(center - d, center + d, colors, stops);
      canvas.drawRect(Offset.zero & size, paint);
    };

/// `repeating-conic-gradient(from F at X% Y%, c 0 Adeg, transparent Adeg Pdeg)`.
_Paint _rays({
  required double from,
  required Offset at, // fractions of width/height (may be negative)
  required double wedge,
  required double period,
  required Color color,
}) =>
    (canvas, size) {
      final c = Offset(size.width * at.dx, size.height * at.dy);
      final r = (size.longestSide + c.distance) * 2;
      final paint = Paint()..color = color;
      final rect = Rect.fromCircle(center: c, radius: r);
      for (var a = 0.0; a < 360; a += period) {
        final sweep = math.min(wedge, 360 - a);
        // CSS conic 0deg points up; canvas 0rad points right.
        final start = (from + a - 90) * math.pi / 180;
        canvas.drawArc(rect, start, sweep * math.pi / 180, true, paint);
      }
    };

// ── HERO_BACKDROPS ───────────────────────────────────────────────────────────

/// One backdrop entry.
@immutable
class HeroBackdropEntry {
  const HeroBackdropEntry({required this.id, required this.label, required this.band, required this.layers});

  final String id;
  final String label;
  final HeroBand band;
  final List<HeroBackdropLayer> Function(bool dark) layers;
}

/// `X% Y%` → Alignment.
Alignment _at(double x, double y) => Alignment(x / 50 - 1, y / 50 - 1);

final List<HeroBackdropEntry> heroBackdrops = [
  HeroBackdropEntry(
    id: 'blueprint',
    label: 'Blueprint',
    band: _Tints.core,
    layers: (dark) {
      final c = _ink(dark);
      return [
        _pattern([_grid(c.hair(1.1), 48)]),
        _glow([_blob(_at(50, 100), 0.65, 0.45, c.accent(0.11), 0.72)]),
      ];
    },
  ),
  HeroBackdropEntry(
    id: 'graph',
    label: 'Graph paper',
    band: _Tints.sky,
    layers: (dark) {
      final c = _ink(dark);
      return [
        _pattern([_grid(c.hair(0.7), 24)]),
        _pattern([_grid(c.hair(1.3), 120)]),
      ];
    },
  ),
  HeroBackdropEntry(
    id: 'dot-matrix',
    label: 'Dot matrix',
    band: _Tints.peri,
    layers: (dark) {
      final c = _ink(dark);
      return [
        _pattern([_dots(c.accent(0.1), 1.45, 26, 26)]),
        _pattern([_dots(c.accent(0.07), 2.65, 104, 104, const Offset(52, 52))]),
        _glow([_blob(_at(78, 96), 0.60, 0.50, c.accentAlt(0.12), 0.72)]),
      ];
    },
  ),
  HeroBackdropEntry(
    id: 'constellation',
    label: 'Constellation',
    band: _Tints.indigo,
    layers: (dark) {
      final c = _ink(dark);
      return [
        _pattern([_dots(c.accent(0.13), 1.55, 87, 91)]),
        _pattern([_dots(c.accent(0.08), 1.05, 43, 37, const Offset(19, 11))]),
        _pattern([_stripes(31, c.hair(0.5), 118)]),
      ];
    },
  ),
  HeroBackdropEntry(
    id: 'aurora',
    label: 'Aurora',
    band: _Tints.sky,
    layers: (dark) {
      final c = _ink(dark);
      return [
        _glow([
          _blob(_at(14, 18), 0.55, 0.50, c.accent(0.16), 0.70),
          _blob(_at(86, 26), 0.50, 0.46, c.deep(0.1), 0.72),
          _blob(_at(50, 104), 0.80, 0.60, c.accentAlt(0.14), 0.75),
        ]),
      ];
    },
  ),
  HeroBackdropEntry(
    id: 'mesh',
    label: 'Mesh',
    band: _Tints.core,
    layers: (dark) {
      final c = _ink(dark);
      return [
        _glow([
          _blob(_at(0, 0), 0.45, 0.45, c.accent(0.13), 0.70),
          _blob(_at(100, 0), 0.45, 0.45, c.accentAlt(0.12), 0.70),
          _blob(_at(100, 100), 0.55, 0.55, c.deep(0.09), 0.70),
          _blob(_at(0, 100), 0.55, 0.55, c.accent(0.11), 0.70),
        ]),
      ];
    },
  ),
  HeroBackdropEntry(
    id: 'rays',
    label: 'Rays',
    band: _Tints.peri,
    layers: (dark) {
      final c = _ink(dark);
      return [
        _pattern([_rays(from: 194, at: const Offset(0.5, -0.18), wedge: 3.2, period: 11, color: c.accent(0.05))]),
        _glow([_blob(_at(50, -5), 0.60, 0.40, c.accentAlt(0.12), 0.72)]),
      ];
    },
  ),
  HeroBackdropEntry(
    id: 'waves',
    label: 'Waves',
    band: _Tints.sky,
    layers: (dark) {
      final c = _ink(dark);
      return [
        _pattern([_rings(rx: 1.30, ry: 0.62, at: _at(50, 138), gap: 26, period: 27, color: c.hair(1.1))]),
        _glow([_blob(_at(50, 105), 0.80, 0.45, c.accent(0.13), 0.72)]),
      ];
    },
  ),
  HeroBackdropEntry(
    id: 'ripple',
    label: 'Ripple',
    band: _Tints.core,
    layers: (dark) {
      final c = _ink(dark);
      return [
        _pattern([_rings(rx: 0.58, ry: 0.58, at: _at(50, 6), gap: 33, period: 34, color: c.hair(1))]),
        _glow([_blob(_at(50, 8), 0.50, 0.40, c.accent(0.1), 0.70)]),
      ];
    },
  ),
  HeroBackdropEntry(
    id: 'topography',
    label: 'Topography',
    band: _Tints.steel,
    layers: (dark) {
      final c = _ink(dark);
      final line = c.hair(1.15);
      return [
        _pattern([_rings(rx: 0.38, ry: 0.34, at: _at(26, 34), gap: 17, period: 18, color: line)]),
        _pattern([_rings(rx: 0.46, ry: 0.42, at: _at(78, 62), gap: 22, period: 23, color: line)]),
        _glow([_blob(_at(50, 100), 0.70, 0.50, c.deep(0.08), 0.74)]),
      ];
    },
  ),
  HeroBackdropEntry(
    id: 'pinstripe',
    label: 'Pinstripe',
    band: _Tints.indigo,
    layers: (dark) {
      final c = _ink(dark);
      return [
        _pattern([_stripes(45, c.hair(1), 13)]),
        _pattern([_stripes(-45, c.hair(0.6), 52)]),
        _glow([_blob(_at(20, 100), 0.60, 0.48, c.accent(0.12), 0.72)]),
      ];
    },
  ),
  HeroBackdropEntry(
    id: 'crosshatch',
    label: 'Crosshatch',
    band: _Tints.steel,
    layers: (dark) {
      final c = _ink(dark);
      final line = c.hair(0.8);
      return [
        _pattern([_stripes(45, line, 11), _stripes(-45, line, 11)]),
        _glow([_blob(_at(50, 102), 0.70, 0.50, c.accentAlt(0.11), 0.74)]),
      ];
    },
  ),
  HeroBackdropEntry(
    id: 'weave',
    label: 'Weave',
    band: _Tints.peri,
    layers: (dark) {
      final c = _ink(dark);
      return [
        _pattern([_stripes(0, c.hair(0.75), 7)]),
        _pattern([_stripes(90, c.hair(1.2), 29)]),
      ];
    },
  ),
  HeroBackdropEntry(
    id: 'isometric',
    label: 'Isometric',
    band: _Tints.steel,
    layers: (dark) {
      final c = _ink(dark);
      final line = c.hair(1);
      return [
        _pattern([_stripes(60, line, 44), _stripes(-60, line, 44), _stripes(90, line, 44)]),
        _glow([_blob(_at(88, 6), 0.55, 0.45, c.accentAlt(0.12), 0.72)]),
      ];
    },
  ),
  HeroBackdropEntry(
    id: 'bokeh',
    label: 'Bokeh',
    band: _Tints.indigo,
    layers: (dark) {
      final c = _ink(dark);
      return [
        _glow([
          _disc(_at(14, 26), 120, c.accent(0.12)),
          _disc(_at(34, 68), 70, c.accentAlt(0.11)),
          _disc(_at(72, 30), 160, c.deep(0.08)),
          _disc(_at(88, 72), 90, c.accent(0.1)),
          _disc(_at(56, 14), 52, c.accentAlt(0.11)),
        ]),
      ];
    },
  ),
  HeroBackdropEntry(
    id: 'spotlight',
    label: 'Spotlight',
    band: _Tints.core,
    layers: (dark) {
      final c = _ink(dark);
      return [
        _pattern([_grid(c.hair(0.9), 72)]),
        _glow([
          dark
              ? _blob(_at(50, 2), 0.70, 0.55, c.accent(0.14), 0.70)
              : _radial(
                  at: _at(50, 2),
                  rx: 0.70,
                  ry: 0.55,
                  colors: [
                    const Color.fromRGBO(255, 255, 255, 0.9),
                    c.accent(0.07),
                    _clear(c.accent(0.07)),
                  ],
                  stops: const [0, 0.48, 0.74],
                ),
        ]),
      ];
    },
  ),
  HeroBackdropEntry(
    id: 'horizon',
    label: 'Horizon',
    band: _Tints.sky,
    layers: (dark) {
      final c = _ink(dark);
      final a = c.accent(0.1);
      return [
        _glow([
          _linear(180, [_clear(a), _clear(a), a, _clear(a)], const [0, 0.50, 0.68, 0.86]),
        ]),
        _glow([_blob(_at(50, 74), 1.20, 0.32, c.accentAlt(0.12), 0.72)]),
      ];
    },
  ),
  HeroBackdropEntry(
    id: 'prism',
    label: 'Prism',
    band: _Tints.peri,
    layers: (dark) {
      final c = _ink(dark);
      final a = c.accent(0.11);
      final b = c.accentAlt(0.1);
      return [
        _glow([
          _linear(
            118,
            [_clear(a), _clear(a), a, _clear(a), _clear(b), b, _clear(b), _clear(b)],
            const [0, 0.10, 0.26, 0.40, 0.54, 0.68, 0.84, 1],
          ),
        ]),
      ];
    },
  ),
  // Removed on the web: "Halo" (rings behind the headline).
];

/// backdropById — for a page that wants one fixed look.
HeroBackdropEntry backdropById(String id) =>
    heroBackdrops.firstWhere((b) => b.id == id, orElse: () => heroBackdrops.first);

// ── Painting ─────────────────────────────────────────────────────────────────

class _BackdropPainter extends CustomPainter {
  _BackdropPainter(this.entry, this.dark) : _layers = entry.layers(dark);

  final HeroBackdropEntry entry;
  final bool dark;
  final List<HeroBackdropLayer> _layers;

  static const _patternMask = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x00000000), Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
    stops: [0, 0.18, 0.62, 0.96],
  );

  static const _glowMask = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
    stops: [0, 0.62, 0.96],
  );

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    // The band, stretched to 100% 100%.
    canvas.drawRect(rect, Paint()..shader = entry.band.gradient(dark).createShader(rect));

    for (final layer in _layers) {
      canvas.saveLayer(rect, Paint());
      canvas.clipRect(rect);
      // A CSS list paints its first image on top, so draw last-to-first.
      for (final p in layer._paints.reversed) {
        p(canvas, size);
      }
      final mask = layer._mask == _Mask.pattern ? _patternMask : _glowMask;
      canvas.drawRect(
        rect,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = mask.createShader(rect),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_BackdropPainter old) => old.entry.id != entry.id || old.dark != dark;
}

/// HeroBackdrop — one backdrop, filling its box. Not clipped on its own; see
/// [RotatingHeroBackdrop] for the clipped, rotating version.
class HeroBackdrop extends StatelessWidget {
  const HeroBackdrop({super.key, required this.backdrop, required this.dark});

  final HeroBackdropEntry backdrop;
  final bool dark;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(painter: _BackdropPainter(backdrop, dark), child: const SizedBox.expand()),
      );
}

// ── useRotatingIndex ─────────────────────────────────────────────────────────

/// windowIndex — which slot the current UTC clock window lands on. Stable
/// across restarts and the same for everyone.
int heroWindowIndex(int count, Duration interval, [DateTime? now]) {
  final ms = interval.inMilliseconds;
  if (count < 1 || ms < 1) return 0;
  final t = (now ?? DateTime.now()).millisecondsSinceEpoch;
  return (t ~/ ms) % count;
}

Duration _untilNextWindow(Duration interval) {
  final ms = interval.inMilliseconds;
  final t = DateTime.now().millisecondsSinceEpoch;
  return Duration(milliseconds: ms - (t % ms));
}

/// RotatingHeroBackdrop — one of [heroBackdrops], chosen by the clock and
/// cross-faded into the next at each window boundary.
///
/// Fills and clips to its box and ignores pointers. In a Stack, place it in a
/// `Positioned.fill` (the web's `absolute inset-0`) so it takes the hero's size.
///
/// Timing comes from [HeroBackdropSettings]; the opening frame appears with no
/// fade. Under reduced motion (MediaQuery.disableAnimations) nothing is
/// scheduled after the opening frame.
class RotatingHeroBackdrop extends StatefulWidget {
  const RotatingHeroBackdrop({
    super.key,
    required this.dark,
    this.backdrops,
    this.rotate = HeroBackdropSettings.rotate,
    this.interval = HeroBackdropSettings.interval,
    this.fade = HeroBackdropSettings.fade,
  });

  final bool dark;

  /// Defaults to [heroBackdrops].
  final List<HeroBackdropEntry>? backdrops;
  final bool rotate;
  final Duration interval;
  final Duration fade;

  @override
  State<RotatingHeroBackdrop> createState() => _RotatingHeroBackdropState();
}

class _RotatingHeroBackdropState extends State<RotatingHeroBackdrop>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _fade = AnimationController(vsync: this, duration: widget.fade, value: 1);
  late final Animation<double> _curve = CurvedAnimation(parent: _fade, curve: Curves.easeInOut);
  Timer? _timer;
  late int _index;
  int? _previous;
  bool _reduced = false;

  List<HeroBackdropEntry> get _list => widget.backdrops ?? heroBackdrops;

  @override
  void initState() {
    super.initState();
    // Resolved before the first frame, so the opening pick never fades.
    _index = heroWindowIndex(_list.length, widget.interval);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduced != _reduced || _timer == null) {
      _reduced = reduced;
      _arm();
    }
  }

  @override
  void didUpdateWidget(RotatingHeroBackdrop old) {
    super.didUpdateWidget(old);
    _fade.duration = widget.fade;
    if (old.interval != widget.interval || old.rotate != widget.rotate || old.backdrops != widget.backdrops) {
      _sync();
      _arm();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A sleeping machine does not fire timers — catch up on the way back in.
    if (state == AppLifecycleState.resumed) {
      _sync();
      _arm();
    }
  }

  void _arm() {
    _timer?.cancel();
    _timer = null;
    if (!widget.rotate || _reduced || _list.length < 2) return;
    _timer = Timer(_untilNextWindow(widget.interval), () {
      _sync();
      _arm();
    });
  }

  void _sync() {
    if (!mounted) return;
    final next = heroWindowIndex(_list.length, widget.interval);
    if (next == _index) return;
    setState(() {
      _previous = _index;
      _index = next;
    });
    _fade.forward(from: 0).whenComplete(() {
      if (mounted) setState(() => _previous = null);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    if (list.isEmpty) return const SizedBox.expand();
    final current = list[_index % list.length];
    final previous = _previous == null ? null : list[_previous! % list.length];
    return IgnorePointer(
      child: ExcludeSemantics(
        child: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              // The outgoing frame fades out *behind* the incoming one.
              if (previous != null)
                FadeTransition(
                  opacity: ReverseAnimation(_curve),
                  child: HeroBackdrop(key: ValueKey(previous.id), backdrop: previous, dark: widget.dark),
                ),
              FadeTransition(
                opacity: _curve,
                child: HeroBackdrop(key: ValueKey(current.id), backdrop: current, dark: widget.dark),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
