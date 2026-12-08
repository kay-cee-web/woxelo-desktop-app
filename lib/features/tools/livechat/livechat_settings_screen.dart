import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/navigation/app_links.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/popover.dart';
import '../../../core/widgets/tw_breakpoints.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, TwButton, twText;
import '../../shell/page_frame.dart';
import 'livechat_api.dart';
import 'livechat_ui.dart';
import 'livechat_widget_preview.dart';

/// livechat/settings/[id]/page.jsx — "Customize Your Widget": four tabs of
/// widget settings saved as `data_settings` (a JSON array of `{name, value}`)
/// through PUT /live-chats/{id}, next to a live preview.

class _TabDef {
  const _TabDef(this.label, this.icon, this.desc);
  final String label;
  final IconData icon;
  final String desc;
}

const _tabDefs = [
  _TabDef(/*tr*/ 'Appearance', LucideIcons.paintbrush, /*tr*/ 'Colors & layout'),
  _TabDef(/*tr*/ 'Features', LucideIcons.slidersVertical, /*tr*/ 'Toggle features'),
  _TabDef(/*tr*/ 'Triggers', LucideIcons.zap, /*tr*/ 'Auto messages'),
  _TabDef(/*tr*/ 'Availability', LucideIcons.shieldCheck, /*tr*/ 'Restrictions'),
];

/// DEFAULT_SETTINGS.
Map<String, Object?> liveChatDefaultSettings() => {
      'color': '#6610f2',
      'color_value': '#6610f2',
      'property_image': '',
      'horizontal_position': 'right',
      'vertical_position': 'bottom',
      'select_size': 'medium',
      'radius': 'rounded',
      'horizontal_offset': 20,
      'vertical_offset': 20,
      'popoutTime': 2,
      'onclick_behavior': 'slide',
      'hide_desktopWidget': 'true',
      'transition': 'true',
      'disable_sound': 'true',
      'typing_function': 'true',
      'message_preview': 'true',
      'disable_emoji': 'true',
      'disable_fileUpload': 'true',
      'disable_chatRating': 'true',
      'email_trascript': 'true',
      'hide_mobileWidget': 'true',
      'hide_onOffline': 'true',
      'enableQuickResponses': false,
      'quickresponse_mainMessage': '',
      'quickresponse_delay': '0',
      'quickresponse_replies': <String>[],
      'enableChatRescuer': false,
      'chatrescuer_message': '',
      'chatrescuer_delay': '10',
      'chatrescuer_replies': <String>[],
      'showWidgetDomain': false,
      'url_include_list': <String>[],
      'hideWidgetDomain': false,
      'url_exclude_list': <String>[],
      'showWidgetCountries': false,
      'country_include_list': <String>[],
      'hideWidgetCountries': false,
      'country_exclude_list': <String>[],
      'hideWidgetPlatforms': false,
      'platform_exclude_list': <String>[],
    };

bool _truthy(Object? v) => v != null && v != false && v != 0 && v != '' && !(v is double && v.isNaN);
Object? _or(Object? a, Object? b) => _truthy(a) ? a : b;

/// `Number(x)` (JS): '' → 0, junk → NaN.
num _jsNumber(Object? v) {
  if (v == null) return 0;
  if (v is num) return v;
  if (v is bool) return v ? 1 : 0;
  final s = '$v'.trim();
  if (s.isEmpty) return 0;
  return num.tryParse(s) ?? double.nan;
}

/// `String(n)` (JS).
String _jsString(Object? v) {
  if (v is double) {
    if (v.isNaN) return 'NaN';
    if (v == v.roundToDouble() && v.abs() < 1e21) return '${v.toInt()}';
  }
  return v == null ? 'null' : '$v';
}

/// parseDataSettings.
Map<String, Object?> parseDataSettings(Object? dataSettings) {
  if (dataSettings == null || dataSettings == '' || dataSettings == '[]') return {};
  try {
    final arr = jsonDecode('$dataSettings');
    final obj = <String, Object?>{};
    for (final e in arr as List) {
      final name = e is Map ? e['name'] : null;
      if (_truthy(name)) obj['$name'] = (e as Map)['value'];
    }
    return obj;
  } catch (_) {
    return {};
  }
}

List<String> _splitList(Object? v) => _truthy(v) ? '$v'.split(',').where((s) => s.isNotEmpty).toList() : <String>[];

/// The fetchWidget merge of the stored settings over the defaults.
Map<String, Object?> mergeLiveChatSettings(Map<String, Object?> prev, Map<String, Object?> parsed) {
  List<String> replies() {
    try {
      final d = jsonDecode('${_or(parsed['quick_response_data'], '{}')}');
      final r = d is Map ? d['replies'] : null;
      return _truthy(r) && r is List ? r.map((e) => '$e').toList() : <String>[];
    } catch (_) {
      return <String>[];
    }
  }

  return {
    ...prev,
    'color': _or(_or(parsed['color'], prev['color']), '#3669ec'),
    'color_value': _or(_or(parsed['color_value'], parsed['color']), prev['color']),
    'property_image': _or(parsed['property_image'], ''),
    'horizontal_position': _or(parsed['horizontal_position'], prev['horizontal_position']),
    'vertical_position': _or(parsed['vertical_position'], prev['vertical_position']),
    'select_size': _or(parsed['select_size'], prev['select_size']),
    'radius': _or(parsed['radius'], prev['radius']),
    'horizontal_offset': _or(_jsNumber(parsed['horizontal_offset']), prev['horizontal_offset']),
    'vertical_offset': _or(_jsNumber(parsed['vertical_offset']), prev['vertical_offset']),
    'popoutTime': _or(_jsNumber(parsed['popoutTime']), prev['popoutTime']),
    'onclick_behavior': _or(parsed['onclick_behavior'], prev['onclick_behavior']),
    for (final k in _featureKeys) k: _or(parsed[k], prev[k]),
    'enableQuickResponses': parsed['Enable-Quick-Responses'] == 'on',
    'quickresponse_mainMessage': _or(parsed['quickresponse-mainMessage'], ''),
    'quickresponse_delay': _or(parsed['quickresponse-delay'], '0'),
    'quickresponse_replies': replies(),
    'enableChatRescuer': parsed['Chat-Rescuer'] == 'on',
    'chatrescuer_message': _or(parsed['chatrescuer-message'], ''),
    'chatrescuer_delay': _or(parsed['Quick-Responses-Delay'], '10'),
    'showWidgetDomain': parsed['Show-widget-Domain'] == 'on',
    'url_include_list': _splitList(parsed['url_include_list']),
    'hideWidgetDomain': parsed['Hide-widget-Domain'] == 'on',
    'url_exclude_list': _splitList(parsed['url_exclude_list']),
    'showWidgetCountries': parsed['Show-widget-Countries'] == 'on',
    'country_include_list': _splitList(parsed['country_include_list']),
    'hideWidgetCountries': parsed['Hide-widget-Countries'] == 'on',
    'country_exclude_list': _splitList(parsed['country_exclude_list']),
    'hideWidgetPlatforms': parsed['Hide-widget-Platforms'] == 'on',
    'platform_exclude_list': _splitList(parsed['platform_exclude_list']),
  };
}

