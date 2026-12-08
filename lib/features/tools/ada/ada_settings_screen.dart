import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/navigation/app_links.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/popover.dart';
import '../../../core/widgets/tw_breakpoints.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, twText;
import '../../shell/page_frame.dart';
import 'ada_api.dart';
import 'ada_widget_preview.dart';
import 'ada_widgets.dart';

const _tabs = [/*tr*/ 'Appearance', /*tr*/ 'Features', /*tr*/ 'Availability Restriction'];
const _progress = {'Appearance': .33, 'Features': .66, 'Availability Restriction': 1.0};

/// ada-compliance/settings/[id]/page.jsx — the three-step settings wizard
/// (Appearance, Features, Availability Restriction) beside a live preview.
class AdaComplianceSettingsScreen extends ConsumerStatefulWidget {
  const AdaComplianceSettingsScreen({super.key, required this.id});

  final String id;

  @override
  ConsumerState<AdaComplianceSettingsScreen> createState() => _AdaComplianceSettingsScreenState();
}

class _AdaComplianceSettingsScreenState extends ConsumerState<AdaComplianceSettingsScreen> {
  String _activeTab = 'Appearance';
  bool _loading = true;
  bool _saving = false;

  // Appearance
  String _color = '#6610f3';
  String _horizontalPosition = 'right';
  String _verticalPosition = 'bottom';
  String _selectSize = 'medium';
  String _radius = 'rounded';
  num _horizontalOffset = 20;
  num _verticalOffset = 20;
  num _popoutTime = 5;

  // Features
  bool _hideMobileWidget = false;
  bool _hideDesktopWidget = false;
  bool _disableSound = false;
  bool _transition = true;

  /// `widget.ada_status ?? 1`, kept as the API sent it: the Active/Inactive
  /// buttons compare with `=== 1`, so a string "1" lights neither.
  Object? _status = 1;

  // Availability Restriction
  bool _showDomain = false;
  List<String> _showDomainList = [];
  bool _hideDomain = false;
  List<String> _hideDomainList = [];
  bool _showCountry = false;
  List<String> _showCountryList = [];
  bool _hideCountry = false;
  List<String> _hideCountryList = [];
  bool _hidePlatform = false;
  List<String> _hidePlatformList = [];

