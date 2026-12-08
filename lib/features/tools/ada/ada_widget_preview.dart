import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/widgets/woxelo_logo.dart';
import 'ada_widgets.dart';

/// A native, static drawing of the accessibility panel the settings page
/// previews in an iframe (its `srcdoc` loads public/ada-compliance/custom/
/// style.css). The desktop app has no web view, so this paints the same
/// 400×620 panel from that stylesheet's sizes and colours, centred in the
/// 16px gutter, with the floating trigger button underneath it — exactly
/// where the iframe puts it (and, as there, mostly hidden by the panel).
///
/// Nothing in it is interactive; the web preview's toggles do nothing
/// either, as settings.js is never loaded into the iframe.
class AdaWidgetPreview extends StatelessWidget {
  const AdaWidgetPreview({
    super.key,
    required this.color,
    required this.horizontalPosition,
    required this.verticalPosition,
    required this.selectSize,
    required this.radius,
    required this.horizontalOffset,
    required this.verticalOffset,
  });

  final String color;
  final String horizontalPosition;
  final String verticalPosition;
  final String selectSize;
  final String radius;
  final num horizontalOffset;
  final num verticalOffset;

  static const widgetW = 400.0;
  static const widgetH = 620.0;
  static const pad = 16.0;

  @override
  Widget build(BuildContext context) {
    // An invalid CSS colour leaves the var unset: the coloured parts go clear.
    final primary = adaParseCssColor(color) ?? Colors.transparent;
    final size = switch (selectSize) { 'small' => 45.0, 'large' => 65.0, _ => 55.0 };
    final BorderRadius bRadius = switch (radius) {
      'square' => BorderRadius.zero,
      'Squircle_big' => BorderRadius.circular(24),
      'Squircle_small' => BorderRadius.circular(12),
      _ => BorderRadius.circular(size / 2),
    };

    return Container(
      height: widgetH + pad * 2,
      color: const Color(0xFFF3F4F6),
      child: LayoutBuilder(builder: (context, box) {
        final h = box.maxHeight;
        final hOff = horizontalOffset.toDouble();
        final vOff = verticalOffset.toDouble();
        final trigger = Container(
          width: size,
          height: size,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: primary, borderRadius: bRadius),
          child: const FittedBox(child: Icon(Icons.accessibility_new, color: Colors.white)),
        );
        return Stack(clipBehavior: Clip.hardEdge, children: [
          Positioned(
            left: horizontalPosition == 'left' ? hOff : null,
            right: horizontalPosition == 'left' ? null : hOff,
            top: verticalPosition == 'top'
                ? vOff
                : verticalPosition == 'middle'
                    ? h * .4
                    : null,
            bottom: verticalPosition == 'top' || verticalPosition == 'middle' ? null : vOff,
            child: trigger,
          ),
          Center(child: SizedBox(width: widgetW, height: widgetH, child: _Panel(primary: primary))),
        ]);
      }),
    );
  }
}

const _ink = Color(0xFF1F2533);
const _tile = Color(0xFFF2F7FA);
const _optionIcon = Color(0xFF673BE6);

class _Panel extends StatelessWidget {
  const _Panel({required this.primary});

