import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../../core/widgets/popover.dart';
import '../projects/widgets/react_project_card.dart' show Tw, twText;
import '../react_builder/panels/theme_panel.dart' show normalizeHex;
import 'legal_preview.dart';

/// RichTextEditor.jsx fontFamilies: (name, CSS value).
const legalFontFamilies = [
  ('Inter', 'Inter, sans-serif'),
  ('Arial', 'Arial, sans-serif'),
  ('Times New Roman', '"Times New Roman", serif'),
  ('Georgia', 'Georgia, serif'),
  ('Courier New', '"Courier New", monospace'),
  ('Verdana', 'Verdana, sans-serif'),
  ('Helvetica', 'Helvetica, sans-serif'),
  ('Roboto', 'Roboto, sans-serif'),
];

/// InsertElementMenu.jsx INSERTABLE_ELEMENTS: (id, label, icon).
const legalInsertableElements = [
  ('heading', /*tr*/ 'Heading', LucideIcons.heading1),
  ('text', /*tr*/ 'Text', LucideIcons.type),
  ('button', /*tr*/ 'Button', LucideIcons.mousePointerClick),
  ('link', /*tr*/ 'Link', LucideIcons.link2),
  ('list', /*tr*/ 'List', LucideIcons.list),
  ('image', /*tr*/ 'Image', LucideIcons.image),
  ('divider', /*tr*/ 'Divider', LucideIcons.minus),
  ('spacer', /*tr*/ 'Spacer', LucideIcons.moveVertical),
];

/// RichTextEditor.jsx cssColorToHex: null for transparent or unreadable.
String? cssColorToHex(String color) {
  if (color.startsWith('#')) return normalizeHex(color);
  final parts = RegExp(r'\d+(\.\d+)?').allMatches(color).map((m) => double.parse(m[0]!)).toList();
  if (parts.length < 3 || (parts.length >= 4 && parts[3] == 0)) return null;
  return '#${parts.take(3).map((n) => n.round().toRadixString(16).padLeft(2, '0')).join()}';
}

String _familyName(String css) => css.split(',').first.replaceAll(RegExp('["\']'), '').trim();

/// The font the toolbar names for an element.
String legalFontLabel(String family) {
  final name = _familyName(family);
  if (name.isEmpty) return 'Font'.tr;
  return legalFontFamilies.where((f) => f.$1.toLowerCase() == name.toLowerCase()).firstOrNull?.$1 ?? name;
}

/// editorAnchor.js placeFloatingToolbar, as a layout: above the element where
/// there is room, else below it, else pinned to the top; never off the edge.
class LegalToolbarPlacement extends SingleChildLayoutDelegate {
  LegalToolbarPlacement(this.anchor);

  /// The element, in this layout's coordinates.
  final Rect anchor;

  static const _gap = 10.0;
  static const _margin = 8.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.loose(Size(max(0, constraints.maxWidth - _margin * 2), constraints.maxHeight));

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final above = anchor.top - childSize.height - _gap;
    final below = anchor.bottom + _gap;
    final y = above >= _margin ? above : (below + childSize.height <= size.height - _margin ? below : _margin);
    final maxX = size.width - _margin - childSize.width;
    final x = maxX >= _margin ? (anchor.center.dx - childSize.width / 2).clamp(_margin, maxX) : (size.width - childSize.width) / 2;
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(LegalToolbarPlacement old) => old.anchor != anchor;
}

/// RichTextEditor.jsx: the floating formatting toolbar of the selected element.
class LegalEditToolbar extends StatefulWidget {
  const LegalEditToolbar({
    super.key,
    required this.selection,
    required this.onModify,
    required this.onInsertImage,
    required this.onLink,
    required this.onClose,
  });

  final LegalSelection selection;

  /// See [LegalPreviewEditor.modify].
  final void Function(String op, [Object? value]) onModify;
  final VoidCallback onInsertImage;
  final VoidCallback onLink;
  final VoidCallback onClose;

  @override
  State<LegalEditToolbar> createState() => _LegalEditToolbarState();
}

class _LegalEditToolbarState extends State<LegalEditToolbar> {
  late final _size = TextEditingController(text: '${widget.selection.fontSize}');
  final _sizeFocus = FocusNode();

  @override
  void didUpdateWidget(LegalEditToolbar old) {
    super.didUpdateWidget(old);
    final text = '${widget.selection.fontSize}';
    final moved = old.selection.id != widget.selection.id;
    if (_size.text != text && (moved || !_sizeFocus.hasFocus)) _size.text = text;
  }