  final _colorText = TextEditingController(text: '#6610f3');
  final _hOffsetText = TextEditingController(text: '20');
  final _vOffsetText = TextEditingController(text: '20');
  final _popoutText = TextEditingController(text: '5');
  final _footerTitle = TextEditingController();
  final _footerLink = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.id.isNotEmpty) _fetch();
  }

  @override
  void dispose() {
    for (final c in [_colorText, _hOffsetText, _vOffsetText, _popoutText, _footerTitle, _footerLink]) {
      c.dispose();
    }
    super.dispose();
  }

  static String _fmt(num n) => n == n.truncate() ? '${n.toInt()}' : '$n';

  /// `Number(x) || fallback` — 0, '' and junk all fall back.
  static num _numOr(Object? v, num fallback) {
    final n = v is num ? v : num.tryParse('${v ?? ''}'.trim().isEmpty ? '0' : '$v'.trim());
    return n == null || n == 0 || n.isNaN ? fallback : n;
  }

  static String _strOr(Object? v, String fallback) => v == null || v == '' || v == false || v == 0 ? fallback : '$v';

  Future<void> _fetch() async {
    try {
      final widgetData = await ref.read(adaApiProvider).fetchOne(widget.id);
      if (widgetData == null) throw StateError('no widget');
      final rawSettings = widgetData['ada_data_settings'];
      final decoded = jsonDecode(rawSettings is String && rawSettings.isNotEmpty ? rawSettings : '{}');
      final settings = decoded is Map ? decoded : const {};

      bool asBool(Object? v) => v == true || v == 'true';
      List<String> toList(Object? raw) => raw == null || raw == '' || raw == false
          ? <String>[]
          : '$raw'.split(',').where((s) => s.isNotEmpty).toList();

      if (!mounted) return;
      setState(() {
        _color = _strOr(settings['color'], '#6610f3');
        _horizontalPosition = _strOr(settings['horizontal_position'], 'right');
        _verticalPosition = _strOr(settings['vertical_position'], 'bottom');
        _selectSize = _strOr(settings['select_size'], 'medium');
        _radius = _strOr(settings['radius'], 'rounded');
        _horizontalOffset = _numOr(settings['horizontal_offset'], 20);
        _verticalOffset = _numOr(settings['vertical_offset'], 20);
        _popoutTime = _numOr(settings['popoutTime'], 5);
        _transition = settings['transition'] == true || settings['transition'] == 'true';
        _footerTitle.text = _strOr(settings['footerTitle'], '');
        _footerLink.text = _strOr(settings['footerLink'], '');
        _status = widgetData['ada_status'] ?? 1;

        _hideMobileWidget = asBool(settings['hide_mobileWidget']);
        _hideDesktopWidget = asBool(settings['hide_desktopWidget']);
        _disableSound = asBool(settings['disable_sound']);

        _showDomainList = toList(settings['url_include_list']);
        _hideDomainList = toList(settings['url_exclude_list']);
        _showCountryList = toList(settings['country_include_list']);
        _hideCountryList = toList(settings['country_exclude_list']);
        _hidePlatformList = toList(settings['platform_exclude_list']);
        _showDomain = _showDomainList.isNotEmpty;
        _hideDomain = _hideDomainList.isNotEmpty;
        _showCountry = _showCountryList.isNotEmpty;
        _hideCountry = _hideCountryList.isNotEmpty;
        _hidePlatform = _hidePlatformList.isNotEmpty;

        _colorText.text = _color;
        _hOffsetText.text = _fmt(_horizontalOffset);
        _vOffsetText.text = _fmt(_verticalOffset);
        _popoutText.text = _fmt(_popoutTime);
      });
    } catch (_) {
      // console.error only — the form keeps its defaults.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  static Object _json(num n) => n == n.truncate() && n.isFinite ? n.toInt() : n;

  Future<void> _submit() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final payload = {
        'status': _status,
        'data_settings': jsonEncode({
          'color': _color,
          'horizontal_position': _horizontalPosition,
          'vertical_position': _verticalPosition,
          'select_size': _selectSize,
          'radius': _radius,
          'horizontal_offset': _json(_horizontalOffset),
          'vertical_offset': _json(_verticalOffset),
          'popoutTime': _json(_popoutTime),
          'hide_mobileWidget': _hideMobileWidget,
          'hide_desktopWidget': _hideDesktopWidget,
          'disable_sound': _disableSound,
          'transition': _transition,
          'footerTitle': _footerTitle.text,
          'footerLink': _footerLink.text,
          'status': _status,
          'url_include_list': _showDomainList.join(','),
          'url_exclude_list': _hideDomainList.join(','),
          'country_include_list': _showCountryList.join(','),
          'country_exclude_list': _hideCountryList.join(','),
          'platform_exclude_list': _hidePlatformList.join(','),
        }),
      };
      await ref.read(adaApiProvider).update(widget.id, payload);
      if (mounted) showToast(context, 'Widget settings saved successfully!'.tr);
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message.isNotEmpty ? e.message : 'Failed to save settings.'.tr, error: true);
    } catch (_) {
      if (mounted) showToast(context, 'Failed to save settings.'.tr, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _goNext() {
    final i = _tabs.indexOf(_activeTab);
    if (i < _tabs.length - 1) setState(() => _activeTab = _tabs[i + 1]);
  }

  void _goPrev() {
    final i = _tabs.indexOf(_activeTab);
    if (i > 0) setState(() => _activeTab = _tabs[i - 1]);
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.id;
    final twoCol = twColumns(context, xl: 2) == 2;
    return PageFrame(children: [
      Breadcrumb(items: [
        Crumb('Ada Compliance'.tr, '/ada-compliance'),
        Crumb('Settings'.tr, '/ada-compliance/settings'),
        Crumb(id),
      ]),
      const SizedBox(height: 20),
      _header(id),
      const SizedBox(height: 20),
      if (_loading)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 96),
          child: Center(child: AdaSpinner(size: 32, color: Tw.primary600)),
        )
      else if (twoCol)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: _formCard()),
          const SizedBox(width: 20),
          SizedBox(width: AdaWidgetPreview.widgetW + AdaWidgetPreview.pad * 2 + 2, child: _previewCard()),
        ])
      else ...[
        _formCard(),
        const SizedBox(height: 20),
        _previewCard(),
      ],
      const SizedBox(height: 40),
    ]);
  }

  Widget _header(String id) {
    final dark = context.isDark;
    final title = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text('Accessibility Widget Settings'.tr,
          style: twText(20, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
      const SizedBox(height: 4),
      Text("Customize Your Website Accessibility Widget to Meet Every User's Needs".tr,
          style: twText(12, weight: FontWeight.w500, color: dark ? Tw.gray400 : Tw.gray600)),
    ]);
    final actions = Wrap(spacing: 8, runSpacing: 8, children: [
      AdaHelpPill(
        small: true,
        label: 'Read Guide'.tr,
        icon: LucideIcons.bookOpen,
        onTap: () => AppLinks.openExternal('https://docs.woxelo.com/ada'),
      ),
      AdaHelpPill(
        small: true,
        label: 'Talk To Us'.tr,
        icon: LucideIcons.phone,
        onTap: () => AppLinks.openExternal('https://woxelo.com/contact'),
      ),
      AdaHelpPill(
        small: true,
        label: 'Copy Widget Code'.tr,
        icon: LucideIcons.codeXml,
        onTap: () => adaGo(context, '/ada-compliance/code/$id'),
      ),
    ]);
    if (twColumns(context, lg: 2) == 2) {
      return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: title),
        const SizedBox(width: 16),
        Flexible(child: actions),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [title, const SizedBox(height: 16), actions]);
  }

  // ── Form card ──────────────────────────────────────────────────────────────

  Widget _formCard() {
    final dark = context.isDark;
    final divider = dark ? Tw.darkBorder : Tw.gray200;
    return Container(
      decoration: adaCard(context),
      child: Stack(clipBehavior: Clip.none, children: [
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Room for the wizard header (38px tall, pulled up 16px) + mt-3.
          const SizedBox(height: 22 + 12),
          Container(
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: divider))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [for (final tab in _tabs) Expanded(child: _tabButton(tab))]),
              Container(
                height: 4,
                color: dark ? Tw.gray800 : Tw.gray100,
                alignment: Alignment.centerLeft,
                child: LayoutBuilder(
                  builder: (context, box) => AnimatedContainer(
                    duration: const Duration(milliseconds: 500),
                    width: box.maxWidth * _progress[_activeTab]!,
                    color: Tw.primary600,
                  ),
                ),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              switch (_activeTab) {
                'Appearance' => _appearance(),
                'Features' => _features(),
                _ => _availability(),
              },
              const SizedBox(height: 20),
              _wizardNav(),
            ]),
          ),
        ]),
        Positioned(top: -16, left: 0, right: 0, child: Center(child: _wizardHeader())),
      ]),
    );
  }

  Widget _wizardHeader() {
    final dark = context.isDark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
        boxShadow: Tw.shadowSm,
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(LucideIcons.settings, size: 16, color: Tw.gray400),
        const SizedBox(width: 6),
        Text('Widget'.tr, style: twText(16, weight: FontWeight.w300, color: Tw.gray400)),
        const SizedBox(width: 6),
        Text('Settings'.tr, style: twText(16, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
      ]),
    );
  }

  Widget _tabButton(String tab) {
    final dark = context.isDark;
    final active = _activeTab == tab;
    return AdaButton(
      onTap: () => setState(() => _activeTab = tab),
      radius: 0,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      color: active ? (dark ? Tw.primary900.withValues(alpha: .1) : Tw.primary50) : null,
      builder: (hover) => Text(tab.tr,
          textAlign: TextAlign.center,
          style: twText(12,
              weight: FontWeight.w600,
              color: active
                  ? Tw.primary600
                  : hover
                      ? (dark ? Tw.gray200 : Tw.gray700)
                      : (dark ? Tw.gray400 : Tw.gray500))),
    );
  }

  /// `grid grid-cols-1 sm:grid-cols-2 gap-x-4 gap-y-3.5`; `true` spans both.
  Widget _grid(List<(Widget, bool)> items) {
    final two = twColumns(context, sm: 2) == 2;
    final rows = <Widget>[];
    var i = 0;
    while (i < items.length) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 14));
      final (w, span) = items[i];
      if (!two || span || i + 1 >= items.length || items[i + 1].$2) {
        rows.add(two && !span ? Row(children: [Expanded(child: w), const SizedBox(width: 16), const Spacer()]) : w);
        i++;
      } else {
        rows.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: w),
          const SizedBox(width: 16),
          Expanded(child: items[i + 1].$1),
        ]));
        i += 2;
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }

  Widget _field(String label, Widget child) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(label,
              style: twText(12, weight: FontWeight.w600, color: context.isDark ? Tw.gray300 : Tw.gray700)),
        ),
        child,
      ]);

  /// `<input type="number">` bound to [Number(e.target.value)]: an emptied
  /// field snaps back to 0.
  Widget _numberInput(TextEditingController c, String placeholder, ValueChanged<num> set) => AdaInput(
        controller: c,
        style: AdaFieldStyle.settings,
        placeholder: placeholder,
        keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[-0-9.eE]'))],
        onChanged: (v) {
          if (v.isEmpty) {
            c.text = '0';
            c.selection = const TextSelection.collapsed(offset: 1);
            setState(() => set(0));
            return;
          }
          final n = num.tryParse(v);
          if (n != null) setState(() => set(n));
        },
        onSubmitted: (_) => _submit(),
      );

  Widget _appearance() {
    return _grid([
      (_field('Widget Color'.tr, _colorField()), false),
      (
        _field(
          'Horizontal Alignment'.tr,
          _ButtonGroup(
            value: _horizontalPosition,
            onChanged: (v) => setState(() => _horizontalPosition = v),
            options: const [(/*tr*/ 'Align Right', 'right'), (/*tr*/ 'Align Left', 'left')],
          ),
        ),
        false
      ),
      (
        _field(
          'Vertical Alignment'.tr,
          _ButtonGroup(
            value: _verticalPosition,
            onChanged: (v) => setState(() => _verticalPosition = v),
            options: const [(/*tr*/ 'Bottom', 'bottom'), (/*tr*/ 'Top', 'top'), (/*tr*/ 'Middle', 'middle')],
          ),
        ),
        false
      ),
      (
        _field(
          'Widget Size'.tr,
          _ButtonGroup(
            value: _selectSize,
            onChanged: (v) => setState(() => _selectSize = v),
            options: const [(/*tr*/ 'Medium', 'medium'), (/*tr*/ 'Large', 'large'), (/*tr*/ 'Small', 'small')],
          ),
        ),
        false
      ),
      (
        _field(
          'Button Radius Shape'.tr,
          _ButtonGroup(
            value: _radius,
            onChanged: (v) => setState(() => _radius = v),
            options: const [
              (/*tr*/ 'Rounded', 'rounded'),
              (/*tr*/ 'Square', 'square'),
              (/*tr*/ 'Squircle Big', 'Squircle_big'),
              (/*tr*/ 'Squircle Small', 'Squircle_small'),
            ],
          ),
        ),
        true
      ),
      (_field('Horizontal Offset'.tr, _numberInput(_hOffsetText, 'e.g. 20'.tr, (n) => _horizontalOffset = n)), false),
      (_field('Vertical Offset'.tr, _numberInput(_vOffsetText, 'e.g. 20'.tr, (n) => _verticalOffset = n)), false),
      (_field('Popout Time (seconds)'.tr, _numberInput(_popoutText, 'e.g. 5'.tr, (n) => _popoutTime = n)), false),
    ]);
  }

  Widget _colorField() {
    final dark = context.isDark;
    // <input type="color"> shows black for a value it can't parse.
    final swatch = adaParseCssColor(_color) ?? Colors.black;
    return SizedBox(
      height: 36,
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Popover(
          offset: const Offset(0, 4),
          anchor: (context, toggle, open) => AdaTap(
            onTap: toggle,
            tooltip: 'Pick widget colour'.tr,
            builder: (hover, focused) => Container(
              width: 48,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: dark ? Tw.gray800 : Tw.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
                boxShadow: open || focused ? const [BoxShadow(color: Tw.primary500, spreadRadius: 2)] : null,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(color: swatch, borderRadius: BorderRadius.circular(3)),
              ),
            ),
          ),
          panel: (context, close) => _ColorPalette(
            value: _color,
            onPick: (hex) {
              close();
              setState(() {
                _color = hex;
                _colorText.text = hex;
              });
            },
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: AdaInput(
            controller: _colorText,
            style: AdaFieldStyle.settings,
            maxLength: 7,
            height: 36,
            onChanged: (v) => setState(() => _color = v),
            onSubmitted: (_) => _submit(),
          ),
        ),
      ]),
    );
  }

  Widget _boolGroup(bool value, ValueChanged<bool> set) => _ButtonGroup(
        value: '$value',
        onChanged: (v) => setState(() => set(v == 'true')),
        options: const [(/*tr*/ 'True', 'true'), (/*tr*/ 'False', 'false')],
      );

  Widget _features() {
    final dark = context.isDark;
    Widget statusButton(String label, Object value, Color activeColor) {
      final active = _status == value;
      return Expanded(
        child: AdaButton(
          onTap: () => setState(() => _status = value),
          radius: 0,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          color: active ? activeColor : (dark ? Tw.darkCard : Tw.white),
          hoverColor: active ? null : (dark ? Tw.gray800 : Tw.gray50),
          builder: (_) => Text(label,
              textAlign: TextAlign.center,
              style: twText(12, weight: FontWeight.w500, color: active ? Tw.white : (dark ? Tw.gray300 : Tw.gray700))),
        ),
      );
    }

    final two = twColumns(context, sm: 2) == 2;
    return _grid([
      (_field('Hide Widget on Load in Mobile'.tr, _boolGroup(_hideMobileWidget, (v) => _hideMobileWidget = v)), false),
      (_field('Hide on Desktop'.tr, _boolGroup(_hideDesktopWidget, (v) => _hideDesktopWidget = v)), false),
      (_field('Disable Sound Notification'.tr, _boolGroup(_disableSound, (v) => _disableSound = v)), false),
      (_field('Transition'.tr, _boolGroup(_transition, (v) => _transition = v)), false),
      (
        _field(
          'Footer Text'.tr,
          AdaInput(
            controller: _footerTitle,
            style: AdaFieldStyle.settings,
            placeholder: 'Enter widget footer text'.tr,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submit(),
          ),
        ),
        false
      ),
      (
        _field(
          'Statement Link'.tr,
          AdaInput(
            controller: _footerLink,
            style: AdaFieldStyle.settings,
            placeholder: 'Enter widget footer link'.tr,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submit(),
          ),
        ),
        false
      ),
      (
        _field(
          'Status'.tr,
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              width: two ? 208 : double.infinity,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
              ),
              child: Row(children: [
                statusButton('Active'.tr, 1, AdaColors.green600),
                statusButton('Inactive'.tr, 0, Tw.red500),
              ]),
            ),
          ),
        ),
        true
      ),
    ]);
  }

  Widget _availability() {
    final items = [
      (
        _showDomain,
        (bool v) => _showDomain = v,
        'Show widget only on specific domains and/or URLs'.tr,
        _showDomainList,
        (List<String> l) => _showDomainList = l,
        'Enter Domain / URL'.tr,
      ),
      (
        _hideDomain,
        (bool v) => _hideDomain = v,
        'Hide widget on specific domains and/or URLs'.tr,
        _hideDomainList,
        (List<String> l) => _hideDomainList = l,
        'Enter Domain / URL'.tr,
      ),
      (
        _showCountry,
        (bool v) => _showCountry = v,
        'Show widget only in specific countries'.tr,
        _showCountryList,
        (List<String> l) => _showCountryList = l,
        'Enter Country'.tr,
      ),
      (
        _hideCountry,
        (bool v) => _hideCountry = v,
        'Hide widget in specific countries'.tr,
        _hideCountryList,
        (List<String> l) => _hideCountryList = l,
        'Enter Country'.tr,
      ),
      (
        _hidePlatform,
        (bool v) => _hidePlatform = v,
        'Hide widget for users from specific platforms'.tr,
        _hidePlatformList,
        (List<String> l) => _hidePlatformList = l,
        'Enter Platform (e.g., Facebook, Instagram)'.tr,
      ),
    ];
    final dark = context.isDark;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, (toggle, setToggle, label, list, setList, placeholder)) in items.indexed) ...[
        if (i > 0) const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // <label> around the switch: clicking the text toggles it too.
            Row(children: [
              AdaSwitch(small: true, value: toggle, onChanged: () => setState(() => setToggle(!toggle))),
              const SizedBox(width: 12),
              Flexible(
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () => setState(() => setToggle(!toggle)),
                    child: Text(label, style: twText(12, color: dark ? Tw.gray300 : Tw.gray700)),
                  ),
                ),
              ),
            ]),
            if (toggle) ...[
              const SizedBox(height: 10),
              _TagInput(
                placeholder: placeholder,
                value: list,
                onChanged: (l) => setState(() => setList(l)),
              ),
            ],
          ]),
        ),
      ],
    ]);
  }

  Widget _wizardNav() {
    final dark = context.isDark;
    Widget navButton(String label, VoidCallback? onTap) => AdaButton(
          onTap: onTap,
          disabledOpacity: .4,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          hoverColor: dark ? Tw.gray800 : Tw.gray100,
          builder: (hover) => Text(label,
              style: twText(12,
                  weight: FontWeight.w500,
                  color: hover ? (dark ? Tw.white : Tw.gray900) : (dark ? Tw.gray400 : Tw.gray600))),
        );

    return Container(
      padding: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: dark ? Tw.darkBorder : Tw.gray100))),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 12,
        children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            navButton('« First'.tr, () => setState(() => _activeTab = _tabs.first)),
            const SizedBox(width: 4),
            navButton('‹ Back'.tr, _activeTab == _tabs.first ? null : _goPrev),
          ]),
          AdaButton(
            onTap: _saving ? null : _submit,
            disabledOpacity: .6,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: Tw.primary600,
            hoverColor: Tw.primary700,
            shadow: Tw.shadowSm,
            builder: (_) => Row(mainAxisSize: MainAxisSize.min, children: [
              if (_saving) const AdaSpinner(size: 14) else const Icon(LucideIcons.save, size: 14, color: Tw.white),
              const SizedBox(width: 6),
              Text(_saving ? 'Saving...'.tr : 'Save Changes'.tr,
                  style: twText(12, weight: FontWeight.w600, color: Tw.white)),
            ]),
          ),
          Row(mainAxisSize: MainAxisSize.min, children: [
            navButton('Next ›'.tr, _activeTab == _tabs.last ? null : _goNext),
            const SizedBox(width: 4),
            navButton('Last »'.tr, () => setState(() => _activeTab = _tabs.last)),
          ]),
        ],
      ),
    );
  }

  // ── Preview ────────────────────────────────────────────────────────────────

  Widget _previewCard() {
    final dark = context.isDark;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: adaCard(context),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: dark ? Tw.darkBorder : Tw.gray200))),
          child: Row(children: [
            const Icon(LucideIcons.eye, size: 14, color: Tw.gray400),
            const SizedBox(width: 8),
            Text('Live Preview'.tr, style: twText(12, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray700)),
          ]),
        ),
        AdaWidgetPreview(
          color: _color,
          horizontalPosition: _horizontalPosition,
          verticalPosition: _verticalPosition,
          selectSize: _selectSize,
          radius: _radius,
          horizontalOffset: _horizontalOffset,
          verticalOffset: _verticalOffset,
        ),
      ]),
    );
  }
}

