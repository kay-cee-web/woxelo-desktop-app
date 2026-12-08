import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/popover.dart';
import 'builder_models.dart';

/// Dropdowns/ComposerPillDropdown.jsx — the small selector at the bottom-left
/// of the prompt box (AI model on the generating modes, platform on App
/// Converter).
///
/// Options carrying a `group` render as an accordion: one header per provider,
/// only the group holding the current selection open. Ungrouped options render
/// as a plain list.
enum ComposerDropdownVariant {
  /// Bare text and a chevron, for a composer row.
  pill,

  /// A bordered select that fills its container, for a settings row.
  field,
}

enum ComposerMenuPlacement { up, down }

class ComposerPillDropdown extends StatefulWidget {
  const ComposerPillDropdown({
    super.key,
    required this.options,
    required this.value,
    this.onChanged,
    this.triggerLabel,
    this.disabled = false,
    this.compact = false,
    this.variant = ComposerDropdownVariant.pill,
    this.menuPlacement = ComposerMenuPlacement.up,
    this.semanticLabel,
  });

  final List<ComposerOption> options;
  final String? value;
  final ValueChanged<String>? onChanged;

  /// Fixed text for the closed pill, e.g. 'Model'. Null shows the selected label.
  final String? triggerLabel;
  final bool disabled;

  /// Shorter pill (h-7) for tight composer rows.
  final bool compact;
  final ComposerDropdownVariant variant;

  /// The preferred side; flips when that side has no usable room.
  final ComposerMenuPlacement menuPlacement;
  final String? semanticLabel;

  @override
  State<ComposerPillDropdown> createState() => _ComposerPillDropdownState();
}

class _ComposerPillDropdownState extends State<ComposerPillDropdown> {
  static const _gap = 8.0;
  static const _edge = 8.0;
  static const _menuMax = 280.0;
  static const _menuMin = 160.0;
  static const _pillMinWidth = 176.0;

  final _popover = GlobalKey<PopoverState>();
  final _triggerKey = GlobalKey();

  bool _open = false;

  /// null = whichever group holds the selection; '' = the user collapsed it.
  String? _openGroup;
  bool _up = true;
  double _maxHeight = _menuMax;
  double _triggerWidth = 0;

  bool get _isField => widget.variant == ComposerDropdownVariant.field;

  @override
  void initState() {
    super.initState();
    _up = widget.menuPlacement == ComposerMenuPlacement.up;
  }