  @override
  void dispose() {
    _size.dispose();
    _sizeFocus.dispose();
    super.dispose();
  }

  void _setSize(int size) {
    _size.text = '$size';
    widget.onModify('size', size);
  }

  Color get _fg => context.isDark ? AppColors.darkBold : Tw.gray700;

  Widget _button(String tooltip, VoidCallback onTap, Widget child, {EdgeInsets padding = const EdgeInsets.all(8), bool danger = false}) {
    final dark = context.isDark;
    return Semantics(
      button: true,
      label: tooltip,
      child: Hoverable(
        tooltip: tooltip,
        onTap: onTap,
        builder: (h) => Container(
          padding: padding,
          decoration: BoxDecoration(
            color: h
                ? (danger
                    ? (dark ? Tw.red900.withValues(alpha: .3) : Tw.red50)
                    : (dark ? Tw.primary900.withValues(alpha: .3) : Tw.primary50))
                : null,
            borderRadius: BorderRadius.circular(4),
          ),
          child: child,
        ),
      ),
    );
  }

  Widget _icon(String tooltip, IconData icon, VoidCallback onTap, {Color? color, bool danger = false}) =>
      _button(tooltip, onTap, Icon(icon, size: 16, color: color ?? _fg), danger: danger);

  Widget _rule() => Container(
        width: 1,
        height: 24,
        margin: const EdgeInsets.symmetric(horizontal: 4),
        color: context.isDark ? AppColors.darkBorder : Tw.gray200,
      );

  Widget _menu(List<Widget> children) => _card(
        width: 200,
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );

  Widget _card({required Widget child, double? width, EdgeInsets padding = const EdgeInsets.all(8)}) {
    final dark = context.isDark;
    return Container(
      width: width,
      padding: padding,
      decoration: BoxDecoration(
        color: dark ? AppColors.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
        boxShadow: Tw.shadowXl,
      ),
      child: child,
    );
  }

