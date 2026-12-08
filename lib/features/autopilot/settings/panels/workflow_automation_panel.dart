import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/i18n/i18n.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/theme_controller.dart';
import '../../../../core/widgets/form_widgets.dart' show showToast;
import '../../../home/composer/builder_models.dart';
import '../../../projects/widgets/react_project_card.dart' show Tw, twText;
import '../../autopilot_api.dart';
import '../hover_flyout.dart';
import '../settings_panel.dart';
import '../workflow/ai_model_row.dart';
import '../workflow/ai_model_settings.dart';

/// Stored in [chatModeKey] when a specific model has been chosen for chat.
const _pinned = 'pinned';

/// workflow-automation/WorkflowAutomationPanel.jsx: AI models — the model
/// used for chat, and the one automations will run on.
///
/// Chat is a view onto the shared builder model (every composer's pill), so
/// pinning one here moves the pill and vice versa; it is also saved to the
/// open autopilot (POST /autopilots/{id}/model). Automatic stores only the
/// mode and sends nothing. Automations is remembered locally; nothing reads
/// it yet, as the note under the section says.
class WorkflowAutomationPanel extends ConsumerStatefulWidget {
  const WorkflowAutomationPanel({super.key, required this.args});

  final SettingsPanelArgs args;

  @override
  ConsumerState<WorkflowAutomationPanel> createState() => _WorkflowAutomationPanelState();
}

class _WorkflowAutomationPanelState extends ConsumerState<WorkflowAutomationPanel> {
  late String _chatMode;
  late String _automationsModel;

  SharedPreferences? _prefs() => ref.read(sharedPreferencesProvider);

  @override
  void initState() {
    super.initState();
    // Read once on mount: this panel lives only while the flyout is open.
    _chatMode = readModelSetting(_prefs, chatModeKey, automaticModel);
    _automationsModel = readModelSetting(_prefs, automationsModeKey, automaticModel);
  }

  /// useAutopilotModel's setModel: local first (moves every pill now), then
  /// the record, not awaited. A failed save toasts; the choice stays.
  void _setModel(String id) {
    ref.read(builderModelProvider.notifier).set(id);
    warnAboutModelCost(context, id);
    final autopilotId = widget.args.autopilotId;
    if (autopilotId == null || '$autopilotId'.isEmpty) {
      debugPrint('[Autopilot] No autopilot to save the model to: $id');
      return;
    }
    // Toasts outlive the panel: aim them at the navigator.
    final toastContext = Navigator.of(context).context;
    unawaited(() async {
      try {
        await ref.read(autopilotApiProvider).updateModel(autopilotId, id);
      } on ApiException catch (e) {
        if (toastContext.mounted) showToast(toastContext, e.message, error: true);
      }
    }());
  }

  void _chatChanged(String next) {
    if (next == automaticModel) {
      setState(() => _chatMode = automaticModel);
      writeModelSetting(_prefs, chatModeKey, automaticModel);
      return;
    }
    setState(() => _chatMode = _pinned);
    writeModelSetting(_prefs, chatModeKey, _pinned);
    _setModel(next);
  }

  void _automationsChanged(String next) {
    setState(() => _automationsModel = next);
    writeModelSetting(_prefs, automationsModeKey, next);
    warnAboutModelCost(context, next);
  }

  @override
  Widget build(BuildContext context) {
    final model = ref.watch(builderModelProvider);
    final chatValue = _chatMode == _pinned ? model : automaticModel;
    final dark = context.isDark;
    final divider = Divider(height: 1, thickness: 1, color: dark ? AppColors.darkBorder : Tw.gray100);

    return FlyoutPanel(
      title: 'Workflow Automation'.tr,
      subtitle: 'How your agent runs the work you hand it'.tr,
      onClose: widget.args.onClose,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Flexible(
            child: Text('AI models'.tr,
                style: twText(15, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900, lineHeight: 22.5)),
          ),
          const SizedBox(width: 8),
          // The choice is the builder's model, everywhere — not this agent's.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: dark ? const Color(0xFF431407).withValues(alpha: .4) : const Color(0xFFFFF7ED),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text('Builder'.tr,
                style: twText(12,
                    weight: FontWeight.w500, color: dark ? const Color(0xFFFDBA74) : const Color(0xFF9A3412))),
          ),
        ]),
        const SizedBox(height: 4),
        Text(
          'Choose models for chat and automations, or keep them on Automatic to pick the best one for each task.'.tr,
          style: twText(14, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 22.75),
        ),
        const SizedBox(height: 8),
        AiModelRow(role: aiModelRoles[0], value: chatValue, onChanged: _chatChanged, onOpen: widget.args.onPin),
        divider,
        AiModelRow(
            role: aiModelRoles[1], value: _automationsModel, onChanged: _automationsChanged, onOpen: widget.args.onPin),
        const SizedBox(height: 16),
        Text(
          "Chat takes effect on your next message. Scheduled automations aren't running yet — that choice is "
          'saved and applied once they are.'.tr,
          style: twText(12, color: dark ? Tw.gray500 : Tw.gray400, lineHeight: 19.5),
        ),
      ]),
    );
  }
}
