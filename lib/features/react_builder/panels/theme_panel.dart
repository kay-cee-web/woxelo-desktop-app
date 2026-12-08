import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/popover.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, TwButton, twText;
import '../builder_chrome.dart';

// ── builder-theme/themePresets.js ────────────────────────────────────────────

/// Render/serialise order for a theme's colours: (key, label).
const themeColorRoles = [
  ('background', /*tr*/ 'Background'),
  ('card', /*tr*/ 'Card'),
  ('secondary', /*tr*/ 'Secondary'),
  ('primary', /*tr*/ 'Primary'),
  ('foreground', /*tr*/ 'Foreground'),
];

/// Which role fills the `primary color` slot of the chat prompt.
const primaryRoleKey = 'primary';

/// Themes shown per page of "Explore new themes"; ↺ pages by this.
const themesPerPage = 25;

class ThemePreset {
  const ThemePreset(this.id, this.name, this.colors);

  final String id;
  final String name;

  /// Keyed by [themeColorRoles], `#RRGGBB`.
  final Map<String, String> colors;
}

ThemePreset _t(String id, String name, String bg, String card, String secondary, String primary, String fg) =>
    ThemePreset(id, name, {'background': bg, 'card': card, 'secondary': secondary, 'primary': primary, 'foreground': fg});

final themePresets = [
  _t('emerald-mist', /*tr*/ 'Emerald Mist', '#ECFDF5', '#FFFFFF', '#34D399', '#059669', '#064E3B'),
  _t('ocean-blue', /*tr*/ 'Ocean Blue', '#EFF6FF', '#FFFFFF', '#60A5FA', '#2563EB', '#1E3A8A'),
  _t('violet-haze', /*tr*/ 'Violet Haze', '#F5F3FF', '#FFFFFF', '#A78BFA', '#7C3AED', '#4C1D95'),
  _t('rose-ember', /*tr*/ 'Rose Ember', '#FFF1F2', '#FFFFFF', '#FB7185', '#E11D48', '#881337'),
  _t('amber-glow', /*tr*/ 'Amber Glow', '#FFFBEB', '#FFFFFF', '#FBBF24', '#D97706', '#78350F'),
  _t('teal-lagoon', /*tr*/ 'Teal Lagoon', '#F0FDFA', '#FFFFFF', '#2DD4BF', '#0D9488', '#134E4A'),
  _t('indigo-night', /*tr*/ 'Indigo Night', '#EEF2FF', '#FFFFFF', '#818CF8', '#4F46E5', '#312E81'),
  _t('sunset-orange', /*tr*/ 'Sunset Orange', '#FFF7ED', '#FFFFFF', '#FB923C', '#EA580C', '#7C2D12'),
  _t('cyan-wave', /*tr*/ 'Cyan Wave', '#ECFEFF', '#FFFFFF', '#22D3EE', '#0891B2', '#164E63'),
  _t('fuchsia-pop', /*tr*/ 'Fuchsia Pop', '#FDF4FF', '#FFFFFF', '#E879F9', '#C026D3', '#701A75'),
  _t('lime-fresh', /*tr*/ 'Lime Fresh', '#F7FEE7', '#FFFFFF', '#A3E635', '#65A30D', '#365314'),
  _t('ruby-red', /*tr*/ 'Ruby Red', '#FEF2F2', '#FFFFFF', '#F87171', '#DC2626', '#7F1D1D'),
  _t('clear-sky', /*tr*/ 'Clear Sky', '#F0F9FF', '#FFFFFF', '#38BDF8', '#0284C7', '#0C4A6E'),
  _t('royal-purple', /*tr*/ 'Royal Purple', '#FAF5FF', '#FFFFFF', '#C084FC', '#9333EA', '#581C87'),
  _t('blush-pink', /*tr*/ 'Blush Pink', '#FDF2F8', '#FFFFFF', '#F472B6', '#DB2777', '#831843'),
  _t('forest-green', /*tr*/ 'Forest Green', '#F0FDF4', '#FFFFFF', '#4ADE80', '#16A34A', '#14532D'),
  _t('golden-hour', /*tr*/ 'Golden Hour', '#FEFCE8', '#FFFFFF', '#FACC15', '#CA8A04', '#713F12'),
  _t('slate-mono', /*tr*/ 'Slate Mono', '#F8FAFC', '#FFFFFF', '#94A3B8', '#475569', '#0F172A'),
  _t('warm-stone', /*tr*/ 'Warm Stone', '#FAFAF9', '#FFFFFF', '#A8A29E', '#57534E', '#1C1917'),
  _t('zinc-minimal', /*tr*/ 'Zinc Minimal', '#FAFAFA', '#FFFFFF', '#A1A1AA', '#52525B', '#18181B'),
  _t('editorial-ink', /*tr*/ 'Editorial Ink', '#FAFAF9', '#FFFFFF', '#D6D3D1', '#1C1917', '#292524'),
  _t('coral-sand', /*tr*/ 'Coral Sand', '#FFF7ED', '#FFFFFF', '#FDBA74', '#C2410C', '#431407'),
  _t('deep-sea', /*tr*/ 'Deep Sea', '#F0FDFA', '#FFFFFF', '#5EEAD4', '#0F766E', '#042F2E'),
  _t('berry-cream', /*tr*/ 'Berry Cream', '#FDF2F8', '#FFFFFF', '#F9A8D4', '#BE185D', '#500724'),
  _t('sage-calm', /*tr*/ 'Sage Calm', '#F6F7F4', '#FFFFFF', '#A8BFA0', '#4A6B4A', '#1F2A1F'),
];

