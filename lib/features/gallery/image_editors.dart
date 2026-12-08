import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/widgets/hoverable.dart';
import '../projects/widgets/react_project_card.dart' show Tw, twText, SpinIcon;
import 'gallery_api.dart';
import 'gallery_ui.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Image Properties Modal
// ─────────────────────────────────────────────────────────────────────────────

/// What ImagePropertiesModal hands back: `{ url, alt, width, height, align,
/// objectFit, borderRadius, caption, linkUrl, lazy }`.
class ImageProperties {
  const ImageProperties({
    this.url = '',
    this.alt = '',
    this.width = 'auto',
    this.height = 'auto',
    this.align = 'center',
    this.objectFit = 'cover',
    this.borderRadius = '8px',
    this.caption = '',
    this.linkUrl = '',
    this.lazy = true,
  });

  final String url;
  final String alt;

  /// 'auto' or e.g. '400px'.
  final String width;
  final String height;

  /// left | center | right
  final String align;

  /// cover | contain | fill | none
  final String objectFit;

  /// e.g. '8px'.
  final String borderRadius;
  final String caption;
  final String linkUrl;
  final bool lazy;
}

/// Opens Image Properties for [image]; resolves with the configured insert.
Future<ImageProperties?> showImageProperties(BuildContext context, MediaItem image, {ImageProperties? existing}) =>
    showGalleryOverlay<ImageProperties>(
      context,
      barrierColor: const Color(0x80000000),
      builder: (_) => ImagePropertiesModal(image: image, existing: existing),
    );

class ImagePropertiesModal extends StatefulWidget {
  const ImagePropertiesModal({super.key, required this.image, this.existing});

  final MediaItem image;
  final ImageProperties? existing;

  @override
  State<ImagePropertiesModal> createState() => _ImagePropertiesModalState();
}

class _ImagePropertiesModalState extends State<ImagePropertiesModal> {
  late final _alt = TextEditingController(text: widget.existing?.alt ?? widget.image.alt);
  late final _caption = TextEditingController(text: widget.existing?.caption ?? '');
  late final _link = TextEditingController(text: widget.existing?.linkUrl ?? '');
  late String _width = widget.existing?.width ?? 'auto';
  late String _height = widget.existing?.height ?? 'auto';
  late final _w = TextEditingController(text: _dimDisplay(_width));
  late final _h = TextEditingController(text: _dimDisplay(_height));
  late String _align = widget.existing?.align ?? 'center';
  late String _fit = widget.existing?.objectFit ?? 'cover';
  late int _radius = int.tryParse((widget.existing?.borderRadius ?? '8').replaceAll(RegExp(r'[^0-9]'), '')) ?? 8;
  late bool _lazy = widget.existing?.lazy ?? true;
  String _previewSize = 'md';

  static String _dimDisplay(String v) => v == 'auto' ? '' : v.replaceAll('px', '');
  static String _dimCommit(String raw) {
    if (raw.isEmpty) return 'auto';
    final n = int.tryParse(RegExp(r'^\s*-?\d+').stringMatch(raw)?.trim() ?? '');
    return n == null ? 'auto' : '${n}px';
  }

  @override
  void dispose() {
    for (final c in [_alt, _caption, _link, _w, _h]) {
      c.dispose();
    }
    super.dispose();
  }

  void _apply() {
    final alt = _alt.text.trim();
    Navigator.of(context).pop(ImageProperties(
      url: widget.image.url,
      alt: alt.isNotEmpty ? alt : (widget.image.alt.isNotEmpty ? widget.image.alt : 'Image'),
      width: _width.isEmpty ? 'auto' : _width,
      height: _height.isEmpty ? 'auto' : _height,
      align: _align,
      objectFit: _fit,
      borderRadius: '${_radius}px',
      caption: _caption.text.trim(),
      linkUrl: _link.text.trim(),
      lazy: _lazy,
    ));
  }

  double? _px(String v) => v == 'auto' ? null : double.tryParse(v.replaceAll('px', ''));

  BoxFit get _boxFit => switch (_fit) {
        'contain' => BoxFit.contain,
        'fill' => BoxFit.fill,
        'none' => BoxFit.none,
        _ => BoxFit.cover,
      };

  @override
  Widget build(BuildContext context) {
    final g = G.of(context);
    final maxH = MediaQuery.sizeOf(context).height * .92;
    final wide = MediaQuery.sizeOf(context).width >= 768;
    final image = widget.image;
    final label = TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w600, color: g.bold);

