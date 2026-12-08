import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/i18n/i18n.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/form_widgets.dart' show showToast;
import '../../../../core/widgets/hoverable.dart';
import '../../../../core/widgets/popover.dart';
import '../../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, TwButton, twInputDecoration, twText;
import '../../builder_chrome.dart';
import 'app_panel_widgets.dart';

/// ReactAppSettingsPanel / SettingsForm
/// (weviy src/app/(components)/react-site/ReactAppPanels.jsx): the app's icon,
/// splash, store listing, push, AdMob and iOS signing, one builder section per
/// set of [AppSettingsTab]s.

enum AppFieldType { text, toggle, number, color, textarea, tags, password }

class AppField {
  const AppField(this.key, this.label, {this.type = AppFieldType.text, this.group, this.placeholder, this.hint, this.min, this.max});

  final String key;
  final String label;
  final AppFieldType type;
  final String? group;
  final String? placeholder;
  final String? hint;
  final int? min;
  final int? max;

  bool get isAso => key.startsWith('aso.');
  String get asoKey => key.substring(4);
}

class AppSettingsTab {
  const AppSettingsTab(this.id, this.label, this.fields);

  final String id;
  final String label;
  final List<AppField> fields;
}

/// TABS, in the web's order.
const appSettingsTabs = [
  AppSettingsTab('info', /*tr*/ 'App info', [
    AppField('package_name', /*tr*/ 'Package name',
        group: /*tr*/ 'Store identity',
        placeholder: 'com.yourbrand.app',
        max: 150,
        hint: /*tr*/ "Your app's permanent ID on Google Play, e.g. com.yourbrand.app. It can't change after the first upload."),
    AppField('version_name', /*tr*/ 'Version', placeholder: '1.0.0', max: 20, hint: /*tr*/ 'Shown in the store. Raise it for each release, e.g. 1.0.1.'),
    AppField('icon_url', /*tr*/ 'App icon URL', group: /*tr*/ 'App icon', placeholder: 'https://…', hint: /*tr*/ 'Needed before you can build the app.'),
    AppField('splash_enabled', /*tr*/ 'Show a splash screen', group: /*tr*/ 'Splash screen', type: AppFieldType.toggle),
    AppField('splash_logo_url', /*tr*/ 'Splash logo URL', placeholder: 'https://…'),
    AppField('splash_logo_width', /*tr*/ 'Splash logo width', type: AppFieldType.number, min: 50, max: 500, hint: '50–500'),
    AppField('splash_bg_color', /*tr*/ 'Splash background', type: AppFieldType.color),
    AppField('splash_timeout', /*tr*/ 'Splash time in seconds', type: AppFieldType.number, min: 1, max: 10, hint: '1–10'),
  ]),
  AppSettingsTab('store', /*tr*/ 'Store listing', [
    AppField('aso.title', /*tr*/ 'Title', max: 30),
    AppField('aso.subtitle', /*tr*/ 'Subtitle', max: 30),
    AppField('aso.keywords', /*tr*/ 'Keywords', max: 100),
    AppField('aso.description', /*tr*/ 'Description', type: AppFieldType.textarea, max: 4000),
    AppField('aso.category', /*tr*/ 'Category'),
    AppField('aso.tags', /*tr*/ 'Tags', type: AppFieldType.tags, hint: /*tr*/ 'Up to 5, separated by commas.'),
  ]),
  AppSettingsTab('push', /*tr*/ 'Push notifications', [
    AppField('push_enabled', /*tr*/ 'Turn on push notifications', type: AppFieldType.toggle),
    AppField('google_services_url', /*tr*/ 'google-services.json URL', placeholder: 'https://…'),
  ]),
  AppSettingsTab('admob', 'AdMob', [
    AppField('admob_enabled', /*tr*/ 'Turn on AdMob ads', type: AppFieldType.toggle),
    AppField('admob_app_id', /*tr*/ 'App ID'),
    AppField('admob_banner_id', /*tr*/ 'Banner ad unit ID'),
    AppField('admob_interstitial_id', /*tr*/ 'Interstitial ad unit ID'),
    AppField('admob_interstitial_video_id', /*tr*/ 'Interstitial video ad unit ID'),
    AppField('admob_rewarded_id', /*tr*/ 'Rewarded ad unit ID'),
    AppField('admob_app_open_id', /*tr*/ 'App open ad unit ID'),
  ]),
  AppSettingsTab('ios', /*tr*/ 'iOS signing (App Store)', [
    AppField('apple_team_id', /*tr*/ 'Apple Team ID'),
    AppField('apple_certificate_url', /*tr*/ 'Certificate URL (.p12)', placeholder: 'https://…'),
    AppField('apple_certificate_password', /*tr*/ 'Certificate password', type: AppFieldType.password),
    AppField('apple_provisioning_profile_url', /*tr*/ 'Provisioning profile URL', placeholder: 'https://…'),
    AppField('apple_api_key_id', /*tr*/ 'App Store API key ID'),
    AppField('apple_api_issuer_id', /*tr*/ 'App Store API issuer ID'),
    AppField('apple_api_private_key_url', /*tr*/ 'App Store API private key URL', placeholder: 'https://…'),
  ]),
];