int get themePageCount => (themePresets.length / themesPerPage).ceil();

// ── builder-theme/themePrompt.js ─────────────────────────────────────────────

/// The message that lands in the builder's chat input, or '' without colours.
String buildThemePrompt(Map<String, String>? colors) {
  if (colors == null) return '';
  final palette = [
    for (final (key, _) in themeColorRoles)
      if ((colors[key] ?? '').isNotEmpty) colors[key]!,
  ].join(', ');
  return 'Apply this color theme to all pages: primary color ${colors[primaryRoleKey]}, palette colors: $palette. ';
}

// ── builder-theme/themeColorUtils.js ─────────────────────────────────────────

final _hexPattern = RegExp(r'^#?([0-9a-f]{3}|[0-9a-f]{6})$', caseSensitive: false);

/// `#abc`, `abc`, `#aabbcc`, `aabbcc` → `#AABBCC`; null when it isn't a hex.
String? normalizeHex(String? raw) {
  final match = _hexPattern.firstMatch((raw ?? '').trim());
  if (match == null) return null;
  final body = match.group(1)!;
  final full = body.length == 3 ? body.split('').map((c) => '$c$c').join() : body;
  return '#${full.toUpperCase()}';
}

bool isValidHex(String? raw) => normalizeHex(raw) != null;

Color hexColor(String? hex) {
  final n = normalizeHex(hex);
  return n == null ? Colors.transparent : Color(0xFF000000 | int.parse(n.substring(1), radix: 16));
}

String colorHex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

double _luminance(String hex) {
  final n = normalizeHex(hex);
  if (n == null) return 0;
  final channels = [
    for (final offset in [1, 3, 5])
      () {
        final v = int.parse(n.substring(offset, offset + 2), radix: 16) / 255;
        return v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
      }(),
  ];
  return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2];
}

