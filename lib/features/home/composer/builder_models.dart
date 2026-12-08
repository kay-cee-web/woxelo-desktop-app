import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/theme_controller.dart';
import '../builder/builder_modes.dart';

/// builder-launcher/builderModels.js — the two choices the composer offers
/// under the prompt box: which AI model generates the project, and (App
/// Converter only) which platform the app is built for. Mutually exclusive.

/// One row in a [ComposerPillDropdown] menu.
@immutable
class ComposerOption {
  const ComposerOption({required this.id, required this.label, this.icon, this.group, this.badge});

  final String id;
  final String label;
  final IconData? icon;

  /// Options sharing a group render as one collapsible section. Keep them adjacent.
  final String? group;

  /// Small emerald tag beside the label ("Recommended").
  final String? badge;
}

// ─────────────────────────────── MODEL ───────────────────────────────

ComposerOption _claude(String id, String label) =>
    ComposerOption(id: id, label: label, icon: LucideIcons.sparkles, group: 'Claude');
ComposerOption _gpt(String id, String label, {String? badge}) =>
    ComposerOption(id: id, label: label, icon: LucideIcons.cpu, group: 'GPT', badge: badge);

/// BUILDER_MODELS — every id is the provider's exact API model string.
final List<ComposerOption> builderModels = [
  _claude('claude-fable-5-2', 'Claude Fable 5.2'),
  _claude('claude-opus-5-5', 'Claude Opus 5.5'),
  _claude('claude-sonnet-5-5', 'Claude Sonnet 5.5'),
  _claude('claude-haiku-5-5', 'Claude Haiku 5.5'),
  _claude('claude-sonnet-5', 'Claude Sonnet 5'),
  _claude('claude-opus-5', 'Claude Opus 5'),
  _claude('claude-opus-4-8', 'Claude Opus 4.8'),
  _claude('claude-haiku-4-5', 'Claude Haiku 4.5'),
  _gpt('gpt-6.2-astra', 'GPT-6.2 Astra'),
  _gpt('gpt-6.2-sol', 'GPT-6.2 Sol'),
  _gpt('gpt-6.1-terra', 'GPT-6.1 Terra'),
  _gpt('gpt-6-luna', 'GPT-6 Luna'),
  _gpt('gpt-5.6-sol', 'GPT-5.6 Sol'),
  _gpt('gpt-5.6-terra', 'GPT-5.6 Terra'),
  _gpt('gpt-5.6-luna', 'GPT-5.6 Luna', badge: /*tr*/ 'Recommended'),
  _gpt('gpt-5.3-codex', 'GPT-5.3 Codex'),
  _gpt('gpt-5.2-pro', 'GPT-5.2 Pro'),
  _gpt('gpt-5.2', 'GPT-5.2'),
  _gpt('gpt-5.1', 'GPT-5.1'),
  _gpt('gpt-5-pro', 'GPT-5 Pro'),
  _gpt('gpt-5', 'GPT-5'),
  _gpt('gpt-5-mini', 'GPT-5 Mini'),
  _gpt('gpt-5-nano', 'GPT-5 Nano'),
  _gpt('gpt-4.1', 'GPT-4.1'),
  _gpt('gpt-4.1-mini', 'GPT-4.1 Mini'),
  _gpt('gpt-4o', 'GPT-4o'),
  _gpt('gpt-4o-mini', 'GPT-4o Mini'),
];

/// Named explicitly so reordering the list can't change every new user's model.
final String defaultBuilderModel =
    builderModels.any((m) => m.id == 'gpt-5.6-luna') ? 'gpt-5.6-luna' : builderModels.first.id;

const modelCostWarning = /*tr*/ 'Higher models use more tokens for the same request. We advise keeping the default model.';

const IconData modelPillIcon = LucideIcons.cpu;

/// The closed pill names the control, not the current model.
const modelPillLabel = /*tr*/ 'Model';

bool isKnownModel(String? id) => id != null && builderModels.any((m) => m.id == id);

/// Modes whose Send runs a generation — everything but App Converter.
bool modeSupportsModel(String modeId) => !(builderModes[modeId]?.isUrl ?? false);

// ────────────────────────────── PLATFORM ─────────────────────────────

const List<ComposerOption> builderPlatforms = [
  ComposerOption(id: 'android', label: 'Android', icon: LucideIcons.smartphone),
  ComposerOption(id: 'ios', label: 'iOS', icon: LucideIcons.apple),
];

const defaultBuilderPlatform = 'android';

const IconData platformPillIcon = LucideIcons.layers;

/// Only App Converter asks for a platform.
bool modeSupportsPlatform(String modeId) => builderModes[modeId]?.isUrl ?? false;

// ───────────────────── useBuilderModel.js: model memory ─────────────────────

/// One choice, one key, every surface: the composer and every builder read and
/// write the same entry.
class BuilderModelController extends Notifier<String> {
  static const storageKey = 'weviy:builder:model';

  /// Read-only, and only while [storageKey] is empty, so nobody who picked a
  /// model before the keys merged is dropped back to the default.
  static const legacyKeys = [
    'weviy:launcher:model',
    'weviy:websiteBuilder:model',
    'weviy:mobileBuilder:model',
    'weviy:templateBuilder:model',
    'weviy:legalBuilder:model',
    'weviy:autopilot:model',
  ];

  @override
  String build() {
    try {
      final prefs = ref.read(sharedPreferencesProvider);
      final stored = prefs.getString(storageKey);
      if (isKnownModel(stored)) return stored!;
      for (final key in legacyKeys) {
        final legacy = prefs.getString(key);
        if (isKnownModel(legacy)) return legacy!;
      }
    } catch (error) {
      debugPrint('[useBuilderModel] Could not read the saved model: $error');
    }
    return defaultBuilderModel;
  }

  /// Ignores unknown ids. Memory first, storage second, so the pick takes
  /// effect even if the write fails.
  void set(String id) {
    if (!isKnownModel(id)) {
      debugPrint('[useBuilderModel] Ignoring an unknown model id: $id');
      return;
    }
    state = id;
    try {
      ref.read(sharedPreferencesProvider).setString(storageKey, id);
    } catch (error) {
      debugPrint('[useBuilderModel] Could not persist the model choice: $error');
    }
  }
}

final builderModelProvider = NotifierProvider<BuilderModelController, String>(BuilderModelController.new);

/// The platform pick — page state on the web (not remembered), kept here so
/// the Home screen doesn't need its own holder.
class BuilderPlatformController extends Notifier<String> {
  @override
  String build() => defaultBuilderPlatform;

  void set(String id) {
    if (builderPlatforms.any((p) => p.id == id)) state = id;
  }
}

final builderPlatformProvider =
    NotifierProvider<BuilderPlatformController, String>(BuilderPlatformController.new);

/// warnAboutModelCost — a non-default model spends more tokens. Replaces any
/// warning already showing, like the web's single toast id. 8 s, as on the web.
void warnAboutModelCost(BuildContext context, String id) {
  if (id == defaultBuilderModel || !isKnownModel(id)) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 8),
        content: Row(
          children: [
            const Icon(LucideIcons.triangleAlert, size: 18, color: Color(0xFFFCD34D)),
            const SizedBox(width: 10),
            Expanded(child: Text(modelCostWarning.tr)),
          ],
        ),
      ),
    );
}