  Widget _menuItem(String label, VoidCallback onTap, {IconData? icon, String? font}) {
    final dark = context.isDark;
    return Hoverable(
      onTap: onTap,
      builder: (h) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        color: h ? (dark ? Tw.primary900.withValues(alpha: .3) : Tw.primary50) : null,
        child: Row(children: [
          if (icon != null) ...[
            Icon(icon, size: 16, color: dark ? Tw.gray400 : Tw.gray500),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(label,
                overflow: TextOverflow.ellipsis, style: twText(14, color: _fg).copyWith(fontFamily: font)),
          ),
        ]),
      ),
    );
  }

  Widget _color(String tooltip, IconData icon, String css, String op, String fallback) {
    final hex = cssColorToHex(css) ?? fallback;
    return Popover(
      anchor: (context, toggle, _) => _button(
        tooltip,
        toggle,
        Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: _fg),
          const SizedBox(height: 2),
          Container(
            width: 16,
            height: 4,
            decoration: BoxDecoration(
              color: _hexColor(hex),
              borderRadius: BorderRadius.circular(2),
              border: Border.all(color: const Color(0x1A000000)),
            ),
          ),
        ]),
        padding: const EdgeInsets.all(6),
      ),
      panel: (context, close) => _card(
        width: 216,
        child: _ColorChoices(
          initial: hex,
          onPick: (value) {
            close();
            widget.onModify(op, value);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final s = widget.selection;
    return Material(
      type: MaterialType.transparency,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: dark ? AppColors.darkCard : Tw.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
          boxShadow: Tw.shadow2xl,
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Popover(
              anchor: (context, toggle, _) => _button(
                'Font Family'.tr,
                toggle,
                SizedBox(
                  width: 84,
                  child: Text(legalFontLabel(s.fontFamily),
                      overflow: TextOverflow.ellipsis, style: twText(14, weight: FontWeight.w500, color: _fg)),
                ),
              ),
              panel: (context, close) => _menu([
                for (final (name, css) in legalFontFamilies)
                  _menuItem(name, () {
                    close();
                    widget.onModify('font', css);
                  }, font: name),
              ]),
            ),
            _rule(),
            _icon('Decrease Font Size'.tr, LucideIcons.minus, () => _setSize(max(8, s.fontSize - 1))),
            SizedBox(
              width: 48,
              child: TextField(
                controller: _size,
                focusNode: _sizeFocus,
                textAlign: TextAlign.center,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: twText(14, color: _fg),
                decoration: InputDecoration(
                  isDense: true,
                  filled: false,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                  border: OutlineInputBorder(borderSide: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray200)),
                  enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray200)),
                ),
                onChanged: (raw) {
                  final value = int.tryParse(raw);
                  if (value != null && value >= 8 && value <= 200) widget.onModify('size', value);
                },
              ),
            ),
            _icon('Increase Font Size'.tr, LucideIcons.plus, () => _setSize(s.fontSize + 1)),
            _rule(),
            _icon('Bold'.tr, LucideIcons.bold, () => widget.onModify('bold')),
            _icon('Italic'.tr, LucideIcons.italic, () => widget.onModify('italic')),
            _icon('Underline'.tr, LucideIcons.underline, () => widget.onModify('underline')),
            _rule(),
            _icon('Align Left'.tr, LucideIcons.alignLeft, () => widget.onModify('left')),
            _icon('Align Center'.tr, LucideIcons.alignCenter, () => widget.onModify('center')),
            _icon('Align Right'.tr, LucideIcons.alignRight, () => widget.onModify('right')),
            _rule(),
            _color('Text Color'.tr, LucideIcons.type, s.color, 'color', '#000000'),
            _color('Background Color'.tr, LucideIcons.highlighter, s.background, 'background', '#ffffff'),
            _icon('Link'.tr, LucideIcons.link, widget.onLink),
            Popover(
              targetAnchor: Alignment.bottomRight,
              followerAnchor: Alignment.topRight,
              anchor: (context, toggle, _) => _button(
                'Insert Element'.tr,
                toggle,
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(LucideIcons.plus, size: 16, color: _fg),
                  const SizedBox(width: 2),
                  Icon(LucideIcons.chevronDown, size: 12, color: dark ? Tw.gray400 : Tw.gray500),
                ]),
              ),
              panel: (context, close) => _menu([
                for (final (id, label, icon) in legalInsertableElements)
                  _menuItem(label.tr, () {
                    close();
                    id == 'image' ? widget.onInsertImage() : widget.onModify('insert', id);
                  }, icon: icon),
              ]),
            ),
            _icon('Duplicate'.tr, LucideIcons.copy, () => widget.onModify('duplicate')),
            _icon('Delete'.tr, LucideIcons.trash2, () => widget.onModify('delete'), color: Tw.red600, danger: true),
            _rule(),
            _icon('Close'.tr, LucideIcons.x, widget.onClose),
          ]),
        ),
      ),
    );
  }
}

Color _hexColor(String hex) => Color(0xFF000000 | (int.tryParse(hex.replaceFirst('#', ''), radix: 16) ?? 0));

/// The web opens the browser's colour input; here swatches and a hex box.
class _ColorChoices extends StatefulWidget {
  const _ColorChoices({required this.initial, required this.onPick});

  final String initial;
  final ValueChanged<String> onPick;

  @override
  State<_ColorChoices> createState() => _ColorChoicesState();
}

class _ColorChoicesState extends State<_ColorChoices> {
  late final _hex = TextEditingController(text: widget.initial);

  static const _swatches = [
    '#000000', '#374151', '#6b7280', '#9ca3af', '#e5e7eb', '#ffffff', //
    '#dc2626', '#ea580c', '#d97706', '#facc15', '#16a34a', '#0d9488', //
    '#0891b2', '#2563eb', '#4f46e5', '#7c3aed', '#c026d3', '#db2777',
  ];

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  void _submit(String raw) {
    final value = normalizeHex(raw);
    if (value != null) widget.onPick(value);
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final border = dark ? AppColors.darkBorder : Tw.gray200;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final hex in _swatches)
          Hoverable(
            tooltip: hex,
            onTap: () => widget.onPick(hex),
            builder: (h) => Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: _hexColor(hex),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: h ? Tw.primary600 : border),
              ),
            ),
          ),
      ]),
      const SizedBox(height: 8),
      Material(
        type: MaterialType.transparency,
        child: TextField(
          controller: _hex,
          style: twText(13, color: dark ? AppColors.darkBold : Tw.gray700),
          decoration: InputDecoration(
            isDense: true,
            filled: false,
            hintText: '#000000',
            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            border: OutlineInputBorder(borderSide: BorderSide(color: border)),
            enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: border)),
          ),
          onSubmitted: _submit,
        ),
      ),
    ]);
  }
}