/// WCAG contrast ratio, 1 to 21.
double contrastRatio(String a, String b) {
  final x = _luminance(a), y = _luminance(b);
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

/// Whichever candidate reads most clearly on [background]; ties keep the earlier.
String pickReadableOn(String background, List<String> candidates) {
  var best = '#FFFFFF';
  var bestRatio = 0.0;
  for (final c in candidates) {
    if (!isValidHex(c)) continue;
    final ratio = contrastRatio(background, c);
    if (ratio > bestRatio) {
      bestRatio = ratio;
      best = normalizeHex(c)!;
    }
  }
  return best;
}

String _fingerprint(Map<String, String>? colors) => [for (final (k, _) in themeColorRoles) colors?[k] ?? ''].join('|');

// ── ThemeSection / ThemePicker ───────────────────────────────────────────────

/// react-site/ReactBuilderHeader.jsx ReactThemePanel → builder-settings/
/// ThemeSection.jsx → builder-theme/ThemePicker.jsx + useThemePicker.js.
///
/// Pick a palette, optionally tweak its five hexes, then send it to chat. It
/// saves nothing: [BuilderPanelContext.sendToChat] fills the chat box for the
/// person to send, and the AI restyles the pages.
///
/// Two notions of "the current theme": `confirmed` (what the strip shows and
/// Send to chat sends; only OK / Save Changes writes it) and the edit view's
/// draft, which Cancel throws away.
class ReactThemePanel extends StatefulWidget {
  const ReactThemePanel({super.key, required this.panel});

  final BuilderPanelContext panel;

  @override
  State<ReactThemePanel> createState() => _ReactThemePanelState();
}

class _ReactThemePanelState extends State<ReactThemePanel> {
  /// How long the "added to the chat input" confirmation stays up.
  static const _sentNotice = Duration(seconds: 4);

  bool _editView = false;
  int _page = 0;
  ThemePreset? _confirmed;
  ThemePreset? _editing;
  Map<String, String> _draft = {};
  final Map<String, TextEditingController> _hexInputs = {
    for (final (key, _) in themeColorRoles) key: TextEditingController(),
  };
  bool _justSent = false;
  Timer? _sentTimer;

  @override
  void dispose() {
    _sentTimer?.cancel();
    for (final c in _hexInputs.values) {
      c.dispose();
    }
    super.dispose();
  }

  List<ThemePreset> get _visibleThemes {
    final start = _page * themesPerPage;
    return [
      for (final theme in themePresets.skip(start).take(themesPerPage))
        _confirmed?.id == theme.id ? _confirmed! : theme,
    ];
  }

  bool get _isDirty => _editing != null && _fingerprint(_draft) != _fingerprint(_editing!.colors);

  Set<String> get _hexErrors => {
    for (final (key, _) in themeColorRoles)
      if (!isValidHex(_hexInputs[key]!.text)) key,
  };

  void _openTheme(ThemePreset theme) {
    final source = _confirmed?.id == theme.id ? _confirmed! : theme;
    setState(() {
      _justSent = false;
      _editing = ThemePreset(theme.id, theme.name, {...theme.colors});
      _draft = {...source.colors};
      for (final (key, _) in themeColorRoles) {
        _hexInputs[key]!.text = _draft[key] ?? '';
      }
      _editView = true;
    });
  }

  void _setHex(String key, String raw, {bool fromPicker = false}) {
    setState(() {
      if (fromPicker) _hexInputs[key]!.text = raw;
      final normalized = normalizeHex(raw);
      if (normalized != null) _draft = {..._draft, key: normalized};
    });
  }

  void _revertHexIfInvalid(String key) {
    if (!isValidHex(_hexInputs[key]!.text)) setState(() => _hexInputs[key]!.text = _draft[key] ?? '');
  }

  void _commitEdit() {
    if (_editing == null || _hexErrors.isNotEmpty) return;
    setState(() {
      _confirmed = ThemePreset(_editing!.id, _editing!.name, {..._draft});
      _editing = null;
      _editView = false;
    });
  }

  void _cancelEdit() => setState(() {
    _editing = null;
    _draft = {};
    _editView = false;
  });

  void _send() {
    final confirmed = _confirmed;
    if (confirmed == null) return;
    final prompt = buildThemePrompt(confirmed.colors);
    if (prompt.isEmpty) return;
    widget.panel.sendToChat(prompt);
    if (!mounted) return;
    setState(() => _justSent = true);
    _sentTimer?.cancel();
    _sentTimer = Timer(_sentNotice, () {
      if (mounted) setState(() => _justSent = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final heading = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Colour theme'.tr.toUpperCase(),
          style: twText(12, weight: FontWeight.w600, color: dark ? Tw.gray400 : Tw.gray500).copyWith(letterSpacing: .6)),
      const SizedBox(height: 4),
      Text('Pick a palette, fine-tune any colour, then send it to chat — the AI restyles every page to match.'.tr,
          style: twText(12, color: dark ? Tw.gray500 : Tw.gray400)),
      const SizedBox(height: 16),
    ]);

    if (_editView) {
      final errors = _hexErrors;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: PanelBody(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              heading,
              _SwatchStrip(colors: _draft),
              const SizedBox(height: 24),
              _SectionHeading(title: 'Colors'.tr),
              for (final (i, (key, label)) in themeColorRoles.indexed)
                _ColorRow(
                  roleKey: key,
                  label: label.tr,
                  value: _draft[key],
                  controller: _hexInputs[key]!,
                  hasError: errors.contains(key),
                  last: i == themeColorRoles.length - 1,
                  onChanged: (raw) => _setHex(key, raw),
                  onPicked: (hex) => _setHex(key, hex, fromPicker: true),
                  onBlur: () => _revertHexIfInvalid(key),
                ),
            ]),
          ),
        ),
        _FooterBar(children: [
          _FooterButton(label: 'Cancel'.tr, onTap: _cancelEdit),
          _FooterButton(
            label: _isDirty ? 'Save Changes'.tr : 'OK'.tr,
            primary: true,
            tooltip: errors.isNotEmpty ? 'Fix the highlighted colour first'.tr : null,
            onTap: errors.isNotEmpty ? null : _commitEdit,
          ),
        ]),
      ]);
    }

    final confirmed = _confirmed;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: PanelBody(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            heading,
            _SwatchStrip(colors: confirmed?.colors),
            const SizedBox(height: 24),
            _SectionHeading(
              title: 'Explore new themes'.tr,
              action: Hoverable(
                tooltip: 'Show more themes'.tr,
                onTap: () => setState(() => _page = (_page + 1) % themePageCount),
                builder: (h) => Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: h ? (dark ? Tw.gray800 : Tw.gray100) : null,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Icon(LucideIcons.rotateCcw,
                      size: 16, color: h ? (dark ? Tw.gray300 : Tw.gray600) : (dark ? Tw.gray500 : Tw.gray400)),
                ),
              ),
            ),
            for (final (i, theme) in _visibleThemes.indexed) ...[
              if (i > 0) const SizedBox(height: 12),
              _ThemeCard(theme: theme, selected: confirmed?.id == theme.id, onSelect: () => _openTheme(theme)),
            ],
          ]),
        ),
      ),
      _FooterBar(
        notice: _justSent
            ? Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(children: [
                  Icon(LucideIcons.check, size: 14, color: dark ? const Color(0xFF4ADE80) : const Color(0xFF16A34A)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text('Added to the chat input — close this panel and send it.'.tr,
                        style: twText(12, color: dark ? const Color(0xFF4ADE80) : const Color(0xFF16A34A))),
                  ),
                ]),
              )
            : null,
        children: [
          _FooterButton(
            label: 'Cancel'.tr,
            onTap: confirmed == null
                ? null
                : () => setState(() {
                    _justSent = false;
                    _confirmed = null;
                  }),
          ),
          _FooterButton(
            label: 'Send to chat'.tr,
            primary: true,
            tooltip: confirmed == null ? 'Pick a theme first'.tr : null,
            onTap: confirmed == null ? null : _send,
          ),
        ],
      ),
    ]);
  }
}