const _featureKeys = [
  'hide_desktopWidget',
  'transition',
  'disable_sound',
  'typing_function',
  'message_preview',
  'disable_emoji',
  'disable_fileUpload',
  'disable_chatRating',
  'email_trascript',
  'hide_mobileWidget',
  'hide_onOffline',
];

List<String> _list(Object? v) => v is List ? v.map((e) => '$e').toList() : <String>[];

/// buildPayload: `{ data_settings: JSON.stringify([...]) }`.
Map<String, Object?> buildLiveChatSettingsPayload(Map<String, Object?> s, Object id) {
  final data = <Map<String, Object?>>[
    {'name': 'color', 'value': s['color']},
    {'name': 'color_value', 'value': s['color_value']},
    {'name': 'property_image', 'value': s['property_image']},
    {'name': 'horizontal_position', 'value': s['horizontal_position']},
    {'name': 'vertical_position', 'value': s['vertical_position']},
    {'name': 'select_size', 'value': s['select_size']},
    {'name': 'radius', 'value': s['radius']},
    {'name': 'horizontal_offset', 'value': _jsString(s['horizontal_offset'])},
    {'name': 'vertical_offset', 'value': _jsString(s['vertical_offset'])},
    {'name': 'popoutTime', 'value': _jsString(s['popoutTime'])},
    {'name': 'onclick_behavior', 'value': s['onclick_behavior']},
    for (final k in _featureKeys) {'name': k, 'value': s[k]},
    if (s['enableQuickResponses'] == true) ...[
      {'name': 'Enable-Quick-Responses', 'value': 'on'},
      {'name': 'quickresponse-mainMessage', 'value': s['quickresponse_mainMessage']},
      {'name': 'quickresponse-delay', 'value': s['quickresponse_delay']},
      {
        'name': 'quick_response_data',
        'value': jsonEncode({'message': s['quickresponse_mainMessage'], 'replies': _list(s['quickresponse_replies'])}),
      },
    ],
    if (s['enableChatRescuer'] == true) ...[
      {'name': 'Chat-Rescuer', 'value': 'on'},
      {'name': 'chatrescuer-message', 'value': s['chatrescuer_message']},
      {'name': 'Quick-Responses-Delay', 'value': s['chatrescuer_delay']},
    ],
    if (s['showWidgetDomain'] == true) ...[
      {'name': 'Show-widget-Domain', 'value': 'on'},
      {'name': 'url_include_list', 'value': _list(s['url_include_list']).join(',')},
    ],
    if (s['hideWidgetDomain'] == true) ...[
      {'name': 'Hide-widget-Domain', 'value': 'on'},
      {'name': 'url_exclude_list', 'value': _list(s['url_exclude_list']).join(',')},
    ],
    if (s['showWidgetCountries'] == true) ...[
      {'name': 'Show-widget-Countries', 'value': 'on'},
      {'name': 'country_include_list', 'value': _list(s['country_include_list']).join(',')},
    ],
    if (s['hideWidgetCountries'] == true) ...[
      {'name': 'Hide-widget-Countries', 'value': 'on'},
      {'name': 'country_exclude_list', 'value': _list(s['country_exclude_list']).join(',')},
    ],
    if (s['hideWidgetPlatforms'] == true) ...[
      {'name': 'Hide-widget-Platforms', 'value': 'on'},
      {'name': 'platform_exclude_list', 'value': _list(s['platform_exclude_list']).join(',')},
    ],
    {'name': 'livechatwidgetId', 'value': '$id'},
  ];
  return {'data_settings': jsonEncode(data)};
}

const _imageMimes = {
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'gif': 'image/gif',
  'webp': 'image/webp',
  'svg': 'image/svg+xml',
  'bmp': 'image/bmp',
  'avif': 'image/avif',
  'ico': 'image/x-icon',
};

class LiveChatSettingsScreen extends ConsumerStatefulWidget {
  const LiveChatSettingsScreen({super.key, required this.id});

  final String id;

  @override
  ConsumerState<LiveChatSettingsScreen> createState() => _LiveChatSettingsScreenState();
}

class _LiveChatSettingsScreenState extends ConsumerState<LiveChatSettingsScreen> {
  int _activeTab = 0;
  Map<String, Object?> _settings = liveChatDefaultSettings();
  bool _loading = true;
  bool _saving = false;
  String _imagePreview = '';
  int _previewKey = 0;