// ── ButtonGroup ──────────────────────────────────────────────────────────────

/// `flex rounded-lg border overflow-hidden` segmented control. ←/→ move the
/// selection when it has focus.
class _ButtonGroup extends StatelessWidget {
  const _ButtonGroup({required this.options, required this.value, required this.onChanged});

  final List<(String, String)> options;
  final String value;
  final ValueChanged<String> onChanged;

  void _step(int delta) {
    final i = options.indexWhere((o) => o.$2 == value);
    final next = (i < 0 ? 0 : i + delta).clamp(0, options.length - 1);
    if (options[next].$2 != value) onChanged(options[next].$2);
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _step(-1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _step(1),
      },
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
        ),
        child: Row(children: [
          for (final (label, v) in options)
            Expanded(
              child: AdaButton(
                onTap: () => onChanged(v),
                radius: 0,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                color: v == value ? Tw.primary600 : (dark ? Tw.darkCard : Tw.white),
                hoverColor: v == value ? null : (dark ? Tw.gray800 : Tw.gray50),
                builder: (_) => Text(label.tr,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: twText(12,
                        weight: FontWeight.w500, color: v == value ? Tw.white : (dark ? Tw.gray300 : Tw.gray700))),
              ),
            ),
        ]),
      ),
    );
  }
}