    Widget fieldLabel(String text, {IconData? icon, bool optional = false}) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(children: [
            if (icon != null) ...[Icon(icon, size: 14, color: g.text), const SizedBox(width: 6)],
            Text.rich(TextSpan(text: text, style: label, children: [
              if (optional)
                TextSpan(text: ' (optional)'.tr, style: label.copyWith(fontWeight: FontWeight.w400, color: g.text)),
            ])),
          ]),
        );

    // ── Preview column ──
    final previewH = {'sm': 128.0, 'md': 192.0, 'lg': 256.0}[_previewSize]!;
    final preview = Container(
      padding: const EdgeInsets.all(20),
      color: g.bg,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Expanded(
            child: Text('PREVIEW'.tr,
                style: twText(12, weight: FontWeight.w600, color: g.text).copyWith(letterSpacing: .6)),
          ),
          for (final s in ['sm', 'md', 'lg']) ...[
            const SizedBox(width: 4),
            ChipToggle(
              label: s.toUpperCase(),
              active: _previewSize == s,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              onTap: () => setState(() => _previewSize = s),
            ),
          ],
        ]),
        const SizedBox(height: 16),
        AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: previewH,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: g.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: g.border, width: 2),
          ),
          child: LayoutBuilder(builder: (context, c) {
            final w = math.min(_px(_width) ?? c.maxWidth, c.maxWidth);
            final h = math.min(_px(_height) ?? c.maxHeight, c.maxHeight);
            return Align(
              alignment: switch (_align) {
                'left' => Alignment.centerLeft,
                'right' => Alignment.centerRight,
                _ => Alignment.center,
              },
              child: ClipRRect(
                borderRadius: BorderRadius.circular(_radius.toDouble()),
                child: NetImage(image.thumbnail.isNotEmpty ? image.thumbnail : image.url,
                    width: w, height: h, fit: _boxFit),
              ),
            );
          }),
        ),
        if (_caption.text.isNotEmpty) ...[
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(_caption.text,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: twText(12, color: g.text).copyWith(fontStyle: FontStyle.italic)),
          ),
        ],
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.only(top: 12),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: g.border))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(LucideIcons.image, size: 12, color: g.text),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  (image.photographer ?? '').isNotEmpty
                      ? 'By {name}'.trf({'name': image.photographer})
                      : (image.name.isNotEmpty ? image.name : 'Selected image'.tr),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: twText(12, color: g.text),
                ),
              ),
            ]),
            const SizedBox(height: 2),
            Padding(
              padding: const EdgeInsets.only(left: 16),
              child: Text(
                image.url.length > 50 ? '${image.url.substring(0, 50)}…' : image.url,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: twText(12, color: g.text.withValues(alpha: .5)).copyWith(fontFamily: 'monospace'),
              ),
            ),
          ]),
        ),
      ]),
    );

    Widget optionBox({required bool active, required VoidCallback onTap, required Widget Function(bool hover) child, EdgeInsets? padding, String? tooltip}) =>
        Hoverable(
          onTap: onTap,
          tooltip: tooltip,
          builder: (hover) => AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: padding,
            decoration: BoxDecoration(
              color: active ? (g.dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50) : g.bg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: active ? Tw.primary600 : (hover ? Tw.primary400 : g.border), width: 2),
            ),
            child: child(hover),
          ),
        );

    final activeFg = g.dark ? Tw.primary400 : Tw.primary600;

    // ── Controls column ──
    final controls = Container(
      padding: const EdgeInsets.all(20),
      color: g.card,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        fieldLabel('Alt Text'.tr, icon: LucideIcons.type),
        GInput(controller: _alt, hint: 'Describe the image for accessibility…'.tr),
        const SizedBox(height: 20),
        fieldLabel('Caption'.tr, optional: true),
        GInput(controller: _caption, hint: 'Short caption shown below the image…'.tr, onChanged: (_) => setState(() {})),
        const SizedBox(height: 20),
        fieldLabel('Dimensions'.tr, icon: LucideIcons.maximize2),
        Row(children: [
          Expanded(
            child: GInput(
              controller: _w,
              hint: 'auto',
              suffix: 'W'.tr,
              onChanged: (v) => setState(() => _width = v.isEmpty ? 'auto' : v),
              onBlur: () => setState(() {
                _width = _dimCommit(_w.text);
                _w.text = _dimDisplay(_width);
              }),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text('×', style: twText(14, weight: FontWeight.w700, color: g.text)),
          ),
          Expanded(
            child: GInput(
              controller: _h,
              hint: 'auto',
              suffix: 'H'.tr,
              onChanged: (v) => setState(() => _height = v.isEmpty ? 'auto' : v),
              onBlur: () => setState(() {
                _height = _dimCommit(_h.text);
                _h.text = _dimDisplay(_height);
              }),
            ),
          ),
        ]),
        const SizedBox(height: 4),
        Text('Leave blank for natural size. Use px values e.g. 400'.tr, style: twText(12, color: g.text)),
        const SizedBox(height: 20),
        fieldLabel('Alignment'.tr, icon: LucideIcons.move),
        Row(children: [
          for (final (value, icon, text) in [
            ('left', LucideIcons.alignLeft, 'Left'.tr),
            ('center', LucideIcons.alignCenter, 'Center'.tr),
            ('right', LucideIcons.alignRight, 'Right'.tr),
          ]) ...[
            if (value != 'left') const SizedBox(width: 8),
            Expanded(
              child: optionBox(
                active: _align == value,
                tooltip: text,
                padding: const EdgeInsets.symmetric(vertical: 10),
                onTap: () => setState(() => _align = value),
                child: (hover) {
                  final fg = _align == value || hover ? activeFg : g.text;
                  return Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(icon, size: 16, color: fg),
                    const SizedBox(height: 4),
                    Text(text, style: twText(12, weight: FontWeight.w500, color: fg)),
                  ]);
                },
              ),
            ),
          ],
        ]),
        const SizedBox(height: 20),
        fieldLabel('Object Fit'.tr),
        LayoutBuilder(builder: (context, c) {
          final w = (c.maxWidth - 6) / 2;
          return Wrap(spacing: 6, runSpacing: 6, children: [
            for (final (value, text, desc) in [
              ('cover', 'Cover'.tr, 'Fill & crop'.tr),
              ('contain', 'Contain'.tr, 'Fit inside'.tr),
              ('fill', 'Fill'.tr, 'Stretch'.tr),
              ('none', 'None'.tr, 'Natural size'.tr),
            ])
              SizedBox(
                width: w,
                child: optionBox(
                  active: _fit == value,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  onTap: () => setState(() => _fit = value),
                  child: (_) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(text,
                        style: twText(12, weight: FontWeight.w600, color: _fit == value ? activeFg : g.bold)),
                    const SizedBox(height: 2),
                    Text(desc, style: twText(12, color: g.text)),
                  ]),
                ),
              ),
          ]);
        }),
        const SizedBox(height: 20),
        Row(children: [
          Expanded(child: Text('Corner Radius'.tr, style: label)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
                color: g.bg, borderRadius: BorderRadius.circular(4), border: Border.all(color: g.border)),
            child: Text('${_radius}px', style: twText(12, color: g.text).copyWith(fontFamily: 'monospace')),
          ),
        ]),
        const SizedBox(height: 6),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 6,
            activeTrackColor: Tw.primary600,
            inactiveTrackColor: g.dark ? Tw.gray700 : Tw.gray200,
            thumbColor: Tw.primary600,
            overlayShape: SliderComponentShape.noOverlay,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
            showValueIndicator: ShowValueIndicator.never,
            tickMarkShape: SliderTickMarkShape.noTickMark,
          ),
          child: SizedBox(
            height: 20,
            child: Slider(
              value: _radius.toDouble(),
              min: 0,
              max: 48,
              divisions: 24,
              mouseCursor: WidgetStateMouseCursor.clickable,
              onChanged: (v) => setState(() => _radius = v.round()),
            ),
          ),
        ),
        const SizedBox(height: 2),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          for (final t in ['Sharp'.tr, 'Rounded'.tr, 'Pill'.tr]) Text(t, style: twText(12, color: g.text)),
        ]),
        const SizedBox(height: 20),
        fieldLabel('Link URL'.tr, optional: true),
        GInput(controller: _link, hint: 'https://example.com', prefixIcon: LucideIcons.link),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
              color: g.bg, borderRadius: BorderRadius.circular(8), border: Border.all(color: g.border)),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Lazy Load'.tr, style: label),
                Text('Defer loading until image enters viewport'.tr, style: twText(12, color: g.text)),
              ]),
            ),
            const SizedBox(width: 12),
            ToggleSwitch(value: _lazy, onChanged: (v) => setState(() => _lazy = v)),
          ]),
        ),
      ]),
    );

    return Container(
      constraints: BoxConstraints(maxWidth: 896, maxHeight: maxH),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: g.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: g.border),
        boxShadow: Tw.shadow2xl,
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        GradientHeader(
          icon: LucideIcons.settings2,
          title: 'Image Properties'.tr,
          subtitle: 'Configure before inserting'.tr,
          subtitleOpacity: .7,
          titleSize: 16,
          iconBox: true,
          onClose: () => Navigator.of(context).pop(),
        ),
        Flexible(
          child: SingleChildScrollView(
            child: wide
                // Two equal-height columns: the backgrounds and divider are
                // painted full-height behind the content.
                ? Stack(children: [
                    Positioned.fill(
                      child: Row(children: [
                        Expanded(child: ColoredBox(color: g.bg)),
                        Container(width: 1, color: g.border),
                        Expanded(child: ColoredBox(color: g.card)),
                      ]),
                    ),
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(child: preview),
                      const SizedBox(width: 1),
                      Expanded(child: controls),
                    ]),
                  ])
                : Column(children: [preview, Divider(height: 1, color: g.border), controls]),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          decoration: BoxDecoration(color: g.card, border: Border(top: BorderSide(color: g.border))),
          child: Row(children: [
            OutlineButton(label: '← Back'.tr, onTap: () => Navigator.of(context).pop()),
            const Spacer(),
            PrimaryButton(
              label: 'Insert Image'.tr,
              icon: LucideIcons.check,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
              onTap: _apply,
            ),
          ]),
        ),
      ]),
    );
  }
}