  final _colorText = TextEditingController();
  final _hOffset = TextEditingController();
  final _vOffset = TextEditingController();
  final _popout = TextEditingController();
  final _quickMessage = TextEditingController();
  final _rescuerMessage = TextEditingController();

  @override
  void initState() {
    super.initState();
    _syncControllers();
    _fetch();
  }

  @override
  void dispose() {
    for (final c in [_colorText, _hOffset, _vOffset, _popout, _quickMessage, _rescuerMessage]) {
      c.dispose();
    }
    super.dispose();
  }

  void _syncControllers() {
    _colorText.text = '${_settings['color_value'] ?? ''}';
    _hOffset.text = _jsString(_settings['horizontal_offset']);
    _vOffset.text = _jsString(_settings['vertical_offset']);
    _popout.text = _jsString(_settings['popoutTime']);
    _quickMessage.text = '${_settings['quickresponse_mainMessage'] ?? ''}';
    _rescuerMessage.text = '${_settings['chatrescuer_message'] ?? ''}';
  }

  Future<void> _fetch() async {
    try {
      final w = await ref.read(liveChatApiProvider).fetchLiveChat(widget.id);
      if (w == null) throw StateError("Cannot read properties of undefined (reading 'name')");
      final parsed = parseDataSettings(w['data_settings']);
      if (!mounted) return;
      setState(() {
        _settings = mergeLiveChatSettings(_settings, parsed);
        _imagePreview = '${_or(parsed['property_image'], '')}';
        _syncControllers();
      });
    } catch (e) {
      debugPrint('$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _set(String key, Object? value) => setState(() => _settings = {..._settings, key: value});

  void _setColor(String v) => setState(() => _settings = {..._settings, 'color': v, 'color_value': v});

  Future<void> _pickImage() async {
    final file = await FilePicker.pickFile(type: FileType.image);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    final ext = file.name.split('.').last.toLowerCase();
    final url = 'data:${_imageMimes[ext] ?? 'application/octet-stream'};base64,${base64Encode(bytes)}';
    if (!mounted) return;
    setState(() {
      _imagePreview = url;
      _settings = {..._settings, 'property_image': url};
    });
  }

  Future<void> _submit() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await ref.read(liveChatApiProvider).updateLiveChat(widget.id, buildLiveChatSettingsPayload(_settings, widget.id));
      if (mounted) showToast(context, 'Widget settings updated successfully!'.tr);
    } on LcHttpError catch (err) {
      if (mounted) showToast(context, err.str('message') ?? 'Failed to save settings.'.tr, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    if (_loading) {
      return PageFrame(children: [
        SizedBox(
          height: MediaQuery.sizeOf(context).height * .6,
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const LcSpinner(size: 32, color: Tw.primary600),
              const SizedBox(height: 12),
              Text('Loading widget settings…'.tr, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
            ]),
          ),
        ),
      ]);
    }

    final helpButtons = [
      (LucideIcons.bookOpen, 'Read Guide'.tr, () => AppLinks.open(context, '/help-center')),
      (LucideIcons.phone, 'Talk To Us'.tr, () => AppLinks.open(context, '/community-and-support')),
      (LucideIcons.codeXml, 'Copy Widget Code'.tr, () => context.go('/livechat/code/${widget.id}')),
      // The web's /knowledge-base has no page; the Help Center is what it means.
      (LucideIcons.circleHelp, 'Knowledge Base'.tr, () => AppLinks.open(context, '/help-center')),
    ];

    final panelBorder = dark ? Tw.gray700 : Tw.gray200;
    final inner = dark ? Tw.gray800 : Tw.gray100;

    final settingsPanel = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark ? Tw.gray900 : Tw.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: panelBorder),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: inner))),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(LucideIcons.settings, size: 20, color: Tw.gray400),
            const SizedBox(width: 8),
            Text.rich(TextSpan(style: twText(18, weight: FontWeight.w700), children: [
              TextSpan(text: 'Widget'.tr, style: TextStyle(color: dark ? Tw.gray600 : Tw.gray300)),
              TextSpan(text: 'Settings'.tr, style: TextStyle(color: dark ? Tw.white : Tw.gray900)),
            ])),
          ]),
        ),
        // Tab nav
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
          child: Row(children: [
            for (final (i, t) in _tabDefs.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(child: _TabButton(def: t, active: _activeTab == i, onTap: () => setState(() => _activeTab = i))),
            ],
          ]),
        ),
        // Progress bar
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
          child: Container(
            height: 6,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: inner, borderRadius: BorderRadius.circular(999)),
            child: Align(
              alignment: Alignment.centerLeft,
              child: AnimatedFractionallySizedBox(
                duration: const Duration(milliseconds: 300),
                widthFactor: (_activeTab + 1) / _tabDefs.length,
                child: Container(
                    decoration: BoxDecoration(color: Tw.primary600, borderRadius: BorderRadius.circular(999))),
              ),
            ),
          ),
        ),
        Padding(padding: const EdgeInsets.all(24), child: _tabContent()),
        // Footer nav
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          decoration: BoxDecoration(
            color: dark ? Tw.gray800.withValues(alpha: .5) : Tw.gray50,
            border: Border(top: BorderSide(color: inner)),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                _NavButton(label: 'First'.tr, onTap: _activeTab == 0 ? null : () => setState(() => _activeTab = 0)),
                const SizedBox(width: 8),
                _NavButton(label: 'Back'.tr, onTap: _activeTab == 0 ? null : () => setState(() => _activeTab -= 1)),
              ]),
              if (_activeTab == _tabDefs.length - 1)
                TwButton(
                  onTap: _saving ? null : _submit,
                  disabledOpacity: .6,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                  color: Tw.primary600,
                  hoverColor: Tw.primary700,
                  shadow: Tw.shadowSm,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (_saving) const LcSpinner(size: 16) else const Icon(LucideIcons.check, size: 16, color: Tw.white),
                    const SizedBox(width: 8),
                    Text(_saving ? 'Saving…'.tr : 'Update Settings'.tr, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
                  ]),
                )
              else
                _NavButton(
                  label: 'Next Step'.tr,
                  strong: true,
                  trailing: LucideIcons.chevronRight,
                  onTap: () => setState(() => _activeTab = (_activeTab + 1).clamp(0, _tabDefs.length - 1)),
                ),
              _NavButton(
                label: 'Finish'.tr,
                onTap: _activeTab == _tabDefs.length - 1 ? null : () => setState(() => _activeTab = _tabDefs.length - 1),
              ),
            ],
          ),
        ),
      ]),
    );

    final previewPanel = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark ? Tw.gray900 : Tw.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: panelBorder),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: inner))),
          child: Row(children: [
            const Icon(LucideIcons.eye, size: 16, color: Tw.gray400),
            const SizedBox(width: 8),
            Expanded(
              child: Text('Live preview'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray700)),
            ),
            LcFocusable(
              tooltip: 'Reload preview'.tr,
              onActivate: () => setState(() => _previewKey++),
              builder: (hover, focused) => AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: hover ? (dark ? Tw.gray800 : Tw.gray100) : null,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(LucideIcons.refreshCw,
                    size: 14, color: hover ? (dark ? Tw.gray300 : Tw.gray600) : Tw.gray400),
              ),
            ),
          ]),
        ),
        LiveChatWidgetPreview(
          key: ValueKey(_previewKey),
          color: parseCssColor('${_settings['color'] ?? ''}'),
          image: _imagePreview,
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: dark ? Tw.gray800.withValues(alpha: .5) : Tw.gray50,
            border: Border(top: BorderSide(color: inner)),
          ),
          child: Text('Click the chat button inside the preview to see the widget open'.tr,
              textAlign: TextAlign.center, style: twText(10, lineHeight: 15, color: dark ? Tw.gray500 : Tw.gray400)),
        ),
      ]),
    );

    final wide = twColumns(context, lg: 3) == 3;

    return PageFrame(children: [
      Breadcrumb(items: [Crumb('Livechat'.tr, '/livechat'), Crumb('Settings'.tr, '/livechat/settings'), Crumb(widget.id)]),
      const SizedBox(height: 32),
      LcPageHeader(
        title: 'Customize Your Widget'.tr,
        subtitle: "Tailor Your Widgets to Perfectly Fit Your Website's Style and Functionality".tr,
      ),
      const SizedBox(height: 32),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: dark ? Tw.gray900 : Tw.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: panelBorder),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Need help?'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray700)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (icon, label, onTap) in helpButtons) _HelpButton(icon: icon, label: label, onTap: onTap),
          ]),
        ]),
      ),
      const SizedBox(height: 32),
      if (wide)
        LayoutBuilder(builder: (context, box) {
          final col = (box.maxWidth - 48) / 3;
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: col * 2 + 24, child: settingsPanel),
            const SizedBox(width: 24),
            SizedBox(width: col, child: previewPanel),
          ]);
        })
      else ...[
        settingsPanel,
        const SizedBox(height: 24),
        previewPanel,
      ],
      const SizedBox(height: 64),
    ]);
  }

  // ── Tabs ───────────────────────────────────────────────────────────────────

  Widget _tabContent() => switch (_activeTab) {
        0 => _appearance(),
        1 => _features(),
        2 => _triggers(),
        _ => _availability(),
      };

  Widget _twoCol(List<Widget> items, double gap) {
    final cols = twColumns(context, sm: 2);
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += cols) {
      if (rows.isNotEmpty) rows.add(SizedBox(height: gap));
      rows.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var c = 0; c < cols; c++) ...[
          if (c > 0) SizedBox(width: gap),
          Expanded(child: i + c < items.length ? items[i + c] : const SizedBox()),
        ],
      ]));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }

  Widget _numberField(TextEditingController c, String key) => LcInput(
        controller: c,
        number: true,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        focusBorder: false,
        onChanged: (v) => _set(key, _jsNumber(v)),
      );

  Widget _appearance() {
    final dark = context.isDark;
    final color = parseCssColor('${_settings['color'] ?? ''}');
    return _twoCol([
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _FieldLabel(label: 'Choose Widget Color'.tr, tooltip: 'Pick the primary color for your widget'.tr),
        Row(children: [
          _ColorSwatchInput(
            color: color != null && '${_settings['color']}'.length == 7 ? color : Colors.black,
            onChanged: (hex) {
              _setColor(hex);
              _colorText.text = hex;
            },
          ),
          const SizedBox(width: 8),
          Expanded(
            child: LcInput(
              controller: _colorText,
              placeholder: '#6610f2',
              focusBorder: false,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              onChanged: _setColor,
            ),
          ),
        ]),
      ]),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _FieldLabel(label: 'Property Image'.tr, tooltip: 'We recommend at least 512×512px'.tr),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: dark ? Tw.gray800 : Tw.gray50,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
          ),
          child: Row(children: [
            _PropertyThumb(image: _imagePreview),
            const SizedBox(width: 12),
            LcFocusable(
              onActivate: _pickImage,
              builder: (hover, focused) => AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: hover ? (dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50) : null,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: dark ? Tw.primary700 : Tw.primary300),
                  boxShadow: focused ? const [BoxShadow(color: Tw.primary300, spreadRadius: 2)] : null,
                ),
                child: Text('Choose file'.tr,
                    style: twText(14, weight: FontWeight.w500, color: dark ? Tw.primary400 : Tw.primary600)),
              ),
            ),
          ]),
        ),
      ]),
      _group('Widget Horizontal Alignment'.tr, 'Position the widget on the left or right side'.tr, 'horizontal_position',
          const [(/*tr*/ 'Widget Align Right', 'right'), (/*tr*/ 'Widget Align Left', 'left')]),
      _group('Widget Vertical Alignment'.tr, 'Position widget at top, middle or bottom'.tr, 'vertical_position',
          const [(/*tr*/ 'Bottom', 'bottom'), (/*tr*/ 'Top', 'top'), (/*tr*/ 'Middle', 'middle')]),
      _group('Widget Size'.tr, 'Choose the display size of your widget'.tr, 'select_size',
          const [(/*tr*/ 'Medium size', 'medium'), (/*tr*/ 'Large size', 'large'), (/*tr*/ 'Small size', 'small')]),
      _group('Button Radius'.tr, 'Choose the shape of the widget button'.tr, 'radius', const [
        (/*tr*/ 'Rounded', 'rounded'),
        (/*tr*/ 'Square', 'square'),
        (/*tr*/ 'Squircle Big', 'Squircle_big'),
        (/*tr*/ 'Squircle Small', 'Squircle_small'),
      ]),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _FieldLabel(label: 'Horizontal offset'.tr, tooltip: 'Horizontal distance from the edge in px'.tr),
        _numberField(_hOffset, 'horizontal_offset'),
      ]),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _FieldLabel(label: 'Vertical offset'.tr, tooltip: 'Vertical distance from the edge in px'.tr),
        _numberField(_vOffset, 'vertical_offset'),
      ]),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _FieldLabel(label: 'Pop out duration'.tr, tooltip: 'Time in seconds before widget pops out'.tr),
        _numberField(_popout, 'popoutTime'),
      ]),
      _group('On Click Behavior'.tr, null, 'onclick_behavior', const [
        (/*tr*/ 'Slide Widget', 'slide'),
        (/*tr*/ 'Popout Widget', 'popout'),
        (/*tr*/ 'Maximize Widget', 'maximize'),
      ]),
    ], 24);
  }

  Widget _group(String label, String? tip, String key, List<(String, String)> options) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _FieldLabel(label: label, tooltip: tip),
        _ButtonGroup(value: '${_settings[key]}', options: options, onChanged: (v) => _set(key, v)),
      ]);

  Widget _features() {
    final dark = context.isDark;
    const cards = [
      ('hide_desktopWidget', LucideIcons.monitor, /*tr*/ 'Hide on Desktop', /*tr*/ 'Hide the widget on desktop devices on load'),
      ('transition', LucideIcons.slidersVertical, /*tr*/ 'Widget Transition', /*tr*/ 'Add a smooth transition when the widget appears'),
      ('disable_sound', LucideIcons.volume2, /*tr*/ 'Disable Sound', /*tr*/ 'Mute audio notification sounds'),
      ('typing_function', LucideIcons.messageSquare, /*tr*/ 'Disable Typing Indicator', /*tr*/ 'Hide the typing indicator'),
      ('message_preview', LucideIcons.eye, /*tr*/ 'Disable Msg Preview', /*tr*/ 'Hide message preview notifications'),
      ('disable_emoji', LucideIcons.smile, /*tr*/ 'Disable Emoji Picker', /*tr*/ 'Remove the emoji picker from the chat'),
      ('disable_fileUpload', LucideIcons.paperclip, /*tr*/ 'Disable File Upload', /*tr*/ 'Prevent users from uploading files'),
      ('disable_chatRating', LucideIcons.star, /*tr*/ 'Disable Chat Rating', /*tr*/ 'Remove the chat rating feature'),
      ('email_trascript', LucideIcons.mail, /*tr*/ 'Disable Email Transcript', /*tr*/ 'Remove the email transcript option'),
      ('hide_mobileWidget', LucideIcons.smartphone, /*tr*/ 'Hide on Mobile', /*tr*/ 'Hide the widget on mobile devices on load'),
      ('hide_onOffline', LucideIcons.wifi, /*tr*/ 'Hide When Offline', /*tr*/ 'Hide the widget when no agents are online'),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Click each card to toggle the feature on or off for your widget.'.tr,
          style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
      const SizedBox(height: 16),
      _twoCol([
        for (final (key, icon, label, tip) in cards)
          _FeatureCard(
            icon: icon,
            label: label.tr,
            tooltip: tip.tr,
            value: _settings[key],
            onChanged: (v) => _set(key, v),
          ),
      ], 12),
    ]);
  }

  Widget _triggers() {
    final dark = context.isDark;
    final divider = dark ? Tw.gray800 : Tw.gray100;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _ToggleCard(
        checked: _settings['enableQuickResponses'] == true,
        onChanged: (v) => _set('enableQuickResponses', v),
        label: 'Enable Quick Responses'.tr,
        divider: divider,
        children: [
          _FieldLabel(label: 'Main Quick Message'.tr),
          LcInput(
            controller: _quickMessage,
            placeholder: 'Type a welcome or guidance message'.tr,
            focusBorder: false,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            onChanged: (v) => _set('quickresponse_mainMessage', v),
          ),
          const SizedBox(height: 16),
          _FieldLabel(label: 'Quick Response Delay (seconds)'.tr),
          _delaySelect('quickresponse_delay', const [
            ('0', /*tr*/ 'Immediately'),
            ('2', /*tr*/ 'After 2s'),
            ('5', /*tr*/ 'After 5s'),
            ('10', /*tr*/ 'After 10s'),
            ('15', /*tr*/ 'After 15s'),
            ('30', /*tr*/ 'After 30s'),
          ]),
          const SizedBox(height: 16),
          _FieldLabel(label: 'Quick Replies'.tr),
          _TagInput(
            placeholder: "Add quick reply (e.g. 'Yes', 'Schedule a call')".tr,
            value: _list(_settings['quickresponse_replies']),
            onChanged: (v) => _set('quickresponse_replies', v),
          ),
        ],
      ),
      const SizedBox(height: 24),
      _ToggleCard(
        checked: _settings['enableChatRescuer'] == true,
        onChanged: (v) => _set('enableChatRescuer', v),
        label: "Chat Rescuer: Auto respond if agents don't respond in time".tr,
        divider: divider,
        children: [
          _FieldLabel(label: 'Auto Response Message'.tr),
          LcInput(
            controller: _rescuerMessage,
            placeholder: "We'll be with you shortly!".tr,
            focusBorder: false,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            onChanged: (v) => _set('chatrescuer_message', v),
          ),
          const SizedBox(height: 16),
          _FieldLabel(label: 'Delay Time (seconds)'.tr),
          _delaySelect('chatrescuer_delay', const [
            ('10', /*tr*/ '10 seconds'),
            ('30', /*tr*/ '30 seconds'),
            ('60', /*tr*/ '1 minute'),
            ('120', /*tr*/ '2 minutes'),
            ('300', /*tr*/ '5 minutes'),
          ]),
        ],
      ),
    ]);
  }

  Widget _delaySelect(String key, List<(String, String)> options) => LcSelect<String>(
        value: '${_settings[key]}',
        options: [for (final (v, l) in options) LcOption(v, l.tr)],
        onChanged: (v) => _set(key, v),
        trigger: (label, open, hover, focused) => lcSelectBox(context, label: label, open: open, focused: focused),
      );

  Widget _availability() {
    final dark = context.isDark;
    const rows = [
      ('showWidgetDomain', /*tr*/ 'Show widget only on specific domains and/or URLs', 'url_include_list', /*tr*/ 'Enter Domain / URL'),
      ('hideWidgetDomain', /*tr*/ 'Hide widget on specific domains and/or URLs', 'url_exclude_list', /*tr*/ 'Enter Domain / URL'),
      ('showWidgetCountries', /*tr*/ 'Show widget only in specific countries', 'country_include_list', /*tr*/ 'Enter Country'),
      ('hideWidgetCountries', /*tr*/ 'Hide widget in specific countries', 'country_exclude_list', /*tr*/ 'Enter Country'),
      ('hideWidgetPlatforms', /*tr*/ 'Hide widget for users from specific platforms', 'platform_exclude_list',
          /*tr*/ 'Enter Platform (e.g., Facebook, Instagram)'),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, (toggleKey, label, listKey, placeholder)) in rows.indexed) ...[
        if (i > 0) const SizedBox(height: 20),
        _ToggleCard(
          checked: _settings[toggleKey] == true,
          onChanged: (v) => _set(toggleKey, v),
          label: label.tr,
          divider: dark ? Tw.gray800 : Tw.gray100,
          children: [
            _TagInput(
              placeholder: placeholder.tr,
              value: _list(_settings[listKey]),
              onChanged: (v) => _set(listKey, v),
            ),
          ],
        ),
      ],
    ]);
  }
}

