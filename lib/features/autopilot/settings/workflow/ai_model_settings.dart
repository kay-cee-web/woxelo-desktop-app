import 'package:flutter/foundation.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../home/composer/builder_models.dart';

/// workflow-automation/aiModelSettings.js: the two things a model can be
/// chosen for, the options each offers, and where those choices are kept.
///
/// "Automatic" lives here, not in [builderModels]: every id there is a real
/// API model string, and `automatic` is the absence of a pinned choice.

/// AUTOMATIC: not a model id — "let Woxelo choose per task".
const automaticModel = 'automatic';

/// AUTOMATIC_OPTION: ungrouped, so it sits above the provider accordions.
const automaticModelOption = ComposerOption(id: automaticModel, label: /*tr*/ 'Automatic', icon: LucideIcons.sparkles);

/// AI_MODEL_OPTIONS: Automatic, then every model the rest of the app offers.
final aiModelOptions = [automaticModelOption, ...builderModels];

@immutable
class AiModelRole {
  const AiModelRole({required this.id, required this.label, required this.detail});

  final String id;
  final String label;
  final String detail;
}

/// AI_MODEL_ROLES, in display order.
const aiModelRoles = [
  AiModelRole(id: 'chat', label: /*tr*/ 'Chat', detail: /*tr*/ 'Used for conversations and tools in chat.'),
  AiModelRole(id: 'automations', label: /*tr*/ 'Automations', detail: /*tr*/ 'Used for scheduled and background tasks.'),
];

/// Whether Chat is pinned to a model or left automatic. Only the mode is
/// stored; the pinned model is the shared builder model.
const chatModeKey = 'weviy:autopilot:chatModelMode';

/// Automations has no shared setting behind it, so this holds the id itself.
const automationsModeKey = 'weviy:autopilot:automationsModel';

/// readSetting: [fallback] on anything unusable.
String readModelSetting(SharedPreferences? Function() prefs, String key, String fallback) {
  try {
    final value = prefs()?.getString(key);
    return value == null || value.isEmpty ? fallback : value;
  } catch (error) {
    debugPrint('[aiModelSettings] Could not read $key: $error');
    return fallback;
  }
}

/// writeSetting.
void writeModelSetting(SharedPreferences? Function() prefs, String key, String value) {
  try {
    prefs()?.setString(key, value);
  } catch (error) {
    debugPrint('[aiModelSettings] Could not save $key: $error');
  }
}