/// `relative w-10 h-5 rounded-full` switch.
class ToggleSwitch extends StatelessWidget {
  const ToggleSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final g = G.of(context);
    return Hoverable(
      onTap: () => onChanged(!value),
      builder: (_) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 40,
        height: 20,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
            color: value ? Tw.primary600 : g.border, borderRadius: BorderRadius.circular(999)),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 150),
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 16,
            height: 16,
            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: Tw.shadow),
          ),
        ),
      ),
    );
  }
}

/// `px-3 py-2 text-sm border rounded-lg bg-light-bg focus:ring-2
/// focus:ring-primary-600/40` text input.
class GInput extends StatefulWidget {
  const GInput({
    super.key,
    required this.controller,
    this.hint,
    this.suffix,
    this.prefixIcon,
    this.onChanged,
    this.onBlur,
  });

  final TextEditingController controller;
  final String? hint;
  final String? suffix;
  final IconData? prefixIcon;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onBlur;

  @override
  State<GInput> createState() => _GInputState();
}

class _GInputState extends State<GInput> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) widget.onBlur?.call();
      setState(() {});
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = G.of(context);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      height: 38,
      decoration: BoxDecoration(
        color: g.bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: g.border),
        boxShadow: _focus.hasFocus
            ? [BoxShadow(color: Tw.primary600.withValues(alpha: .4), spreadRadius: 2)]
            : null,
      ),
      child: Row(children: [
        if (widget.prefixIcon != null) ...[
          const SizedBox(width: 12),
          Icon(widget.prefixIcon, size: 16, color: g.text),
          const SizedBox(width: 8),
        ] else
          const SizedBox(width: 12),
        Expanded(
          child: TextField(
            controller: widget.controller,
            focusNode: _focus,
            onChanged: widget.onChanged,
            cursorColor: Tw.primary600,
            style: twText(14, color: g.bold),
            decoration: InputDecoration(
              isCollapsed: true, contentPadding: EdgeInsets.zero,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              hintText: widget.hint,
              hintStyle: twText(14, color: g.text),
            ),
          ),
        ),
        if (widget.suffix != null) ...[
          const SizedBox(width: 4),
          Text(widget.suffix!, style: twText(12, color: g.text)),
          const SizedBox(width: 10),
        ] else
          const SizedBox(width: 12),
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// BG Removal Modal
// ─────────────────────────────────────────────────────────────────────────────

const _processingSteps = [
  (/*tr*/ 'Loading AI model…', 4000),
  (/*tr*/ 'Analysing image…', 3000),
  (/*tr*/ 'Detecting foreground…', 4000),
  (/*tr*/ 'Removing background…', 5000),
  (/*tr*/ 'Cleaning edges…', 3000),
  (/*tr*/ 'Finalising result…', 2000),
];

/// Resolves true when the result was saved to the library.
Future<bool> showBgRemoval(BuildContext context, MediaItem image) async =>
    await showGalleryOverlay<bool>(context, builder: (_) => BgRemovalModal(image: image)) ?? false;

class BgRemovalModal extends ConsumerStatefulWidget {
  const BgRemovalModal({super.key, required this.image});

  final MediaItem image;

  @override
  ConsumerState<BgRemovalModal> createState() => _BgRemovalModalState();
}

enum _Phase { processing, done, error }

class _BgRemovalModalState extends ConsumerState<BgRemovalModal> {
  _Phase _phase = _Phase.processing;
  int _step = 0;
  int _elapsed = 0;
  Uint8List? _result;
  String? _error;
  bool _saving = false;
  Timer? _clock;
  Timer? _stepTimer;
  CancelToken? _cancel;

  @override
  void initState() {
    super.initState();
    _process();
  }

  @override
  void dispose() {
    _stopClock();
    _cancel?.cancel();
    super.dispose();
  }

  void _stopClock() {
    _clock?.cancel();
    _stepTimer?.cancel();
  }

  void _startTicker() {
    var i = 0;
    void tick() {
      i = math.min(i + 1, _processingSteps.length - 1);
      if (mounted) setState(() => _step = i);
      if (i < _processingSteps.length - 1) {
        _stepTimer = Timer(Duration(milliseconds: _processingSteps[i].$2), tick);
      }
    }

    _stepTimer = Timer(Duration(milliseconds: _processingSteps[0].$2), tick);
  }

  Future<void> _process() async {
    _cancel?.cancel();
    final token = _cancel = CancelToken();
    _stopClock();
    setState(() {
      _phase = _Phase.processing;
      _error = null;
      _result = null;
      _step = 0;
      _elapsed = 0;
    });
    final start = DateTime.now();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _elapsed = DateTime.now().difference(start).inSeconds);
    });
    _startTicker();
    try {
      final bytes = await ref.read(galleryApiProvider).removeBackground(widget.image.url, cancelToken: token);
      if (!mounted || token.isCancelled) return;
      _stopClock();
      setState(() {
        _result = bytes;
        _phase = _Phase.done;
      });
    } catch (e) {
      if (!mounted || token.isCancelled) return;
      _stopClock();
      setState(() {
        _error = e is GalleryError ? e.message : 'Failed to remove background. Please try again.'.tr;
        _phase = _Phase.error;
      });
    }
  }

  Future<void> _apply() async {
    final bytes = _result;
    if (bytes == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(galleryApiProvider).upload(UploadSource.bytes(bytes, 'bg-removed.png'), type: 'image');
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) setState(() => _error = 'Failed to save image. Please try again.'.tr);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = G.of(context);
    final processing = _phase == _Phase.processing;
    final done = _phase == _Phase.done;
    final failed = _phase == _Phase.error;
    final caps = twText(12, weight: FontWeight.w600, color: g.text).copyWith(letterSpacing: .6);
    final image = widget.image;

    Widget panel({required Widget child, bool checker = false}) => AspectRatio(
          aspectRatio: 1,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: g.bg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: g.border, width: 2),
            ),
            child: checker ? CustomPaint(painter: const _CheckerPainter(), child: child) : child,
          ),
        );

    final resultBody = Stack(fit: StackFit.expand, children: [
      if (processing)
        Container(
          color: g.card.withValues(alpha: .9),
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            SizedBox(
              width: 64,
              height: 64,
              child: Stack(alignment: Alignment.center, children: [
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: g.dark ? G.primary950 : Tw.primary100, width: 4),
                  ),
                ),
                const _SpinningArc(),
                const Icon(LucideIcons.wandSparkles, size: 24, color: Tw.primary600),
              ]),
            ),
            const SizedBox(height: 16),
            Text(_processingSteps[_step].$1.tr,
                textAlign: TextAlign.center, style: twText(14, weight: FontWeight.w600, color: G.darkBold)),
            const SizedBox(height: 4),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(LucideIcons.clock, size: 12, color: g.text),
              const SizedBox(width: 4),
              Text('{seconds}s elapsed'.trf({'seconds': _elapsed}), style: twText(12, color: g.text)),
            ]),
            const SizedBox(height: 16),
            Row(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < _processingSteps.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                i == _step
                    ? const _Pulse(child: _Dot(width: 20, color: Tw.primary400))
                    : _Dot(width: i < _step ? 20 : 6, color: i < _step ? Tw.primary600 : g.border),
              ],
            ]),
          ]),
        ),
      if (done && _result != null) Image.memory(_result!, fit: BoxFit.contain),
      if (failed)
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(color: g.bg, shape: BoxShape.circle),
              child: const Icon(LucideIcons.circleAlert, size: 24, color: G.accentPink),
            ),
            const SizedBox(height: 12),
            Text('Processing failed'.tr, style: twText(14, weight: FontWeight.w600, color: G.darkBold)),
            const SizedBox(height: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 180),
              child: Text(_error ?? '', textAlign: TextAlign.center, style: twText(12, color: G.accentPink)),
            ),
            const SizedBox(height: 12),
            PrimaryButton(
              label: 'Try Again'.tr,
              fontSize: 12,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              onTap: _process,
            ),
          ]),
        ),
    ]);

    return Container(
      constraints: const BoxConstraints(maxWidth: 768),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: g.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: g.border),
        boxShadow: Tw.shadow2xl,
      ),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          GradientHeader(
            icon: LucideIcons.wandSparkles,
            title: 'Remove Background'.tr,
            subtitle: 'Powered by AI — processed on our server'.tr,
            onClose: () => Navigator.of(context).pop(false),
          ),
          if (processing)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
              decoration: BoxDecoration(color: g.bg, border: Border(bottom: BorderSide(color: g.border))),
              child: Row(children: [
                const Icon(LucideIcons.clock, size: 16, color: Tw.primary600),
                const SizedBox(width: 8),
                Expanded(
                  child: Text.rich(TextSpan(style: twText(12, color: g.text), children: [
                    // One sentence for translators; the duration stays bold.
                    for (final (i, part) in 'AI background removal takes {duration}. Please wait.'.tr.split('{duration}').indexed) ...[
                      if (i > 0)
                        TextSpan(
                            text: '5–15 seconds'.tr,
                            style: const TextStyle(fontWeight: FontWeight.w700, color: G.darkBold)),
                      TextSpan(text: part),
                    ],
                  ])),
                ),
              ]),
            ),
          Container(
            color: g.card,
            padding: const EdgeInsets.all(24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('ORIGINAL'.tr, style: caps),
                    const SizedBox(height: 8),
                    panel(
                        child: NetImage(image.thumbnail.isNotEmpty ? image.thumbnail : image.url,
                            fit: BoxFit.contain)),
                  ]),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('RESULT'.tr, style: caps),
                    const SizedBox(height: 8),
                    panel(checker: done, child: resultBody),
                    if (done) ...[
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(LucideIcons.check, size: 12, color: G.accentGreen),
                          const SizedBox(width: 4),
                          Text('Completed in {seconds}s'.trf({'seconds': _elapsed}), style: twText(12, color: g.text)),
                        ]),
                      ),
                    ],
                  ]),
                ),
              ]),
              if (!_saving && _error != null && done) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                      color: g.bg, borderRadius: BorderRadius.circular(8), border: Border.all(color: g.border)),
                  child: Row(children: [
                    const Icon(LucideIcons.circleAlert, size: 16, color: G.accentPink),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_error!, style: twText(14, color: G.accentPink))),
                  ]),
                ),
              ],
            ]),
          ),
          Container(
            color: g.card,
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
            child: Row(children: [
              if (done || failed)
                Hoverable(
                  onTap: _process,
                  builder: (hover) {
                    final c = hover ? Tw.primary600 : g.text;
                    return Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(LucideIcons.rotateCcw, size: 16, color: c),
                      const SizedBox(width: 6),
                      Text('Re-process'.tr, style: twText(14, color: c)),
                    ]);
                  },
                ),
              const Spacer(),
              OutlineButton(label: 'Cancel'.tr, onTap: () => Navigator.of(context).pop(false)),
              const SizedBox(width: 12),
              PrimaryButton(
                label: _saving ? 'Saving…'.tr : 'Apply & Save'.tr,
                leading: _saving
                    ? const SpinIcon(size: 16, color: Colors.white)
                    : const Icon(LucideIcons.check, size: 16, color: Colors.white),
                onTap: !done || _saving ? null : _apply,
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.width, required this.color});
  final double width;
  final Color color;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 500),
        width: width,
        height: 6,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(999)),
      );
}