// ── Pieces ───────────────────────────────────────────────────────────────────

class _TabButton extends StatelessWidget {
  const _TabButton({required this.def, required this.active, required this.onTap});

  final _TabDef def;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return LcFocusable(
      onActivate: onTap,
      builder: (hover, focused) {
        final fg = active
            ? Tw.white
            : hover
                ? (dark ? Tw.gray200 : Tw.gray700)
                : (dark ? Tw.gray400 : Tw.gray500);
        return Stack(clipBehavior: Clip.none, children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              color: active ? Tw.primary600 : (hover ? (dark ? Tw.gray700 : Tw.gray100) : (dark ? Tw.gray800 : Tw.gray50)),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [...?(active ? Tw.shadowMd : null), if (focused) const BoxShadow(color: Tw.primary300, spreadRadius: 2)],
            ),
            child: Column(children: [
              AnimatedScale(
                scale: active ? 1.1 : (hover ? 1.05 : 1),
                duration: const Duration(milliseconds: 200),
                child: Icon(def.icon, size: 20, color: fg),
              ),
              const SizedBox(height: 6),
              Text(def.label.tr,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: twText(12, lineHeight: 12, weight: FontWeight.w600, color: fg)),
              const SizedBox(height: 6),
              Text(def.desc.tr,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: twText(10,
                      lineHeight: 10, color: active ? Lc.primary200 : (dark ? Tw.gray500 : Tw.gray400))),
            ]),
          ),
          if (active)
            Positioned(
              bottom: -6,
              left: 0,
              right: 0,
              child: Center(child: CustomPaint(size: const Size(12, 6), painter: _ArrowPainter())),
            ),
        ]);
      },
    );
  }
}