/// SectionHeading: small caps with an optional action on the right.
class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, this.action});

  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(children: [
      Expanded(
        child: Text(title.toUpperCase(),
            style: twText(12, weight: FontWeight.w600, color: context.isDark ? Tw.gray400 : Tw.gray500)
                .copyWith(letterSpacing: .6)),
      ),
      ?action,
    ]),
  );
}

/// SwatchStrip: one block per colour, or the empty prompt.
class _SwatchStrip extends StatelessWidget {
  const _SwatchStrip({required this.colors});

  final Map<String, String>? colors;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final colors = this.colors;
    if ((colors?[themeColorRoles.first.$1] ?? '').isEmpty) {
      return CustomPaint(
        painter: _DashedBorder(color: dark ? Tw.gray700 : Tw.gray200),
        child: SizedBox(
          height: 96,
          child: Center(child: Text('Select a theme below'.tr, style: twText(12, color: dark ? Tw.gray500 : Tw.gray400))),
        ),
      );
    }
    return Container(
      height: 96,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (key, label) in themeColorRoles)
          Expanded(
            child: Tooltip(message: '${label.tr} ${colors![key]}', child: ColoredBox(color: hexColor(colors[key]))),
          ),
      ]),
    );
  }
}

/// `border-2 border-dashed rounded-xl`.
class _DashedBorder extends CustomPainter {
  const _DashedBorder({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12)));
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 10) {
        canvas.drawPath(metric.extractPath(d, math.min(d + 6, metric.length)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => old.color != color;
}

/// ThemeCard: an "AaBb" tile in the theme's primary, then its five colours.
class _ThemeCard extends StatelessWidget {
  const _ThemeCard({required this.theme, required this.selected, required this.onSelect});

  final ThemePreset theme;
  final bool selected;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final c = theme.colors;
    final tileText = pickReadableOn(c['primary']!, [c['card']!, c['background']!, c['foreground']!]);
    return Semantics(
      button: true,
      selected: selected,
      label: 'Use the {name} theme'.trf({'name': theme.name.tr}),
      child: Hoverable(
        onTap: onSelect,
        builder: (h) => AnimatedScale(
          scale: h ? 1.01 : 1,
          duration: const Duration(milliseconds: 150),
          child: Container(
            height: 80,
            padding: selected ? const EdgeInsets.all(2) : null,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: selected
                  ? Border.all(color: dark ? const Color(0xFF60A5FA) : Tw.blue500, width: 2)
                  : Border.all(color: h ? (dark ? Tw.gray600 : Tw.gray300) : (dark ? Tw.gray700 : Tw.gray200)),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(selected ? 8 : 11),
              child: LayoutBuilder(
                builder: (context, box) => Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Container(
                    width: box.maxWidth * .38,
                    color: hexColor(c['primary']),
                    alignment: Alignment.center,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('AaBb',
                          style: twText(24, weight: FontWeight.w600, color: hexColor(tileText)).copyWith(letterSpacing: -.5)),
                    ),
                  ),
                  for (final (key, _) in themeColorRoles) Expanded(child: ColoredBox(color: hexColor(c[key]))),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// ColorRow: label, typeable hex, and a swatch that opens a colour picker
/// (the web's native `<input type="color">`).
class _ColorRow extends StatelessWidget {
  const _ColorRow({
    required this.roleKey,
    required this.label,
    required this.value,
    required this.controller,
    required this.hasError,
    required this.last,
    required this.onChanged,
    required this.onPicked,
    required this.onBlur,
  });

  final String roleKey;
  final String label;
  final String? value;
  final TextEditingController controller;
  final bool hasError;
  final bool last;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onPicked;
  final VoidCallback onBlur;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    OutlineInputBorder b(Color c, [double w = 1]) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide(color: c, width: w));
    final edge = hasError ? (dark ? Tw.red800 : Tw.red300) : (dark ? Tw.gray700 : Tw.gray200);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: dark ? Tw.gray800 : Tw.gray100)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(label, overflow: TextOverflow.ellipsis, style: twText(14, color: dark ? Tw.gray300 : Tw.gray700)),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 112,
            child: Focus(
              onFocusChange: (on) {
                if (!on) onBlur();
              },
              child: TextField(
                key: ValueKey('theme-hex-$roleKey'),
                controller: controller,
                onChanged: onChanged,
                autocorrect: false,
                enableSuggestions: false,
                style: twText(12, color: dark ? Tw.gray100 : Tw.gray800).copyWith(fontFamily: 'monospace'),
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  fillColor: dark ? Tw.gray800 : Tw.white,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  border: b(edge),
                  enabledBorder: b(edge),
                  focusedBorder: b(hasError ? Tw.red500 : Tw.blue500),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Popover(
            targetAnchor: Alignment.bottomRight,
            followerAnchor: Alignment.topRight,
            anchor: (context, toggle, open) => Hoverable(
              tooltip: 'Pick the {color} colour'.trf({'color': label}),
              onTap: toggle,
              builder: (_) => Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: hexColor(value),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
                ),
              ),
            ),
            panel: (context, close) => PopoverCard(
              width: 232,
              padding: const EdgeInsets.all(12),
              child: _HsvPicker(initial: hexColor(value ?? '#000000'), onChanged: (c) => onPicked(colorHex(c))),
            ),
          ),
        ]),
        if (hasError)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Enter a hex colour, e.g. #2D6A4F.'.tr, style: twText(12, color: dark ? Tw.red400 : Tw.red500)),
          ),
      ]),
    );
  }
}