final List<AppField> _allFields = [for (final tab in appSettingsTabs) ...tab.fields];

Object? _readField(Map<String, dynamic> settings, AppField field) {
  if (!field.isAso) return settings[field.key];
  final aso = settings['aso'];
  return aso is Map ? aso[field.asoKey] : null;
}

bool _truthy(Object? v) => v != null && v != false && v != 0 && v != '' && v != '0';

/// asFormValue: what a field's input shows for [settings].
Object appFormValue(AppField field, Map<String, dynamic> settings) {
  final value = _readField(settings, field);
  if (field.type == AppFieldType.toggle) return _truthy(value);
  if (field.type == AppFieldType.tags) return (value is List ? value : const []).map((t) => '$t').join(', ');
  return value == null ? '' : '$value';
}

/// toPayload: blank fields go as null, except the password, which the backend
/// keeps when blank.
Map<String, dynamic> appSettingsPayload(Map<String, Object> form) {
  final aso = <String, dynamic>{};
  final payload = <String, dynamic>{'aso': aso};
  for (final field in _allFields) {
    final raw = form[field.key];
    Object? value;
    switch (field.type) {
      case AppFieldType.toggle:
        value = raw == true;
      case AppFieldType.number:
        final text = '${raw ?? ''}';
        value = text == '' ? null : num.tryParse(text.trim());
      case AppFieldType.tags:
        value = '${raw ?? ''}'.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toList();
      default:
        final text = '${raw ?? ''}'.trim();
        value = text.isEmpty ? null : text;
    }
    if (field.type == AppFieldType.password && value == null) continue;
    if (field.isAso) {
      aso[field.asoKey] = value;
    } else {
      payload[field.key] = value;
    }
  }
  return payload;
}

/// ReactAppSettingsPanel: `tabs` are which of [appSettingsTabs] this section
/// shows ('info', 'store', 'push', 'ios', 'admob'), stacked under small
/// headings when there are several. The drawer's header carries the web's
/// `title` (the section's label).
class AppSettingsPanel extends StatefulWidget {
  const AppSettingsPanel({super.key, required this.panel, this.tabs = const ['info']});

  final BuilderPanelContext panel;
  final List<String> tabs;

  @override
  State<AppSettingsPanel> createState() => _AppSettingsPanelState();
}

class _AppSettingsPanelState extends State<AppSettingsPanel> {
  Map<String, dynamic>? _settings;
  final _text = <String, TextEditingController>{};
  final _toggles = <String, bool>{};
  Map<String, List<String>> _errors = {};
  bool _saving = false;
  bool _generating = false;