/// The active tab's `rotate-45` square peeking out below it.
class _ArrowPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(p, Paint()..color = Tw.primary600);
  }

  @override
  bool shouldRepaint(_ArrowPainter old) => false;
}

class _NavButton extends StatelessWidget {
  const _NavButton({required this.label, required this.onTap, this.strong = false, this.trailing});

  final String label;
  final VoidCallback? onTap;
  final bool strong;
  final IconData? trailing;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final fg = strong ? (dark ? Tw.gray300 : Tw.gray700) : (dark ? Tw.gray400 : Tw.gray600);
    return LcFocusable(
      onActivate: onTap,
      builder: (hover, focused) => Opacity(
        opacity: onTap == null ? .4 : 1,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: hover ? (dark ? Tw.gray700 : Tw.gray100) : (dark ? Tw.gray800 : Tw.white),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
            boxShadow: focused ? const [BoxShadow(color: Tw.primary300, spreadRadius: 2)] : null,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: twText(14, weight: FontWeight.w500, color: fg)),
            if (trailing != null) ...[const SizedBox(width: 8), Icon(trailing, size: 16, color: fg)],
          ]),
        ),
      ),
    );
  }
}

class _HelpButton extends StatelessWidget {
  const _HelpButton({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return LcFocusable(
      onActivate: onTap,
      builder: (hover, focused) {
        final fg = hover ? (dark ? Tw.primary400 : Tw.primary700) : (dark ? Tw.gray300 : Tw.gray600);
        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: hover ? (dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50) : (dark ? Tw.gray800 : Tw.gray50),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
            boxShadow: focused ? const [BoxShadow(color: Tw.primary300, spreadRadius: 2)] : null,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 16, color: fg),
            const SizedBox(width: 8),
            Text(label, style: twText(14, weight: FontWeight.w500, color: fg)),
          ]),
        );
      },
    );
  }
}