/// A saturation/value square and a hue bar: the desktop stand-in for the
/// browser's colour dialog.
class _HsvPicker extends StatefulWidget {
  const _HsvPicker({required this.initial, required this.onChanged});

  final Color initial;
  final ValueChanged<Color> onChanged;

  @override
  State<_HsvPicker> createState() => _HsvPickerState();
}

class _HsvPickerState extends State<_HsvPicker> {
  late HSVColor _hsv = HSVColor.fromColor(widget.initial.withAlpha(255));

  void _set(HSVColor next) {
    setState(() => _hsv = next);
    widget.onChanged(next.toColor());
  }

  @override
  Widget build(BuildContext context) {
    const width = 208.0, height = 140.0;
    void square(Offset p) => _set(_hsv
        .withSaturation((p.dx / width).clamp(0.0, 1.0))
        .withValue(1 - (p.dy / height).clamp(0.0, 1.0)));
    void hue(Offset p) => _set(_hsv.withHue((p.dx / width).clamp(0.0, 1.0) * 359.9));

    return Column(mainAxisSize: MainAxisSize.min, children: [
      GestureDetector(
        onPanDown: (d) => square(d.localPosition),
        onPanUpdate: (d) => square(d.localPosition),
        child: SizedBox(
          width: width,
          height: height,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  gradient: LinearGradient(colors: [Colors.white, HSVColor.fromAHSV(1, _hsv.hue, 1, 1).toColor()]),
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Colors.black],
                  ),
                ),
              ),
            ),
            Positioned(
              left: _hsv.saturation * width - 6,
              top: (1 - _hsv.value) * height - 6,
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 2)],
                ),
              ),
            ),
          ]),
        ),
      ),
      const SizedBox(height: 10),
      GestureDetector(
        onPanDown: (d) => hue(d.localPosition),
        onPanUpdate: (d) => hue(d.localPosition),
        child: SizedBox(
          width: width,
          height: 14,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(7),
                  gradient: LinearGradient(colors: [
                    for (var h = 0; h <= 360; h += 60) HSVColor.fromAHSV(1, h.toDouble() % 360, 1, 1).toColor(),
                  ]),
                ),
              ),
            ),
            Positioned(
              left: _hsv.hue / 360 * width - 3,
              top: -2,
              bottom: -2,
              child: Container(
                width: 6,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(3),
                  boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 2)],
                ),
              ),
            ),
          ]),
        ),
      ),
    ]);
  }
}

