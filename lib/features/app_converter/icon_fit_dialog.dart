import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../projects/widgets/react_project_card.dart' show SpinIcon, Tw, TwButton, WoxeloDialogBusy, showWoxeloDialog, twText;
import 'app_converter_api.dart';

/// IconFitDialog.jsx: making a picked image into an app icon before it's
/// uploaded. The backend only takes a square icon of at least 512 × 512 and
/// recommends 1024 × 1024, so a picture that isn't square is shown both ways,
/// cropped to its middle or fitted whole on the icon's background colour, and
/// the chosen one is drawn at 1024 × 1024 and sent. A square picture of 512 or
/// more goes as it is.
const iconSize = 1024;
const _minSize = 512;

/// What went wrong with a picked image, in words for the person.
class IconProblem implements Exception {
  const IconProblem(this.message);
  final String message;

  @override
  String toString() => message;
}

/// A picked image that isn't ready as an icon yet.
class PendingIcon {
  const PendingIcon({required this.file, required this.image});

  final PickedUpload file;
  final ui.Image image;
}

/// checkIcon: null when the file can go to the backend as it is.
Future<PendingIcon?> checkIcon(PickedUpload file) async {
  ui.Image image;
  try {
    final codec = await ui.instantiateImageCodec(file.bytes);
    image = (await codec.getNextFrame()).image;
  } catch (_) {
    throw IconProblem('That file could not be read as an image.'.tr);
  }
  if (image.width == image.height && image.width >= _minSize) {
    image.dispose();
    return null;
  }
  return PendingIcon(file: file, image: image);
}

/// drawIcon: [mode] is 'crop' or 'fit'.
Future<Uint8List> drawIcon(ui.Image image, String mode, Color background) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final w = image.width.toDouble(), h = image.height.toDouble();
  const full = Rect.fromLTWH(0, 0, iconSize * 1.0, iconSize * 1.0);
  final paint = Paint()..filterQuality = FilterQuality.high;
  if (mode == 'crop') {
    final side = math.min(w, h);
    canvas.drawImageRect(image, Rect.fromLTWH((w - side) / 2, (h - side) / 2, side, side), full, paint);
  } else {
    canvas.drawRect(full, Paint()..color = background);
    final scale = iconSize / math.max(w, h);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, w, h),
      Rect.fromLTWH((iconSize - w * scale) / 2, (iconSize - h * scale) / 2, w * scale, h * scale),
      paint,
    );
  }
  final drawn = await recorder.endRecording().toImage(iconSize, iconSize);
  final data = await drawn.toByteData(format: ui.ImageByteFormat.png);
  drawn.dispose();
  if (data == null) throw IconProblem('The icon could not be made.'.tr);
  return data.buffer.asUint8List();
}

/// Opens the dialog; [onUse] uploads the made icon.
Future<void> showIconFitDialog(
  BuildContext context, {
  required PendingIcon pending,
  required Color background,
  required Future<void> Function(PickedUpload file) onUse,
  required void Function(String message) onError,
}) => showWoxeloDialog<void>(
  context,
  barrierColor: const Color(0x80000000),
  builder: (_) => IconFitDialog(pending: pending, background: background, onUse: onUse, onError: onError),
);

class IconFitDialog extends StatefulWidget {
  const IconFitDialog({super.key, required this.pending, required this.background, required this.onUse, required this.onError});

  final PendingIcon pending;
  final Color background;
  final Future<void> Function(PickedUpload file) onUse;
  final void Function(String message) onError;

  @override
  State<IconFitDialog> createState() => _IconFitDialogState();
}

class _IconFitDialogState extends State<IconFitDialog> {
  String _mode = 'crop';
  bool _working = false;

  /// After the closing fade, which still draws it.
  @override
  void dispose() {
    widget.pending.image.dispose();
    super.dispose();
  }