/// FieldLabel: `text-sm font-semibold mb-2` plus the Info tip.
class _FieldLabel extends StatelessWidget {
  const _FieldLabel({required this.label, this.tooltip});

  final String label;
  final String? tooltip;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Flexible(
            child: Text(label,
                style: twText(14, weight: FontWeight.w600, color: context.isDark ? Tw.gray300 : Tw.gray700)),
          ),
          if (tooltip != null) ...[const SizedBox(width: 6), LcInfoTip(message: tooltip!)],
        ]),
      );
}

class _ButtonGroup extends StatelessWidget {
  const _ButtonGroup({required this.value, required this.options, required this.onChanged});

  final String value;
  final List<(String, String)> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final (label, v) in options)
        LcFocusable(
          onActivate: () => onChanged(v),
          builder: (hover, focused) {
            final active = value == v;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: active ? Tw.primary600 : (dark ? Tw.gray800 : Tw.white),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: active ? Tw.primary600 : (hover ? Tw.primary400 : (dark ? Tw.gray700 : Tw.gray200))),
                boxShadow: [...?(active ? Tw.shadowSm : null), if (focused) const BoxShadow(color: Tw.primary300, spreadRadius: 2)],
              ),
              child: Text(label.tr,
                  style: twText(14,
                      weight: FontWeight.w500,
                      color: active
                          ? Tw.white
                          : hover
                              ? (dark ? Tw.primary400 : Tw.primary600)
                              : (dark ? Tw.gray300 : Tw.gray700))),
            );
          },
        ),
    ]);
  }
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({required this.icon, required this.label, required this.tooltip, required this.value, required this.onChanged});

  final IconData icon;
  final String label;
  final String tooltip;
  final Object? value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final isOn = value == 'true';
    return LcFocusable(
      onActivate: () => onChanged(isOn ? 'false' : 'true'),
      builder: (hover, focused) => AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isOn ? (dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50) : (dark ? Tw.gray800.withValues(alpha: .5) : Tw.white),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            width: 2,
            color: isOn
                ? Tw.primary500
                : hover
                    ? (dark ? Tw.gray600 : Tw.gray300)
                    : (dark ? Tw.gray700 : Tw.gray200),
          ),
          boxShadow: [...?(isOn ? Tw.shadowSm : null), if (focused) const BoxShadow(color: Tw.primary300, spreadRadius: 2)],
        ),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: isOn ? (dark ? Lc.primary800 : Tw.primary100) : (dark ? Tw.gray700 : Tw.gray100),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon,
                size: 20, color: isOn ? (dark ? Tw.primary400 : Tw.primary600) : (dark ? Tw.gray500 : Tw.gray400)),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: twText(14,
                          weight: FontWeight.w600,
                          color: isOn ? (dark ? Tw.primary300 : Tw.primary700) : (dark ? Tw.gray300 : Tw.gray700))),
                ),
                const SizedBox(width: 6),
                LcInfoTip(message: tooltip),
              ]),
              const SizedBox(height: 2),
              Text(isOn ? 'Enabled'.tr : 'Disabled'.tr,
                  style: twText(12, color: isOn ? (dark ? Tw.primary400 : Tw.primary500) : (dark ? Tw.gray500 : Tw.gray400))),
            ]),
          ),
          const SizedBox(width: 16),
          // w-11 h-6 track, knob `mt-0.5` and translate-x-0.5 / 5 (it sits
          // 2px low, as on the web).
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 44,
            height: 24,
            decoration: BoxDecoration(
              color: isOn ? Tw.primary600 : (dark ? Tw.gray600 : Tw.gray200),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Stack(children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 200),
                left: isOn ? 22 : 4,
                top: 4,
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: const BoxDecoration(color: Tw.white, shape: BoxShape.circle, boxShadow: Tw.shadow),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// A `p-4 border rounded-xl` card with a Toggle; its fields show when on.
class _ToggleCard extends StatelessWidget {
  const _ToggleCard({required this.checked, required this.onChanged, required this.label, required this.divider, required this.children});

  final bool checked;
  final ValueChanged<bool> onChanged;
  final String label;
  final Color divider;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // <label> around the switch: clicking the text toggles too.
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onChanged(!checked),
            child: Row(children: [
              LcSwitch(value: checked, onChanged: onChanged),
              const SizedBox(width: 12),
              Expanded(
                child: Text(label, style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700)),
              ),
            ]),
          ),
        ),
        if (checked) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.only(top: 8),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: divider))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ],
      ]),
    );
  }
}