  @override
  void initState() {
    super.initState();
    for (final field in _allFields) {
      if (field.type != AppFieldType.toggle) _text[field.key] = TextEditingController();
    }
    unawaited(_load());
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  BuilderPanelContext get _panel => widget.panel;

  Future<void> _load() async {
    try {
      final next = await _panel.api.appSettings(_panel.slug);
      if (mounted) _apply(next);
    } catch (e) {
      if (!mounted) return;
      _apply({});
      _panel.notify(appPanelError(e, 'Could not load the app settings.'.tr));
    }
  }

  /// Fills [fields] (all when null) from [settings].
  void _apply(Map<String, dynamic> settings, {bool Function(AppField field)? only}) {
    setState(() {
      _settings = settings;
      for (final field in _allFields) {
        if (only != null && !only(field)) continue;
        final value = appFormValue(field, settings);
        if (field.type == AppFieldType.toggle) {
          _toggles[field.key] = value as bool;
        } else {
          _text[field.key]!.text = value as String;
        }
      }
    });
  }

  Map<String, Object> get _form => {
    for (final field in _allFields)
      field.key: field.type == AppFieldType.toggle ? (_toggles[field.key] ?? false) : _text[field.key]!.text,
  };

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _errors = {};
    });
    try {
      final result = await _panel.api.saveAppSettings(_panel.slug, appSettingsPayload(_form));
      if (!mounted) return;
      final settings = result['settings'];
      if (settings is Map) _apply(Map<String, dynamic>.from(settings));
      final message = result['message'];
      showToast(context, message is String && message.isNotEmpty ? message : 'Saved.'.tr);
      _panel.onSaved(null);
      _panel.close();
    } catch (e) {
      if (!mounted) return;
      setState(() => _errors = e is ApiException ? e.fieldErrors : {});
      _panel.notify(appPanelError(e, 'Could not save the app settings.'.tr));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Only ever sent from this click: it spends AI tokens.
  Future<void> _generate() async {
    setState(() => _generating = true);
    try {
      final result = await _panel.api.generateAso(_panel.slug);
      if (!mounted) return;
      final settings = result['settings'];
      if (settings is Map) _apply(Map<String, dynamic>.from(settings), only: (f) => f.isAso);
      final message = result['message'];
      showToast(context, message is String && message.isNotEmpty ? message : 'Store listing written.'.tr);
    } catch (e) {
      if (mounted) _panel.notify(appPanelError(e, 'Could not write the store listing.'.tr));
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final settings = _settings;
    if (settings == null) {
      return const Align(alignment: Alignment.topCenter, child: Padding(padding: EdgeInsets.only(top: 32), child: SpinIcon(size: 20, color: Tw.gray400)));
    }

    final aso = settings['aso'] is Map ? settings['aso'] as Map : const {};
    final score = aso['score'] ?? aso['aso_score'] ?? settings['aso_score'];
    final shown = appSettingsTabs.where((t) => widget.tabs.contains(t.id)).toList();
    final stacked = shown.length > 1;

    final children = <Widget>[];
    void gap() {
      if (children.isNotEmpty) children.add(const SizedBox(height: 16));
    }

    if (widget.tabs.contains('store')) {
      children.add(_AsoScoreCard(score: score, generating: _generating, onGenerate: _generating ? null : _generate));
    }
    for (final tab in shown) {
      if (stacked) {
        gap();
        children.add(AppSectionLabel(tab.label.tr, top: children.isEmpty ? 0 : 8));
      }
      String? lastGroup;
      for (final field in tab.fields) {
        final heading = field.group != null && field.group != lastGroup ? field.group : null;
        if (field.group != null) lastGroup = field.group;
        if (heading != null) {
          gap();
          children.add(AppSectionLabel(heading.tr, top: children.isEmpty ? 0 : 8));
        }
        gap();
        children.add(_SettingsField(
          field: field,
          controller: _text[field.key],
          toggled: _toggles[field.key] ?? false,
          onToggle: (v) => setState(() => _toggles[field.key] = v),
          passwordSet: _truthy(settings['apple_certificate_password_set']),
          error: _errors[field.key],
        ));
      }
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: PanelBody(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children)),
      ),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        decoration: BoxDecoration(
          color: dark ? const Color(0x4D1F2937) : Tw.gray50,
          border: Border(top: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray200)),
        ),
        child: Row(children: [
          TwButton(
            onTap: _saving ? null : _save,
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            color: Tw.primary600,
            hoverColor: Tw.primary700,
            shadow: Tw.shadowSm,
            disabledOpacity: .6,
            alignment: Alignment.center,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (_saving) ...[const SpinIcon(size: 16, color: Tw.white), const SizedBox(width: 8)],
              Text('Save changes'.tr, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
            ]),
          ),
        ]),
      ),
    ]);
  }
}

/// The ASO score ring, its blurb and Generate with AI.
class _AsoScoreCard extends StatelessWidget {
  const _AsoScoreCard({required this.score, required this.generating, required this.onGenerate});

  final Object? score;
  final bool generating;
  final VoidCallback? onGenerate;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final percent = (num.tryParse('${score ?? ''}') ?? 0).clamp(0, 100) / 100;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: dark ? const Color(0x661F2937) : Tw.gray50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
      ),
      child: Row(children: [
        SizedBox(
          width: 64,
          height: 64,
          child: Stack(alignment: Alignment.center, children: [
            Positioned.fill(
              child: CircularProgressIndicator(
                value: percent.toDouble(),
                strokeWidth: 7,
                strokeCap: StrokeCap.butt,
                color: Tw.primary600,
                backgroundColor: const Color(0x33808080),
              ),
            ),
            Text('${score ?? 0}', style: twText(17, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
          ]),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('ASO Score'.tr, style: twText(14, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
            Text(
              "Fill every field to rank higher in the App Store and Google Play. The AI writes this from your app's content and uses AI tokens.".tr,
              style: twText(13, color: dark ? Tw.gray400 : Tw.gray500),
            ),
          ]),
        ),
        const SizedBox(width: 16),
        AppOutlineButton(
          label: 'Generate with AI'.tr,
          height: 36,
          onTap: onGenerate,
          icon: generating
              ? SpinIcon(size: 14, color: dark ? Tw.gray200 : Tw.gray700)
              : Icon(LucideIcons.sparkles, size: 14, color: dark ? Tw.gray200 : Tw.gray700),
        ),
      ]),
    );
  }
}

/// SettingsField: one input with its label, counter, hint and errors.
class _SettingsField extends StatelessWidget {
  const _SettingsField({
    required this.field,
    required this.controller,
    required this.toggled,
    required this.onToggle,
    required this.passwordSet,
    required this.error,
  });