/// FooterBar: the action bar under the scrolling content.
class _FooterBar extends StatelessWidget {
  const _FooterBar({required this.children, this.notice});

  final List<Widget> children;
  final Widget? notice;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      decoration: BoxDecoration(
        color: (dark ? const Color(0xFF030712) : Tw.white).withValues(alpha: .95),
        border: Border(top: BorderSide(color: dark ? Tw.gray800 : Tw.gray200)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        ?notice,
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) const SizedBox(width: 12),
            Flexible(child: child),
          ],
        ]),
      ]),
    );
  }
}

/// CANCEL_BUTTON and PRIMARY_BUTTON.
class _FooterButton extends StatelessWidget {
  const _FooterButton({required this.label, required this.onTap, this.primary = false, this.tooltip});

  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final button = TwButton(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      disabledOpacity: .4,
      color: primary ? (dark ? Tw.white : Tw.gray900) : null,
      hoverColor: primary ? (dark ? Tw.gray100 : Tw.gray800) : (dark ? Tw.gray800 : Tw.gray50),
      border: primary ? null : (dark ? Tw.gray700 : Tw.gray200),
      child: Text(
        label,
        overflow: TextOverflow.ellipsis,
        style: twText(14,
            weight: primary ? FontWeight.w600 : FontWeight.w500,
            color: primary ? (dark ? Tw.gray900 : Tw.white) : (dark ? Tw.gray300 : Tw.gray700)),
      ),
    );
    // A disabled button still explains itself on hover.
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}