class _TagInput extends StatefulWidget {
  const _TagInput({required this.placeholder, required this.value, required this.onChanged});

  final String placeholder;
  final List<String> value;
  final ValueChanged<List<String>> onChanged;

  @override
  State<_TagInput> createState() => _TagInputState();
}

class _TagInputState extends State<_TagInput> {
  final _input = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _add() {
    final trimmed = _input.text.trim();
    if (trimmed.isNotEmpty && !widget.value.contains(trimmed)) {
      widget.onChanged([...widget.value, trimmed]);
      _input.clear();
    }
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.value.isNotEmpty) ...[
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (i, tag) in widget.value.indexed)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: dark ? Tw.primary700 : Lc.primary200),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(tag, style: twText(12, weight: FontWeight.w500, color: dark ? Tw.primary300 : Tw.primary700)),
                const SizedBox(width: 4),
                LcFocusable(
                  tooltip: 'Remove'.tr,
                  onActivate: () => widget.onChanged([...widget.value]..removeAt(i)),
                  builder: (hover, focused) =>
                      Icon(LucideIcons.x, size: 12, color: dark ? Tw.primary300 : Tw.primary700),
                ),
              ]),
            ),
        ]),
        const SizedBox(height: 8),
      ],
      Row(children: [
        Expanded(
          child: LcInput(
            controller: _input,
            focusNode: _focus,
            placeholder: widget.placeholder,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            onSubmitted: (_) => _add(),
          ),
        ),
        const SizedBox(width: 8),
        TwButton(
          onTap: _add,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          color: Tw.primary600,
          hoverColor: Tw.primary700,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(LucideIcons.plus, size: 16, color: Tw.white),
            const SizedBox(width: 4),
            Text('Add'.tr, style: twText(14, weight: FontWeight.w500, color: Tw.white)),
          ]),
        ),
      ]),
    ]);
  }
}