  @override
  void didUpdateWidget(ComposerPillDropdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A composer that goes busy mid-selection closes the menu.
    if (widget.disabled && _open) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _popover.currentState?.close());
    }
  }

  /// Measure the trigger, put the menu on the side with room, cap its height.
  void _place() {
    final box = _triggerKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final top = box.localToGlobal(Offset.zero).dy;
    final bottom = top + box.size.height;
    final viewport = MediaQuery.sizeOf(context).height;
    final above = top - _gap - _edge;
    final below = viewport - bottom - _gap - _edge;
    final preferUp = widget.menuPlacement == ComposerMenuPlacement.up;
    final preferred = preferUp ? above : below;
    final other = preferUp ? below : above;
    final keep = preferred >= _menuMin || preferred >= other;
    _up = keep ? preferUp : !preferUp;
    _maxHeight = math.max(_menuMin, math.min(_menuMax, _up ? above : below));
    _triggerWidth = box.size.width;
  }

  void _toggle(VoidCallback toggle) {
    if (widget.disabled) return;
    if (!_open) {
      // Reopening starts on the group holding the current selection.
      _openGroup = null;
      _place();
      setState(() {});
    }
    toggle();
  }

  void _select(String id, VoidCallback close) {
    close();
    if (id != widget.value) {
      debugPrint('[Builder] selection set to $id');
      widget.onChanged?.call(id);
    }
  }

  List<({String name, List<ComposerOption> options})> _groups() {
    final byName = <String, List<ComposerOption>>{};
    for (final option in widget.options) {
      byName.putIfAbsent(option.group ?? '', () => []).add(option);
    }
    return [for (final e in byName.entries) (name: e.key, options: e.value)];
  }

  @override
  Widget build(BuildContext context) {
    if (widget.options.isEmpty) return const SizedBox.shrink();
    final selected =
        widget.options.firstWhere((o) => o.id == widget.value, orElse: () => widget.options.first);

    return Popover(
      key: _popover,
      targetAnchor: _up ? Alignment.topLeft : Alignment.bottomLeft,
      followerAnchor: _up ? Alignment.bottomLeft : Alignment.topLeft,
      offset: Offset(0, _up ? -_gap : _gap),
      onOpenChanged: (open) => setState(() => _open = open),
      anchor: (context, toggle, open) => KeyedSubtree(
        key: _triggerKey,
        child: _isField
            ? _FieldTrigger(
                option: selected,
                open: open && !widget.disabled,
                disabled: widget.disabled,
                onTap: () => _toggle(toggle),
                semanticLabel: widget.semanticLabel,
              )
            : _PillTrigger(
                label: widget.triggerLabel ?? selected.label.tr,
                open: open && !widget.disabled,
                disabled: widget.disabled,
                compact: widget.compact,
                onTap: () => _toggle(toggle),
                semanticLabel: widget.semanticLabel,
              ),
      ),
      panel: (context, close) => _menu(context, selected, close),
    );
  }

  Widget _menu(BuildContext context, ComposerOption selected, VoidCallback close) {
    final dark = context.isDark;
    final groups = _groups();
    final expandedGroup = _openGroup ?? selected.group ?? '';
    final minWidth = math.max(_triggerWidth, _isField ? 0.0 : _pillMinWidth);

    final children = <Widget>[];
    for (var gi = 0; gi < groups.length; gi++) {
      final group = groups[gi];
      if (group.name.isEmpty) {
        children.addAll(group.options.map((o) => _row(o, false, close)));
        continue;
      }
      final isExpanded = expandedGroup == group.name;
      final holdsSelection = group.options.any((o) => o.id == widget.value);
      final last = gi == groups.length - 1;
      children.add(DecoratedBox(
        decoration: BoxDecoration(
          border: last
              ? null
              : Border(
                  bottom: BorderSide(color: dark ? AppColors.gray700.withValues(alpha: 0.7) : AppColors.gray100),
                ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _GroupHeader(
              name: group.name,
              icon: group.options.first.icon,
              count: group.options.length,
              expanded: isExpanded,
              showDot: !isExpanded && holdsSelection,
              onTap: () => setState(() => _openGroup = isExpanded ? '' : group.name),
            ),
            if (isExpanded)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [for (final o in group.options) _row(o, true, close)],
                ),
              ),
          ],
        ),
      ));
    }

    return Container(
      constraints: BoxConstraints(minWidth: minWidth, maxHeight: _maxHeight),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark ? AppColors.gray800 : Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: dark ? AppColors.gray700 : AppColors.gray200),
        // shadow-xl
        boxShadow: const [
          BoxShadow(color: Color(0x1A000000), blurRadius: 25, offset: Offset(0, 20), spreadRadius: -5),
          BoxShadow(color: Color(0x1A000000), blurRadius: 10, offset: Offset(0, 8), spreadRadius: -6),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: IntrinsicWidth(
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
      ),
    );
  }

  Widget _row(ComposerOption option, bool indented, VoidCallback close) => _OptionRow(
        key: ValueKey(option.id),
        option: option,
        indented: indented,
        selected: option.id == widget.value,
        onTap: () => _select(option.id, close),
      );
}

const _xs = TextStyle(fontSize: 12, height: 16 / 12);

class _PillTrigger extends StatelessWidget {
  const _PillTrigger({
    required this.label,
    required this.open,
    required this.disabled,
    required this.compact,
    required this.onTap,
    this.semanticLabel,
  });

  final String label;
  final bool open;
  final bool disabled;
  final bool compact;
  final VoidCallback onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    Widget body(bool hover) {
      final color = dark
          ? (hover && !disabled ? AppColors.gray200 : AppColors.gray400)
          : (hover && !disabled ? AppColors.gray700 : AppColors.gray500);
      return Opacity(
        opacity: disabled ? 0.5 : 1,
        child: Container(
          height: compact ? 28 : 36,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _xs.copyWith(fontWeight: FontWeight.w500, color: color)),
              ),
              SizedBox(width: compact ? 4 : 6),
              AnimatedRotation(
                turns: open ? 0.5 : 0,
                duration: const Duration(milliseconds: 200),
                child: Icon(LucideIcons.chevronDown, size: 14, color: color),
              ),
            ],
          ),
        ),
      );
    }

    return Semantics(
      button: true,
      label: semanticLabel,
      expanded: open,
      child: disabled
          ? MouseRegion(cursor: SystemMouseCursors.forbidden, child: body(false))
          : Hoverable(onTap: onTap, builder: body),
    );
  }
}