// ── TagInput ─────────────────────────────────────────────────────────────────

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

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _add() {
    final trimmed = _input.text.trim();
    if (trimmed.isNotEmpty && !widget.value.contains(trimmed)) {
      widget.onChanged([...widget.value, trimmed]);
      _input.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.value.isNotEmpty) ...[
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final item in widget.value)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(item, style: twText(12, weight: FontWeight.w500, color: dark ? Tw.primary300 : Tw.primary700)),
                const SizedBox(width: 6),
                AdaTap(
                  tooltip: 'Remove {item}'.trf({'item': item}),
                  onTap: () => widget.onChanged(widget.value.where((v) => v != item).toList()),
                  builder: (hover, _) =>
                      Icon(LucideIcons.x, size: 12, color: dark ? Tw.primary300 : Tw.primary700),
                ),
              ]),
            ),
        ]),
        const SizedBox(height: 8),
      ],
      Row(children: [
        Expanded(
          child: AdaInput(
            controller: _input,
            style: AdaFieldStyle.tag,
            placeholder: widget.placeholder,
            onSubmitted: (_) => _add(),
          ),
        ),
        const SizedBox(width: 8),
        AdaButton(
          onTap: _add,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          color: Tw.primary600,
          hoverColor: Tw.primary700,
          builder: (_) => Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(LucideIcons.plus, size: 14, color: Tw.white),
            const SizedBox(width: 4),
            Text('Add'.tr, style: twText(12, weight: FontWeight.w600, color: Tw.white)),
          ]),
        ),
      ]),
    ]);
  }
}