  final AppField field;
  final TextEditingController? controller;
  final bool toggled;
  final ValueChanged<bool> onToggle;
  final bool passwordSet;
  final List<String>? error;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final fg = dark ? Tw.white : Tw.gray900;

    if (field.type == AppFieldType.toggle) {
      return Semantics(
        checked: toggled,
        label: field.label.tr,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onToggle(!toggled),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
              ),
              child: Row(children: [
                SizedBox(
                  width: 20,
                  height: 28,
                  child: Checkbox(
                    value: toggled,
                    onChanged: (v) => onToggle(v ?? false),
                    activeColor: Tw.primary600,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(child: Text(field.label.tr, style: twText(14, weight: FontWeight.w500, color: fg))),
              ]),
            ),
          ),
        ),
      );
    }

    final c = controller!;
    final labelStyle = twText(12, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700);
    final decoration = twInputDecoration(
      context,
      hint: field.type == AppFieldType.password ? (passwordSet ? 'Saved. Leave empty to keep it.'.tr : null) : field.placeholder,
      focus: Tw.primary600,
    );
    final style = twText(14, color: fg);

    final Widget input = switch (field.type) {
      AppFieldType.textarea => TextField(controller: c, minLines: 8, maxLines: 8, style: style, decoration: decoration, autocorrect: false),
      AppFieldType.number => TextField(
        controller: c,
        style: style,
        decoration: decoration,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
      ),
      AppFieldType.password => TextField(controller: c, obscureText: true, style: style, decoration: decoration, autocorrect: false, enableSuggestions: false),
      AppFieldType.color => Row(children: [
        _ColorSwatchPicker(controller: c, label: field.label.tr),
        const SizedBox(width: 8),
        Expanded(child: TextField(controller: c, style: style, decoration: twInputDecoration(context, hint: '#FFFFFF', focus: Tw.primary600), autocorrect: false)),
      ]),
      _ => TextField(controller: c, style: style, decoration: decoration, autocorrect: false, enableSuggestions: false),
    };

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(children: [
          Expanded(child: Text(field.label.tr, style: labelStyle)),
          if (field.max != null && field.type != AppFieldType.number)
            ListenableBuilder(
              listenable: c,
              builder: (context, _) {
                final over = c.text.length > field.max!;
                return Text(
                  '${c.text.length}/${field.max}',
                  style: twText(12, weight: over ? FontWeight.w500 : FontWeight.w400, color: over ? Tw.red600 : Tw.gray400),
                );
              },
            ),
        ]),
      ),
      input,
      if (field.hint != null)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(field.hint!.tr, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
        ),
      if (error != null && error!.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(error!.join(' '), style: twText(12, color: dark ? Tw.red400 : Tw.red600)),
        ),
    ]);
  }
}

final _hex = RegExp(r'^#[0-9a-fA-F]{6}$');

/// The `<input type="color">` beside the hex field: shows the colour and
/// offers a palette; a pick writes the hex in capitals.
class _ColorSwatchPicker extends StatelessWidget {
  const _ColorSwatchPicker({required this.controller, required this.label});

  final TextEditingController controller;
  final String label;

  static const _palette = [
    'FFFFFF', 'F3F4F6', '9CA3AF', '4B5563', '1F2937', '000000',
    'FEE2E2', 'EF4444', 'B91C1C', 'FEF3C7', 'F59E0B', 'B45309',
    'D1FAE5', '10B981', '047857', 'DBEAFE', '3B82F6', '1D4ED8',
    'EDE9FE', '8B5CF6', '6D28D9', 'FCE7F3', 'EC4899', 'BE185D',
  ];

  static Color _colorOf(String hex) => Color(int.parse('FF${hex.substring(1)}', radix: 16));

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Popover(
      anchor: (context, toggle, open) => Hoverable(
        tooltip: '{label} picker'.trf({'label': label}),
        onTap: toggle,
        builder: (_) => ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final text = controller.text.trim();
            return Container(
              width: 48,
              height: 40,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: dark ? Tw.gray800 : Tw.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: dark ? Tw.gray600 : Tw.gray300),
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: _colorOf(_hex.hasMatch(text) ? text : '#ffffff'),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: const Color(0x22000000)),
                ),
              ),
            );
          },
        ),
      ),
      panel: (context, close) => PopoverCard(
        width: 6 * 28 + 5 * 6 + 24,
        padding: const EdgeInsets.all(12),
        child: Wrap(spacing: 6, runSpacing: 6, children: [
          for (final hex in _palette)
            Hoverable(
              tooltip: '#$hex',
              onTap: () {
                controller.text = '#$hex';
                close();
              },
              builder: (_) => Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: _colorOf('#$hex'),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: dark ? Tw.gray600 : Tw.gray300),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}