  Future<void> _use() async {
    setState(() => _working = true);
    WoxeloDialogBusy.of(context)?.value = true;
    try {
      final bytes = await drawIcon(widget.pending.image, _mode, widget.background);
      final base = widget.pending.file.name.replaceFirst(RegExp(r'\.[^.]+$'), '');
      await widget.onUse(PickedUpload(name: '${base.isEmpty ? 'icon' : base}-$iconSize.png', bytes: bytes));
      if (mounted) {
        WoxeloDialogBusy.of(context)?.value = false;
        Navigator.of(context).pop();
      }
    } catch (_) {
      widget.onError('The icon could not be made.'.tr);
    } finally {
      if (mounted) {
        WoxeloDialogBusy.of(context)?.value = false;
        setState(() => _working = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final image = widget.pending.image;
    final small = math.min(image.width, image.height) < _minSize;
    return Container(
      width: 448,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: dark ? AppColors.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: Tw.shadow2xl,
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text('Make it a square icon'.tr, style: twText(16, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900))),
          Hoverable(
            tooltip: 'Cancel'.tr,
            onTap: () => Navigator.of(context).maybePop(),
            builder: (h) => Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(color: h ? (dark ? Tw.gray800 : Tw.gray100) : null, borderRadius: BorderRadius.circular(8)),
              child: const Icon(LucideIcons.x, size: 16, color: Tw.gray500),
            ),
          ),
        ]),
        const SizedBox(height: 4),
        Text(
          'App icons have to be square. This image is {width} × {height}, so choose how to fit it. '
                  'It will be saved at {size} × {size}.'
              .trf({'width': image.width, 'height': image.height, 'size': iconSize}),
          style: twText(12, color: dark ? Tw.gray400 : Tw.gray500),
        ),
        const SizedBox(height: 16),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: _option('crop', 'Crop to square'.tr, 'Keeps the middle. Good for photos.'.tr, false, dark)),
          const SizedBox(width: 12),
          Expanded(child: _option('fit', 'Fit inside'.tr, 'Keeps all of it, on the icon background colour. Good for logos.'.tr, true, dark)),
        ]),
        if (small) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: dark ? Tw.amber900.withValues(alpha: .2) : Tw.amber50, borderRadius: BorderRadius.circular(8)),
            child: Text(
              'This image is smaller than {size} pixels on one side, so the icon may look soft. A larger image works better.'
                  .trf({'size': _minSize}),
              style: twText(12, color: dark ? Tw.amber200 : Tw.amber900),
            ),
          ),
        ],
        const SizedBox(height: 20),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TwButton(
            onTap: _working ? null : () => Navigator.of(context).maybePop(),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            border: dark ? Tw.gray600 : Tw.gray300,
            hoverColor: dark ? Tw.gray800 : Tw.gray50,
            child: Text('Cancel'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.gray200 : Tw.gray700)),
          ),
          const SizedBox(width: 8),
          TwButton(
            onTap: _working ? null : () => unawaited(_use()),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: Tw.primary600,
            hoverColor: Tw.primary700,
            disabledOpacity: .6,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (_working) ...[const SpinIcon(size: 16, color: Tw.white), const SizedBox(width: 6)],
              Text('Use this icon'.tr, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
            ]),
          ),
        ]),
      ]),
    );
  }

  Widget _option(String key, String title, String detail, bool fit, bool dark) {
    final on = _mode == key;
    return Semantics(
      button: true,
      selected: on,
      child: Hoverable(
        onTap: () => setState(() => _mode = key),
        builder: (h) => Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: on ? (dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50) : null,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: on ? Tw.primary500 : (h ? Tw.gray300 : (dark ? AppColors.darkBorder : Tw.gray200))),
          ),
          child: Column(children: [
            Container(
              width: 112,
              height: 112,
              decoration: BoxDecoration(
                color: fit ? widget.background : null,
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: const Color(0x1A000000)),
              ),
              clipBehavior: Clip.antiAlias,
              child: RawImage(image: widget.pending.image, fit: fit ? BoxFit.contain : BoxFit.cover),
            ),
            const SizedBox(height: 8),
            Text(title, textAlign: TextAlign.center, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
            const SizedBox(height: 4),
            Text(detail, textAlign: TextAlign.center, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
          ]),
        ),
      ),
    );
  }
}