/// `animate-pulse`.
class _Pulse extends StatefulWidget {
  const _Pulse({required this.child});
  final Widget child;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: Tween(begin: 1.0, end: .5).animate(_c), child: widget.child);
}

/// `border-4 border-transparent border-t-primary-600 animate-spin`.
class _SpinningArc extends StatefulWidget {
  const _SpinningArc();

  @override
  State<_SpinningArc> createState() => _SpinningArcState();
}

class _SpinningArcState extends State<_SpinningArc> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
        turns: _c,
        child: const CustomPaint(size: Size(64, 64), painter: _ArcPainter()),
      );
}

class _ArcPainter extends CustomPainter {
  const _ArcPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawArc(
      rect.deflate(2),
      -math.pi * 3 / 4,
      math.pi / 2,
      false,
      Paint()
        ..color = Tw.primary600
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// The transparency checkerboard (#e5e7eb, 8px squares).
class _CheckerPainter extends CustomPainter {
  const _CheckerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFFE5E7EB);
    const s = 8.0;
    for (var y = 0; y * s < size.height; y++) {
      for (var x = 0; x * s < size.width; x++) {
        if ((x + y).isEven) canvas.drawRect(Rect.fromLTWH(x * s, y * s, s, s), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ─────────────────────────────────────────────────────────────────────────────
// Crop Modal
// ─────────────────────────────────────────────────────────────────────────────

/// Resolves true when the cropped image was saved to the library.
Future<bool> showCrop(BuildContext context, MediaItem image) async =>
    await showGalleryOverlay<bool>(context, padding: EdgeInsets.zero, lift: 0, builder: (_) => CropModal(image: image)) ??
    false;

class CropModal extends ConsumerStatefulWidget {
  const CropModal({super.key, required this.image});

  final MediaItem image;

  @override
  ConsumerState<CropModal> createState() => _CropModalState();
}

class _CropModalState extends ConsumerState<CropModal> {
  static const _handle = 10.0;
  static const _aspects = <(String, double?)>[
    (/*tr*/ 'Free', null),
    ('1:1', 1),
    ('16:9', 16 / 9),
    ('4:3', 4 / 3),
    ('3:2', 3 / 2),
  ];

  ui.Image? _img;
  Size _canvas = const Size(300, 300);
  Rect _box = const Rect.fromLTWH(50, 50, 300, 300);
  bool _dragging = false;
  String? _resizing;
  Offset? _start;
  bool _saving = false;
  String? _error;
  String _aspect = 'Free';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _img?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final src = widget.image.thumbnail.isNotEmpty ? widget.image.thumbnail : widget.image.url;
    try {
      final bytes = await ref.read(galleryApiProvider).fetchBytes(src);
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      final img = frame.image;
      final scale = math.min(math.min(700 / img.width, 450 / img.height), 1.0);
      final canvas = Size(img.width * scale, img.height * scale);
      const pad = 40.0;
      setState(() {
        _img = img;
        _canvas = canvas;
        _box = Rect.fromLTWH(pad, pad, canvas.width - pad * 2, canvas.height - pad * 2);
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Failed to load image.'.tr);
    }
  }

  Map<String, Rect> get _handles => {
        'nw': Rect.fromLTWH(_box.left - _handle / 2, _box.top - _handle / 2, _handle, _handle),
        'ne': Rect.fromLTWH(_box.right - _handle / 2, _box.top - _handle / 2, _handle, _handle),
        'sw': Rect.fromLTWH(_box.left - _handle / 2, _box.bottom - _handle / 2, _handle, _handle),
        'se': Rect.fromLTWH(_box.right - _handle / 2, _box.bottom - _handle / 2, _handle, _handle),
      };

  void _down(Offset pos) {
    for (final e in _handles.entries) {
      final r = e.value;
      if (pos.dx >= r.left && pos.dx <= r.right && pos.dy >= r.top && pos.dy <= r.bottom) {
        setState(() {
          _resizing = e.key;
          _start = pos;
        });
        return;
      }
    }
    if (pos.dx > _box.left && pos.dx < _box.right && pos.dy > _box.top && pos.dy < _box.bottom) {
      setState(() {
        _dragging = true;
        _start = pos;
      });
    }
  }

  void _move(Offset pos) {
    if ((!_dragging && _resizing == null) || _start == null) return;
    final dx = pos.dx - _start!.dx, dy = pos.dy - _start!.dy;
    final cw = _canvas.width, ch = _canvas.height;
    var x = _box.left, y = _box.top, w = _box.width, h = _box.height;
    if (_dragging) {
      x = math.max(0.0, math.min(cw - w, x + dx));
      y = math.max(0.0, math.min(ch - h, y + dy));
    } else {
      const min = 30.0;
      final r = _resizing!;
      if (r.contains('e')) w = math.max(min, w + dx);
      if (r.contains('s')) h = math.max(min, h + dy);
      if (r.contains('w')) {
        w = math.max(min, w - dx);
        x += dx;
      }
      if (r.contains('n')) {
        h = math.max(min, h - dy);
        y += dy;
      }
      final ratio = _aspects.firstWhere((a) => a.$1 == _aspect).$2;
      if (ratio != null) h = w / ratio;
    }
    x = math.max(0.0, math.min(cw - w, x));
    y = math.max(0.0, math.min(ch - h, y));
    w = math.min(w, cw - x);
    h = math.min(h, ch - y);
    setState(() {
      _box = Rect.fromLTWH(x, y, w, h);
      _start = pos;
    });
  }

  void _up() => setState(() {
        _dragging = false;
        _resizing = null;
      });

  void _reset() {
    if (_img == null) return;
    const pad = 40.0;
    setState(() => _box = Rect.fromLTWH(pad, pad, _canvas.width - pad * 2, _canvas.height - pad * 2));
  }

  Future<void> _apply() async {
    final img = _img;
    if (img == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final sx = img.width / _canvas.width, sy = img.height / _canvas.height;
      final outW = math.max(1, (_box.width * sx).round()), outH = math.max(1, (_box.height * sy).round());
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawImageRect(
        img,
        Rect.fromLTWH(_box.left * sx, _box.top * sy, _box.width * sx, _box.height * sy),
        Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble()),
        Paint()..filterQuality = FilterQuality.high,
      );
      final out = await recorder.endRecording().toImage(outW, outH);
      final data = await out.toByteData(format: ui.ImageByteFormat.png);
      out.dispose();
      await ref
          .read(galleryApiProvider)
          .upload(UploadSource.bytes(data!.buffer.asUint8List(), 'cropped.png'), type: 'image');
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) setState(() => _error = 'Failed to save cropped image.'.tr);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = G.of(context);
    final loaded = _img != null;
    return Container(
      constraints: BoxConstraints(maxWidth: 896, maxHeight: MediaQuery.sizeOf(context).height * .9),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: g.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: g.border),
        boxShadow: Tw.shadow2xl,
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        GradientHeader(icon: LucideIcons.crop, title: 'Crop Image'.tr, onClose: () => Navigator.of(context).pop(false)),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          decoration: BoxDecoration(color: g.bg, border: Border(bottom: BorderSide(color: g.border))),
          child: Row(children: [
            Text('ASPECT:'.tr, style: twText(12, weight: FontWeight.w600, color: g.text).copyWith(letterSpacing: .6)),
            const SizedBox(width: 8),
            for (final a in _aspects) ...[
              ChipToggle(label: a.$1.tr, active: _aspect == a.$1, onTap: () => setState(() => _aspect = a.$1)),
              const SizedBox(width: 4),
            ],
            const Spacer(),
            Hoverable(
              onTap: _reset,
              builder: (hover) {
                final c = hover ? Tw.primary600 : g.text;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: hover ? g.card : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: g.border),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(LucideIcons.rotateCcw, size: 14, color: c),
                    const SizedBox(width: 6),
                    Text('Reset'.tr, style: twText(12, weight: FontWeight.w500, color: c)),
                  ]),
                );
              },
            ),
          ]),
        ),
        Flexible(
          child: Container(
            color: G.darkBg,
            padding: const EdgeInsets.all(16),
            alignment: Alignment.center,
            child: loaded
                ? FittedBox(
                    fit: BoxFit.scaleDown,
                    child: MouseRegion(
                      cursor: _dragging ? SystemMouseCursors.grabbing : SystemMouseCursors.precise,
                      child: Listener(
                        onPointerDown: (e) => _down(e.localPosition),
                        onPointerMove: (e) => _move(e.localPosition),
                        onPointerUp: (_) => _up(),
                        onPointerCancel: (_) => _up(),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: CustomPaint(size: _canvas, painter: _CropPainter(_img!, _box)),
                        ),
                      ),
                    ),
                  )
                : const SizedBox(
                    width: 300,
                    height: 300,
                    child: Center(child: SpinIcon(size: 32, color: Tw.primary400)),
                  ),
          ),
        ),
        if (_error != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            decoration: BoxDecoration(color: g.bg, border: Border(top: BorderSide(color: g.border))),
            child: Text(_error!, style: twText(14, color: G.accentPink)),
          ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          decoration: BoxDecoration(color: g.card, border: Border(top: BorderSide(color: g.border))),
          child: Row(children: [
            Text('${_box.width.round()} × ${_box.height.round()} px', style: twText(12, color: g.text)),
            const Spacer(),
            OutlineButton(label: 'Cancel'.tr, onTap: () => Navigator.of(context).pop(false)),
            const SizedBox(width: 12),
            PrimaryButton(
              label: 'Apply & Save'.tr,
              leading: _saving
                  ? const SpinIcon(size: 16, color: Colors.white)
                  : const Icon(LucideIcons.check, size: 16, color: Colors.white),
              onTap: !loaded || _saving ? null : _apply,
            ),
          ]),
        ),
      ]),
    );
  }
}

