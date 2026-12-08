import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../builder/builder_modes.dart';

/// Port of builder-launcher/BuilderTypeChips.jsx — the type pills under the
/// prompt box. Picking one selects the type (the caller also drops that type's
/// prefill into the composer). Only the first [collapsedCount] show until the
/// user expands the list. Renders nothing when [types] is empty.
class BuilderTypeChips extends StatefulWidget {
  const BuilderTypeChips({
    super.key,
    required this.types,
    this.selected,
    this.onSelect,
    this.disabled = false,
  });

  /// How many pills are visible before "Show All".
  static const collapsedCount = 5;

  final List<BuilderTypeChip> types;
  final String? selected;
  final ValueChanged<String>? onSelect;
  final bool disabled;

  @override
  State<BuilderTypeChips> createState() => _BuilderTypeChipsState();
}

/// Tailwind's default `transition`: 150ms cubic-bezier(0.4, 0, 0.2, 1).
const _tDuration = Duration(milliseconds: 150);
const _tCurve = Cubic(0.4, 0, 0.2, 1);

class _BuilderTypeChipsState extends State<BuilderTypeChips> {
  bool _showAll = false;

  @override
  Widget build(BuildContext context) {
    final types = widget.types;
    if (types.isEmpty) return const SizedBox.shrink();
    final dark = context.isDark;
    final base = Theme.of(context).textTheme.bodyMedium!;
    final label = base.copyWith(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w500);
    final visible = _showAll ? types : types.take(BuilderTypeChips.collapsedCount).toList();

    // space-y-2
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // flex flex-wrap justify-center gap-2
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final type in visible)
              _Pressable(
                disabled: widget.disabled,
                onTap: () => widget.onSelect?.call(type.id),
                builder: (hover) {
                  final isSelected = widget.selected == type.id;
                  final (bg, border, fg) = isSelected
                      ? (AppColors.primary, AppColors.primary, Colors.white)
                      : dark
                          ? (hover ? AppColors.gray700 : AppColors.gray800, AppColors.gray800, AppColors.gray300)
                          : (hover ? AppColors.gray50 : Colors.white, AppColors.gray200, AppColors.gray700);
                  // px-2.5 py-1 rounded-full border gap-1.5
                  return AnimatedContainer(
                    duration: _tDuration,
                    curve: _tCurve,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(9999),
                      border: Border.all(color: border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(type.icon, size: 14, color: fg),
                        const SizedBox(width: 6),
                        Text(type.label.tr, maxLines: 1, softWrap: false, style: label.copyWith(color: fg)),
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
        if (types.length > BuilderTypeChips.collapsedCount) ...[
          const SizedBox(height: 8),
          Center(
            child: _Pressable(
              disabled: widget.disabled,
              onTap: () => setState(() => _showAll = !_showAll),
              builder: (hover) {
                final fg = dark ? AppColors.gray300 : AppColors.gray700;
                final bg = dark
                    ? (hover ? AppColors.gray700 : AppColors.gray800)
                    : (hover ? AppColors.gray50 : Colors.white);
                // px-2.5 py-1 rounded-lg text-xs font-medium; light adds a border
                return AnimatedContainer(
                  duration: _tDuration,
                  curve: _tCurve,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(8),
                    border: dark ? null : Border.all(color: AppColors.gray200),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(_showAll ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 16, color: fg),
                      const SizedBox(width: 6),
                      Text(
                        _showAll ? 'Show Less'.tr : 'Show All ({count})'.trf({'count': types.length}),
                        style: label.copyWith(color: fg),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

/// A button with `hover:scale-105 disabled:opacity-50 disabled:cursor-not-allowed`.
class _Pressable extends StatelessWidget {
  const _Pressable({required this.disabled, required this.onTap, required this.builder});

  final bool disabled;
  final VoidCallback onTap;
  final Widget Function(bool hover) builder;

  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: disabled ? SystemMouseCursors.forbidden : MouseCursor.defer,
        child: Opacity(
          opacity: disabled ? 0.5 : 1,
          child: Hoverable(
            onTap: disabled ? null : onTap,
            builder: (hover) {
              final h = hover && !disabled;
              return AnimatedScale(
                scale: h ? 1.05 : 1,
                duration: _tDuration,
                curve: _tCurve,
                child: builder(h),
              );
            },
          ),
        ),
      );
}
