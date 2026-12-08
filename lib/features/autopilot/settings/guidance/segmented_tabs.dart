import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/hoverable.dart';
import '../../../projects/widgets/react_project_card.dart' show Tw, twText;

class SegmentedTabOption {
  const SegmentedTabOption({required this.value, required this.label});

  final String value;
  final String label;
}

/// ui/SegmentedTabs.jsx: a quiet row of tabs. The selected one gets a soft
/// filled shape, the rest are plain text. Wraps rather than scrolls.
class SegmentedTabs extends StatelessWidget {
  const SegmentedTabs({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.semanticLabel,
  });

  final List<SegmentedTabOption> options;
  final String value;
  final ValueChanged<String> onChanged;

  /// ariaLabel on the tablist.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    if (options.isEmpty) return const SizedBox.shrink();
    final dark = context.isDark;
    return Semantics(
      container: true,
      label: semanticLabel,
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final option in options)
            Semantics(
              selected: option.value == value,
              button: true,
              child: Hoverable(
                onTap: () => onChanged(option.value),
                builder: (h) {
                  final active = option.value == value;
                  final Color? bg = active
                      ? (dark ? AppColors.darkPage : Tw.gray100)
                      : (h ? (dark ? AppColors.darkPage.withValues(alpha: .6) : Tw.gray50) : null);
                  final fg = active || h ? (dark ? Tw.white : Tw.gray900) : (dark ? Tw.gray400 : Tw.gray600);
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
                    child: Text(option.label,
                        style: twText(14, weight: active ? FontWeight.w600 : FontWeight.w500, color: fg)),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