class _CropPainter extends CustomPainter {
  _CropPainter(this.image, this.box);

  final ui.Image image;
  final Rect box;

  @override
  void paint(Canvas canvas, Size size) {
    final full = Offset.zero & size;
    final src = Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());
    final paint = Paint()..filterQuality = FilterQuality.medium;
    canvas.drawImageRect(image, src, full, paint);
    canvas.drawPath(
      Path.combine(PathOperation.difference, Path()..addRect(full), Path()..addRect(box)),
      Paint()..color = const Color(0x80000000),
    );
    canvas.drawRect(
        box,
        Paint()
          ..color = Tw.primary600
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
    final guide = Paint()
      ..color = Colors.white.withValues(alpha: .35)
      ..strokeWidth = 1;
    void dashed(Offset a, Offset b) {
      final len = (b - a).distance;
      final dir = (b - a) / len;
      for (var d = 0.0; d < len; d += 8) {
        canvas.drawLine(a + dir * d, a + dir * math.min(d + 4, len), guide);
      }
    }

    for (var i = 1; i <= 2; i++) {
      final x = box.left + box.width / 3 * i;
      final y = box.top + box.height / 3 * i;
      dashed(Offset(x, box.top), Offset(x, box.bottom));
      dashed(Offset(box.left, y), Offset(box.right, y));
    }
    final handle = Paint()..color = Tw.primary600;
    for (final p in [box.topLeft, box.topRight, box.bottomLeft, box.bottomRight]) {
      canvas.drawRect(Rect.fromCenter(center: p, width: 10, height: 10), handle);
    }
  }

  @override
  bool shouldRepaint(_CropPainter old) => old.box != box || old.image != image;
}