// ── Colour picker ────────────────────────────────────────────────────────────

/// Stands in for the browser's native colour dialog: a swatch grid. Any
/// other colour can still be typed into the hex field beside it.
class _ColorPalette extends StatelessWidget {
  const _ColorPalette({required this.value, required this.onPick});

  final String value;
  final ValueChanged<String> onPick;

  static const _colors = [
    Color(0xFF6610F3), Color(0xFF3669EC), Color(0xFF1D1D67), Color(0xFF2563EB), Color(0xFF0EA5E9), Color(0xFF06B6D4),
    Color(0xFF14B8A6), Color(0xFF10B981), Color(0xFF22C55E), Color(0xFF84CC16), Color(0xFFEAB308), Color(0xFFF59E0B),
    Color(0xFFF97316), Color(0xFFEF4444), Color(0xFFDC2626), Color(0xFFEC4899), Color(0xFFD946EF), Color(0xFFA855F7),
    Color(0xFF8B5CF6), Color(0xFF6366F1), Color(0xFF111827), Color(0xFF374151), Color(0xFF6B7280), Color(0xFF000000),
  ];

  @override
  Widget build(BuildContext context) {
    final current = adaParseCssColor(value);
    return PopoverCard(
      width: 232,
      radius: 8,
      padding: const EdgeInsets.all(12),
      child: Wrap(spacing: 8, runSpacing: 8, children: [
        for (final c in _colors)
          AdaTap(
            tooltip: adaHex(c),
            onTap: () => onPick(adaHex(c)),
            builder: (hover, focused) => Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: c,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: current == c || focused ? Tw.primary500 : (hover ? Tw.gray400 : Colors.transparent),
                  width: 2,
                ),
              ),
            ),
          ),
      ]),
    );
  }
}
