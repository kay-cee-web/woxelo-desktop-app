import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/theme_controller.dart';
import 'builder_presets.dart';

/// builder-launcher/builderModes.jsx — the four builders the Home composer
/// switches between. Copy, placeholders, chips and prefills are per mode.

/// One "type" chip under the composer (E-commerce, Real Estate, …).
@immutable
class BuilderTypeChip {
  const BuilderTypeChip({required this.id, required this.label, required this.icon});

  final String id;
  final String label;
  final IconData icon;
}

enum BuilderInputKind { prompt, url }

@immutable
class BuilderMode {
  const BuilderMode({
    required this.id,
    required this.label,
    required this.tabIcon,
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.inputKind,
    required this.placeholders,
    required this.types,
    required this.prefillFor,
  });

  /// react | reactMobile | funnel | reactConverter
  final String id;
  final String label;
  final IconData tabIcon;

  /// The small pill above the heading ("Mobile App Builder").
  final String badge;
  final String title;
  final String subtitle;
  final BuilderInputKind inputKind;
  final List<String> placeholders;
  final List<BuilderTypeChip> types;
  final String Function(String chipId) prefillFor;

  bool get isUrl => inputKind == BuilderInputKind.url;
}

final builderModes = <String, BuilderMode>{
  'react': BuilderMode(
    id: 'react',
    label: /*tr*/ 'Website',
    tabIcon: LucideIcons.code,
    badge: /*tr*/ 'Website Builder',
    title: /*tr*/ 'Where ideas become reality',
    subtitle: /*tr*/ 'Build fully functional websites through simple conversations.',
    inputKind: BuilderInputKind.prompt,
    placeholders: websitePlaceholders,
    types: websiteTypes,
    prefillFor: websiteShortPrompt,
  ),
  'reactMobile': BuilderMode(
    id: 'reactMobile',
    label: /*tr*/ 'Mobile App',
    tabIcon: LucideIcons.tabletSmartphone,
    badge: /*tr*/ 'Mobile App Builder',
    title: /*tr*/ 'Build your idea into reality',
    subtitle: /*tr*/ 'Turn a text prompt into a fully functional mobile app — no code needed.',
    inputKind: BuilderInputKind.prompt,
    placeholders: mobilePlaceholders,
    types: appTypes,
    prefillFor: mobileShortPrompt,
  ),
  'funnel': BuilderMode(
    id: 'funnel',
    label: /*tr*/ 'Sales Funnel',
    tabIcon: LucideIcons.funnel,
    badge: /*tr*/ 'Sales Funnel Builder',
    title: /*tr*/ 'Turn visitors into buyers',
    subtitle: /*tr*/ 'Build sales funnels with opt-ins, checkout and upsells through simple conversations.',
    inputKind: BuilderInputKind.prompt,
    placeholders: funnelPlaceholders,
    types: funnelTypes,
    prefillFor: funnelShortPrompt,
  ),
  'reactConverter': BuilderMode(
    id: 'reactConverter',
    label: /*tr*/ 'App Converter',
    tabIcon: LucideIcons.monitorSmartphone,
    badge: /*tr*/ 'App Converter',
    title: /*tr*/ 'Turn your website into an app',
    subtitle:
        /*tr*/ 'Paste your website address. We read it, design the app around your brand, and build real Android and iOS apps.',
    inputKind: BuilderInputKind.url,
    placeholders: const [/*tr*/ 'Enter your website, e.g. https://yourwebsite.com'],
    types: const [],
    prefillFor: (_) => '',
  ),
};

/// BUILDER_MODE_ORDER: the tab order in the composer.
const builderModeOrder = ['react', 'reactMobile', 'funnel', 'reactConverter'];

BuilderMode modeFor(String id) => builderModes[id] ?? builderModes['react']!;

// ── builderValidation.js ─────────────────────────────────────────────────────

const invalidUrlMessage = /*tr*/ 'Please enter a valid URL — e.g. https://example.com';
const emptyUrlMessage = /*tr*/ 'Please enter a website URL';

bool isValidWebsiteUrl(String value) {
  final input = value.trim();
  if (input.isEmpty) return false;
  final pattern = RegExp(r'^(https?:\/\/)?([\da-z.-]+)\.([a-z.]{2,6})([/\w .-]*)*\/?$', caseSensitive: false);
  if (!pattern.hasMatch(input)) return false;
  return Uri.tryParse(input.startsWith('http') ? input : 'https://$input')?.host.isNotEmpty ?? false;
}

/// Null when the input may be sent; otherwise the message to show under the box.
String? validateComposerInput(String modeId, String value) {
  if (!modeFor(modeId).isUrl) return null;
  final input = value.trim();
  if (input.isEmpty) return emptyUrlMessage.tr;
  if (!isValidWebsiteUrl(input)) return invalidUrlMessage.tr;
  return null;
}

// ── builderModeMemory.js: reopen on the builder used last ────────────────────

class BuilderModeController extends Notifier<String> {
  static const _key = 'woxelo:lastBuilderMode';
  static const _replaced = {'website': 'react', 'mobile': 'reactMobile', 'legal': 'react'};

  @override
  String build() {
    final stored = ref.read(sharedPreferencesProvider).getString(_key);
    final mode = _replaced[stored] ?? stored;
    return builderModeOrder.contains(mode) ? mode! : 'react';
  }

  void set(String mode) {
    if (!builderModes.containsKey(mode)) return;
    state = mode;
    ref.read(sharedPreferencesProvider).setString(_key, mode);
  }
}

final builderModeProvider = NotifierProvider<BuilderModeController, String>(BuilderModeController.new);
