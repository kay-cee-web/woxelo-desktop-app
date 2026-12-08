import 'package:flutter/material.dart';

import '../../../../core/i18n/i18n.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../projects/widgets/react_project_card.dart' show Tw, twText;
import 'ai_model_settings.dart';
import '../../../home/composer/composer_pill_dropdown.dart';

/// workflow-automation/AiModelRow.jsx: one thing a model is chosen for — its
/// name, what it is used for, and the picker beside them.
class AiModelRow extends StatelessWidget {
  const AiModelRow({super.key, required this.role, required this.value, required this.onChanged, this.onOpen});

  final AiModelRole role;

  /// The selected option id, or [automaticModel].
  final String value;
  final ValueChanged<String> onChanged;

  /// Kept for callers; the flyout now pins itself when the menu opens.
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(role.label.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
            const SizedBox(height: 2),
            Text(role.detail.tr, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 22.75)),
          ]),
        ),
        const SizedBox(width: 16),
        // Fixed, so the two rows' selects line up whatever is picked.
        SizedBox(
          width: 168,
          // The shared select. Inside the flyout its menu joins the flyout's
          // tap group and pins it (PopoverHost), so picking never closes it.
          child: ComposerPillDropdown(
            options: aiModelOptions,
            value: value,
            onChanged: onChanged,
            variant: ComposerDropdownVariant.field,
            menuPlacement: ComposerMenuPlacement.down,
            semanticLabel: 'Choose the model used for {role}'.trf({'role': role.label.tr.toLowerCase()}),
          ),
        ),
      ]),
    );
  }
}