  final Color primary;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: ColoredBox(
        color: const Color(0xFFF2F3F8),
        child: Stack(children: [
          ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 40),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _header(),
                Transform.translate(offset: const Offset(0, -28), child: _profiles()),
                Transform.translate(offset: const Offset(0, -28), child: _contentAdjustments()),
                Transform.translate(offset: const Offset(0, -28), child: _colorAdjustments()),
                Transform.translate(offset: const Offset(0, -28), child: _orientation()),
              ]),
            ),
          ),
          Positioned(left: 0, right: 0, bottom: 0, child: _footer()),
        ]),
      ),
    );
  }

  Widget _header() {
    Widget option(IconData icon, String label) => Expanded(
          child: Container(
            height: 30,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15)),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 18, color: _optionIcon),
              const SizedBox(width: 2),
              Flexible(
                child: Text(label,
                    maxLines: 1, overflow: TextOverflow.clip, style: TextStyle(fontSize: 12, color: primary)),
              ),
            ]),
          ),
        );

    return Container(
      color: primary,
      padding: const EdgeInsets.all(10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Align(alignment: Alignment.centerRight, child: Icon(LucideIcons.x, size: 24, color: Colors.white)),
        const SizedBox(height: 14),
        const Text('Accessibility Adjustments',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500, color: Colors.white)),
        const SizedBox(height: 18),
        FractionallySizedBox(
          widthFactor: .95,
          child: Row(children: [
            option(LucideIcons.rotateCcw, 'Reset Settings'),
            const SizedBox(width: 6),
            option(LucideIcons.fileText, 'Statement'),
            const SizedBox(width: 6),
            option(LucideIcons.eyeOff, 'Hide Interface'),
          ]),
        ),
        const SizedBox(height: 14),
        FractionallySizedBox(
          widthFactor: .95,
          child: Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(color: const Color(0x33000000), borderRadius: BorderRadius.circular(20)),
            child: const Row(children: [
              Icon(LucideIcons.search, size: 20, color: Colors.white),
              SizedBox(width: 10),
              Expanded(
                child: Text('Unclear content? Search in dictionary....',
                    maxLines: 1, overflow: TextOverflow.clip, style: TextStyle(fontSize: 12.5, color: Colors.white)),
              ),
              Icon(Icons.arrow_drop_down, size: 24, color: Colors.white),
            ]),
          ),
        ),
        const SizedBox(height: 44),
      ]),
    );
  }

  Widget _section({required String title, required Widget child, double titlePad = 15, double top = 20}) {
    return Padding(
      padding: EdgeInsets.only(top: top),
      child: FractionallySizedBox(
        widthFactor: .95,
        child: Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: EdgeInsets.all(titlePad),
              child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: _ink)),
            ),
            child,
          ]),
        ),
      ),
    );
  }

  Widget _profiles() {
    const profiles = [
      ('Seizure Safe Profile', 'Minimizes flashes and adjusts colors', LucideIcons.zap),
      ('Vision Impaired Profile', "Enhances Website's Visuals", LucideIcons.eye),
      ('ADHD-Friendly Mode', 'Enhanced Focus & Reduced Distractions', LucideIcons.user),
      ('Cognitive Disability Profile', 'Enhances Reading & Concentration', LucideIcons.database),
      ('Keyboard Navigation (Motor)', 'Navigate the website using only the keyboard', LucideIcons.keyboard),
      ('Blind Users (Screen Reader)', ' Ensure screen reader compatibility', LucideIcons.audioLines),
    ];
    return _section(
      title: 'Chose the right accessibility profile for you',
      titlePad: 12,
      top: 0,
      child: Column(children: [
        for (final (i, (label, hint, icon)) in profiles.indexed)
          FractionallySizedBox(
            widthFactor: .96,
            child: Container(
              padding: const EdgeInsets.fromLTRB(5, 20, 5, 10),
              decoration: BoxDecoration(
                border: i == profiles.length - 1 ? null : const Border(bottom: BorderSide(color: Color(0xFFD3D3D3))),
              ),
              child: Row(children: [
                const _OffOnToggle(),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 20),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: _ink)),
                      Text(hint, style: const TextStyle(fontSize: 13, color: Color(0xFF3E465D))),
                    ]),
                  ),
                ),
                Icon(icon, size: 24, color: Colors.black),
              ]),
            ),
          ),
      ]),
    );
  }

  Widget _grid(List<_Tile> tiles) {
    return Padding(
      padding: const EdgeInsets.all(15),
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth;
        return Wrap(
          alignment: WrapAlignment.spaceBetween,
          children: [for (final t in tiles) SizedBox(width: w * t.widthFactor, child: t.build(primary, w * t.widthFactor))],
        );
      }),
    );
  }

  Widget _contentAdjustments() => _section(
        title: 'Content Adjustments',
        child: _grid(const [
          _Tile.scale('Content Scaling', LucideIcons.maximize),
          _Tile.small('Readable fonts', LucideIcons.type, big: true, width: .31),
          _Tile.small('Highlight Titles', LucideIcons.heading, big: true),
          _Tile.small('Highlight Links', LucideIcons.link, big: true),
          _Tile.small('Text Magnifier', LucideIcons.search, big: true),
          _Tile.scale('Adjust Font Sizing', LucideIcons.aLargeSmall),
          _Tile.small('Align Center', LucideIcons.textAlignCenter, big: true),
          _Tile.scale('Adjust Line Height', LucideIcons.listCollapse),
          _Tile.small('Align Left', LucideIcons.textAlignStart, big: true),
          _Tile.scale('Adjust Letter Spacing', LucideIcons.letterText),
          _Tile.small('Align Right', LucideIcons.textAlignEnd, big: true),
        ]),
      );

  Widget _colorAdjustments() => _section(
        title: 'Color Adjustments',
        child: _grid(const [
          _Tile.small('Dark Contrast', LucideIcons.moon),
          _Tile.small('Light Contrast', LucideIcons.sun),
          _Tile.small('High Contrast', LucideIcons.contrast),
          _Tile.small('High Saturation', LucideIcons.droplet),
          _Tile.colors('Adjust Text Colors'),
          _Tile.small('Monochrome', LucideIcons.palette),
          _Tile.colors('Adjust title Colors'),
          _Tile.small('Low Saturation', LucideIcons.droplets),
          _Tile.colors('Adjust background Colors'),
        ]),
      );

  Widget _orientation() => _section(
        // The markup repeats the "Color Adjustments" heading here.
        title: 'Color Adjustments',
        child: _grid(const [
          _Tile.small('Mute Sounds', LucideIcons.volumeX),
          _Tile.small('Hide Images', LucideIcons.imageOff),
          _Tile.small('Read Mode', LucideIcons.bookOpen),
          _Tile.small('Reading Guide', LucideIcons.ruler),
          _Tile.links(),
          _Tile.small('Stop Animations', LucideIcons.circlePause),
          _Tile.small('Reading Mask', LucideIcons.panelTop),
          _Tile.small('Highlight Hover', LucideIcons.mousePointer2),
          _Tile.small('Highlight Focus', LucideIcons.focus),
          _Tile.small('Big black Cursor', LucideIcons.mousePointer),
          _Tile.small('Big white cursor', LucideIcons.mousePointerBan),
        ]),
      );

  Widget _footer() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: primary,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(10)),
      ),
      child: const FractionallySizedBox(
        widthFactor: .95,
        child: Row(children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('Web accessibility By',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: Colors.white)),
                  SizedBox(width: 8),
                  SizedBox(width: 80, child: WoxeloLogo(height: 18, forceDark: true)),
                ]),
              ),
            ),
          ),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('Learn More', style: TextStyle(fontSize: 14, color: Colors.white)),
                Icon(LucideIcons.chevronRight, size: 21, color: Colors.white),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// The OFF/ON pill: 100×34, white slider on the OFF half.