class _PropertyThumb extends StatelessWidget {
  const _PropertyThumb({required this.image});

  final String image;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final placeholder = Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(color: dark ? Tw.gray700 : Tw.gray200, borderRadius: BorderRadius.circular(4)),
      child: const Icon(LucideIcons.upload, size: 16, color: Tw.gray400),
    );
    if (image.isEmpty) return placeholder;
    final comma = image.indexOf(',');
    Widget img;
    if (image.startsWith('data:') && comma > 0) {
      try {
        img = Image.memory(base64Decode(image.substring(comma + 1)),
            width: 40, height: 40, fit: BoxFit.contain, errorBuilder: (_, _, _) => const SizedBox(width: 40, height: 40));
      } catch (_) {
        img = const SizedBox(width: 40, height: 40);
      }
    } else {
      img = Image.network(image, width: 40, height: 40, fit: BoxFit.contain,
          errorBuilder: (_, _, _) => const SizedBox(width: 40, height: 40));
    }
    return ClipRRect(borderRadius: BorderRadius.circular(4), child: img);
  }
}

/// `<input type="color">`: the swatch opens an HSV picker (the desktop has no
/// system colour dialog to call).
class _ColorSwatchInput extends StatelessWidget {
  const _ColorSwatchInput({required this.color, required this.onChanged});

  final Color color;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Popover(
      offset: const Offset(0, 6),
      anchor: (context, toggle, open) => LcFocusable(
        tooltip: 'Pick a colour'.tr,
        onActivate: toggle,
        builder: (hover, focused) => Container(
          width: 64,
          height: 40,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
            color: dark ? Tw.gray900 : Tw.white,
            boxShadow: focused || open ? const [BoxShadow(color: Tw.primary500, spreadRadius: 2)] : null,
          ),
          child: Container(
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: const Color(0x33000000)),
            ),
          ),
        ),
      ),
      panel: (context, close) => PopoverCard(
        width: 232,
        padding: const EdgeInsets.all(12),
        child: _HsvPicker(initial: color, onChanged: onChanged),
      ),
    );
  }
}

class _HsvPicker extends StatefulWidget {
  const _HsvPicker({required this.initial, required this.onChanged});

  final Color initial;
  final ValueChanged<String> onChanged;

  @override
  State<_HsvPicker> createState() => _HsvPickerState();
}

class _HsvPickerState extends State<_HsvPicker> {
  late HSVColor _hsv = HSVColor.fromColor(widget.initial);

  void _emit(HSVColor next) {
    setState(() => _hsv = next);
    widget.onChanged(cssHex(next.toColor()));
  }

  @override
  Widget build(BuildContext context) {
    const w = 208.0;
    const h = 140.0;
    void sv(Offset p) => _emit(_hsv.withSaturation((p.dx / w).clamp(0, 1)).withValue(1 - (p.dy / h).clamp(0, 1)));
    void hue(Offset p) => _emit(_hsv.withHue((p.dx / w).clamp(0, 1) * 360));
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      MouseRegion(
        cursor: SystemMouseCursors.precise,
        child: GestureDetector(
          onPanDown: (d) => sv(d.localPosition),
          onPanUpdate: (d) => sv(d.localPosition),
          child: SizedBox(
            width: w,
            height: h,
            child: Stack(children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    gradient: LinearGradient(
                        colors: [Colors.white, HSVColor.fromAHSV(1, _hsv.hue, 1, 1).toColor()]),
                  ),
                ),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    gradient: const LinearGradient(
                        begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.black]),
                  ),
                ),
              ),
              Positioned(
                left: _hsv.saturation * w - 6,
                top: (1 - _hsv.value) * h - 6,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                    boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 2)],
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
      const SizedBox(height: 10),
      MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onPanDown: (d) => hue(d.localPosition),
          onPanUpdate: (d) => hue(d.localPosition),
          child: SizedBox(
            width: w,
            height: 12,
            child: Stack(clipBehavior: Clip.none, children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    gradient: LinearGradient(colors: [
                      for (var d = 0; d <= 360; d += 60) HSVColor.fromAHSV(1, d.toDouble(), 1, 1).toColor(),
                    ]),
                  ),
                ),
              ),
              Positioned(
                left: _hsv.hue / 360 * w - 6,
                top: 0,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                    boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 2)],
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
      const SizedBox(height: 10),
      Row(children: [
        Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            color: _hsv.toColor(),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: const Color(0x33000000)),
          ),
        ),
        const SizedBox(width: 8),
        Text(cssHex(_hsv.toColor()),
            style: twText(12, color: context.isDark ? Tw.gray300 : Tw.gray700).copyWith(fontFamily: 'monospace')),
      ]),
    ]);
  }
}