class _FieldTrigger extends StatelessWidget {
  const _FieldTrigger({
    required this.option,
    required this.open,
    required this.disabled,
    required this.onTap,
    this.semanticLabel,
  });

  final ComposerOption option;
  final bool open;
  final bool disabled;
  final VoidCallback onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    Widget body(bool hover) {
      final h = hover && !disabled;
      return Opacity(
        opacity: disabled ? 0.5 : 1,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: dark ? AppColors.darkCard : Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: dark
                  ? (h ? AppColors.gray500 : AppColors.darkBorder)
                  : (h ? AppColors.gray400 : AppColors.gray300),
            ),
          ),
          child: Row(
            children: [
              if (option.icon != null) ...[
                Icon(option.icon, size: 16, color: AppColors.primary500),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  option.label.tr,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    height: 20 / 14,
                    fontWeight: FontWeight.w500,
                    color: dark ? Colors.white : AppColors.gray900,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              AnimatedRotation(
                turns: open ? 0.5 : 0,
                duration: const Duration(milliseconds: 200),
                child: const Icon(LucideIcons.chevronDown, size: 14, color: AppColors.gray400),
              ),
            ],
          ),
        ),
      );
    }

    return Semantics(
      button: true,
      label: semanticLabel,
      expanded: open,
      child: disabled
          ? MouseRegion(cursor: SystemMouseCursors.forbidden, child: body(false))
          : Hoverable(onTap: onTap, builder: body),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({
    required this.name,
    required this.icon,
    required this.count,
    required this.expanded,
    required this.showDot,
    required this.onTap,
  });

  final String name;
  final IconData? icon;
  final int count;
  final bool expanded;
  final bool showDot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final faint = dark ? AppColors.gray500 : AppColors.gray400;
    return Hoverable(
      onTap: onTap,
      builder: (hover) => Container(
        color: hover ? (dark ? AppColors.gray700 : AppColors.gray50) : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            AnimatedRotation(
              turns: expanded ? 0.25 : 0,
              duration: const Duration(milliseconds: 200),
              child: Icon(LucideIcons.chevronRight, size: 14, color: faint),
            ),
            const SizedBox(width: 8),
            if (icon != null) ...[
              Icon(icon, size: 14, color: AppColors.primary500),
              const SizedBox(width: 8),
            ],
            Text(name,
                style: _xs.copyWith(
                    fontWeight: FontWeight.w600, color: dark ? AppColors.gray200 : AppColors.gray700)),
            if (showDot) ...[
              const SizedBox(width: 8),
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
              ),
            ],
            const Spacer(),
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text('$count',
                  style: TextStyle(fontSize: 10, height: 16 / 10, fontWeight: FontWeight.w500, color: faint)),
            ),
          ],
        ),
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    super.key,
    required this.option,
    required this.indented,
    required this.selected,
    required this.onTap,
  });

  final ComposerOption option;
  final bool indented;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Semantics(
      selected: selected,
      child: Hoverable(
        onTap: onTap,
        builder: (hover) {
          final bg = hover
              ? (dark ? AppColors.gray700 : AppColors.gray50)
              : selected
                  ? (dark ? AppColors.gray700.withValues(alpha: 0.6) : AppColors.gray50)
                  : Colors.transparent;
          return Container(
            color: bg,
            padding: EdgeInsets.fromLTRB(indented ? 28 : 12, 8, 12, 8),
            child: Row(
              children: [
                if (option.icon != null) ...[
                  Icon(option.icon, size: 14, color: AppColors.primary500),
                  const SizedBox(width: 8),
                ],
                Text(option.label.tr,
                    style: _xs.copyWith(
                        fontWeight: FontWeight.w500, color: dark ? AppColors.gray200 : AppColors.gray700)),
                if (option.badge != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: dark ? const Color(0xFF064E3B).withValues(alpha: 0.4) : AppColors.emerald100,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      option.badge!.tr,
                      style: TextStyle(
                        fontSize: 10,
                        height: 16 / 10, // inherits the row's text-xs leading
                        fontWeight: FontWeight.w600,
                        color: dark ? const Color(0xFF6EE7B7) : AppColors.emerald700,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                if (selected)
                  const Padding(
                    padding: EdgeInsets.only(left: 8),
                    child: Icon(LucideIcons.check, size: 14, color: AppColors.primary),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