class _OffOnToggle extends StatelessWidget {
  const _OffOnToggle();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 100,
      height: 34,
      decoration: BoxDecoration(color: _tile, borderRadius: BorderRadius.circular(34)),
      child: Stack(children: [
        Positioned(
          left: 0,
          top: 2,
          bottom: 2,
          width: 50,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(34),
              boxShadow: const [BoxShadow(color: Color(0x333C50AA), blurRadius: 30)],
            ),
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 10),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text('OFF', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.black)),
            Text('ON', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.black)),
          ]),
        ),
      ]),
    );
  }
}

enum _TileKind { small, scale, colors, links }

class _Tile {
  const _Tile.small(this.label, this.icon, {bool big = false, double? width})
      : kind = _TileKind.small,
        height = big ? 120 : 100,
        widthFactor = width ?? (big ? .32 : .31);
  const _Tile.scale(this.label, this.icon)
      : kind = _TileKind.scale,
        height = 120,
        widthFactor = .655;
  const _Tile.colors(this.label)
      : kind = _TileKind.colors,
        icon = null,
        height = 100,
        widthFactor = .65;
  const _Tile.links()
      : kind = _TileKind.links,
        label = 'Useful links',
        icon = null,
        height = 100,
        widthFactor = .65;

  final _TileKind kind;
  final String label;
  final IconData? icon;
  final double height;
  final double widthFactor;

  static const _swatches = [
    Color(0xFF0000FF),
    Color(0xFFFFFF00),
    Colors.white,
    Color(0xFFFF0000),
    Color(0xFF008000),
    Color(0xFFFFC0CB),
    Color(0xFF800080),
    Colors.black,
  ];

  Widget build(Color primary, double width) {
    final inner = width - 20;
    final body = switch (kind) {
      _TileKind.small => Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 24, color: Colors.black),
          const SizedBox(height: 10),
          Text(label,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: height == 120 ? 16 : 15, fontWeight: FontWeight.w500, color: _ink)),
        ]),
      _TileKind.scale => Column(mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 20, color: Colors.black),
            const SizedBox(width: 5),
            Flexible(
              child: Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: _ink)),
            ),
          ]),
          const SizedBox(height: 15),
          SizedBox(
            width: inner * .7,
            child: Container(
              height: 30,
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(30)),
              child: Row(children: [
                _round(primary, LucideIcons.minus),
                Expanded(
                  child: Text('Default', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: primary)),
                ),
                _round(primary, LucideIcons.plus),
              ]),
            ),
          ),
        ]),
      _TileKind.colors => Column(mainAxisSize: MainAxisSize.min, children: [
          Text(label, style: const TextStyle(fontSize: 14, color: _ink)),
          const SizedBox(height: 8),
          Wrap(spacing: 6, children: [
            for (final c in _swatches)
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: c,
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFD3D3D3)),
                ),
              ),
          ]),
          const SizedBox(height: 6),
          const Text('Cancel',
              style: TextStyle(fontSize: 14, color: _ink, decoration: TextDecoration.underline)),
        ]),
      _TileKind.links => Column(mainAxisSize: MainAxisSize.min, children: [
          Text(label, style: const TextStyle(fontSize: 14, color: _ink)),
          const SizedBox(height: 8),
          Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
            child: const Row(mainAxisSize: MainAxisSize.min, children: [
              Text('Useful Links', style: TextStyle(fontSize: 12, color: _ink)),
              Icon(Icons.arrow_drop_down, size: 18, color: _ink),
            ]),
          ),
        ]),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        height: height,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: _tile, borderRadius: BorderRadius.circular(10)),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: ConstrainedBox(constraints: BoxConstraints(maxWidth: inner), child: body),
          ),
        ),
      ),
    );
  }

  static Widget _round(Color primary, IconData icon) => Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(color: primary, shape: BoxShape.circle),
        child: Icon(icon, size: 18, color: Colors.white),
      );
}
