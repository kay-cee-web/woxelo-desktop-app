import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/navigation/app_links.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../../core/widgets/popover.dart';
import '../projects/widgets/react_project_card.dart' show Tw, TwButton, showConfirmDialog, twText;
import 'app_converter_api.dart';
import 'app_converter_session.dart';
import 'converter_fields.dart';
import 'converter_icons.dart';
import 'converter_phone_preview.dart';
import 'icon_fit_dialog.dart';
import 'qr_code.dart';

/// ConverterSettingsPanel.jsx: the settings column, as in backend's reference
/// page. A list of sections with a one-line summary each, and the open
/// section's form. Design changes go into the app's `config`, which the
/// preview shows at once and which saves by itself. Key files, the version,
/// uploads, push and builds have routes of their own.

/// STYLE_INFO.
const converterTabStyles = <String, (String, String)>{
  'classic': (/*tr*/ 'Classic', /*tr*/ 'Icon over label, soft pill on the active tab'),
  'pill': (/*tr*/ 'Pill', /*tr*/ 'The active tab becomes a solid pill'),
  'floating': (/*tr*/ 'Floating', /*tr*/ 'A rounded bar lifted off the bottom'),
  'minimal': (/*tr*/ 'Minimal', /*tr*/ 'Icons only, a dot marks the active tab'),
  'underline': (/*tr*/ 'Underline', /*tr*/ 'Flat bar, accent line on the active tab'),
};

class ConverterSection {
  const ConverterSection(this.title, this.icon, this.light, this.tone, this.darkTone, this.group);

  final String title;
  final IconData icon;

  /// The tile's light background, its icon in light, and its icon in dark.
  final Color light;
  final Color tone;
  final Color darkTone;
  final String group;
}

/// SECTIONS, in order. Titles and groups are English (the group is compared);
/// translate where drawn.
const converterSections = <String, ConverterSection>{
  'info': ConverterSection(/*tr*/ 'App info', LucideIcons.appWindow, Color(0xFFEFF6FF), Color(0xFF2563EB), Color(0xFF93C5FD), /*tr*/ 'Design'),
  'look': ConverterSection(/*tr*/ 'Colours & splash', LucideIcons.palette, Color(0xFFFDF2F8), Color(0xFFDB2777), Color(0xFFF9A8D4), /*tr*/ 'Design'),
  'tabs': ConverterSection(/*tr*/ 'Tab bar', LucideIcons.panelBottom, Color(0xFFF5F3FF), Color(0xFF7C3AED), Color(0xFFC4B5FD), /*tr*/ 'Design'),
  'behavior': ConverterSection(/*tr*/ 'How it behaves', LucideIcons.slidersHorizontal, Color(0xFFF0FDFA), Color(0xFF0F766E), Color(0xFF5EEAD4), /*tr*/ 'Design'),
  'push': ConverterSection(/*tr*/ 'Push notifications', LucideIcons.bell, Color(0xFFFFF7ED), Color(0xFFEA580C), Color(0xFFFDBA74), /*tr*/ 'Features'),
  'admob': ConverterSection(/*tr*/ 'AdMob ads', LucideIcons.megaphone, Color(0xFFF0FDF4), Color(0xFF15803D), Color(0xFF86EFAC), /*tr*/ 'Features'),
  'biometric': ConverterSection(/*tr*/ 'Face ID & fingerprint', LucideIcons.fingerprint, Color(0xFFEEF2FF), Color(0xFF4F46E5), Color(0xFFA5B4FC), /*tr*/ 'Features'),
  'links': ConverterSection(/*tr*/ 'Deep links', LucideIcons.link2, Color(0xFFFFF1F2), Color(0xFFE11D48), Color(0xFFFDA4AF), /*tr*/ 'Features'),
  'ios': ConverterSection(/*tr*/ 'iOS signing', LucideIcons.apple, Color(0xFFF1F5F9), Color(0xFF1E293B), Color(0xFFE2E8F0), /*tr*/ 'Publish'),
  'build': ConverterSection(/*tr*/ 'Build & download', LucideIcons.package, Color(0xFFEFF6FF), Color(0xFF2563EB), Color(0xFF93C5FD), /*tr*/ 'Publish'),
};

const _imageTypes = ['png', 'jpg', 'jpeg', 'webp'];
const _green600 = Color(0xFF16A34A);
const _slate900 = Color(0xFF0F172A);

/// JS truthiness, for flags and file markers the backend may send as either.
bool _has(Object? v) => v != null && v != false && v != '' && v != 0;

String _when(Object? iso) {
  final at = DateTime.tryParse('${iso ?? ''}');
  return at == null ? '' : DateFormat('MMM d, h:mm a').format(at.toLocal());
}

List<String> _missing(Json app, String platform) {
  final list = asJson(app['missing'])[platform];
  return list is List ? [for (final m in list) '$m'] : const [];
}

/// summary: a section's line in the list.
String converterSummary(String key, Json app, Json config) {
  final secrets = asJson(app['secrets']);
  bool on(String path) => getPath(config, '$path.enabled') == true;
  switch (key) {
    case 'info':
      return '${getPath(config, 'app.bundle_id') ?? ''} · v${_has(app['version_name']) ? app['version_name'] : '1.0.0'}';
    case 'look':
      final splash = on('splash') ? 'Splash on'.tr : 'No splash'.tr;
      return on('header') ? '{splash} · top bar'.trf({'splash': splash}) : splash;
    case 'tabs':
      if (!on('tabs')) return 'Off'.tr;
      final style = '${getPath(config, 'tabs.style') ?? ''}';
      final styleName = converterTabStyles[style]?.$1.tr ?? style;
      final count = asJsonList(getPath(config, 'tabs.items')).length;
      return count == 1
          ? '1 tab · {style}'.trf({'style': styleName})
          : '{count} tabs · {style}'.trf({'count': count, 'style': styleName});
    case 'behavior':
      final pull = getPath(config, 'behavior.pull_to_refresh') == true;
      final offline = getPath(config, 'behavior.offline_screen') == true;
      if (pull && offline) return 'Pull to refresh · offline screen'.tr;
      if (pull) return 'Pull to refresh'.tr;
      if (offline) return 'offline screen'.tr;
      return 'Default'.tr;
    case 'push':
      if (!on('push')) return 'Off'.tr;
      return _has(secrets['google_services']) || _has(secrets['google_service_plist']) ? 'On'.tr : 'On · needs Firebase files'.tr;
    case 'admob':
      return on('admob') ? 'On'.tr : 'Off'.tr;
    case 'biometric':
      return on('biometric') ? 'On'.tr : 'Off'.tr;
    case 'links':
      final hosts = getPath(config, 'deep_links.hosts');
      return on('deep_links') ? (hosts is List ? hosts.join(', ') : '') : 'Off'.tr;
    case 'ios':
      return _has(secrets['asc_key']) ? 'Key {id}'.trf({'id': secrets['asc_key_id'] ?? ''}) : 'Not set up'.tr;
    case 'build':
      final latest = asJsonList(app['builds']).firstOrNull;
      // The status word is the backend's.
      return latest == null ? 'No builds yet'.tr : '${latest['platform'] == 'ios' ? 'iOS' : 'Android'} ${latest['status']}';
  }
  return '';
}

/// needsAttention.
bool converterNeedsAttention(String key, Json app, Json config) {
  final missing = [..._missing(app, 'android'), ..._missing(app, 'ios')];
  return switch (key) {
    'info' => !_has(getPath(config, 'icon.url')),
    'push' => getPath(config, 'push.enabled') == true && missing.any((m) => m.contains('Push')),
    'admob' => getPath(config, 'admob.enabled') == true && missing.any((m) => m.contains('AdMob')),
    _ => false,
  };
}

/// sectionFor: where a missing item is fixed.
String converterSectionFor(String text) {
  bool has(String word) => text.toLowerCase().contains(word);
  if (has('icon')) return 'info';
  if (has('push')) return 'push';
  if (has('admob')) return 'admob';
  if (has('app store connect')) return 'ios';
  return 'info';
}

/// Where a build's download opens; tests override it.
final converterOpenUrlProvider = Provider<Future<void> Function(String url)>((ref) => (url) async {
  await AppLinks.openExternal(url);
});

class ConverterSettingsPanel extends ConsumerStatefulWidget {
  const ConverterSettingsPanel({
    super.key,
    required this.session,
    required this.app,
    required this.config,
    required this.section,
    required this.onSection,
    required this.onClose,
    required this.preview,
    required this.onOffline,
  });

  final AppConverterSession session;
  final Json app;
  final Json config;

  /// The open section, or null for the list.
  final String? section;
  final ValueChanged<String?> onSection;
  final VoidCallback onClose;
  final ConverterPreviewController preview;

  /// "See it in the preview": shows the offline screen.
  final VoidCallback onOffline;

  @override
  ConsumerState<ConverterSettingsPanel> createState() => _ConverterSettingsPanelState();
}

class _ConverterSettingsPanelState extends ConsumerState<ConverterSettingsPanel> {
  String _busyKey = '';
  int? _openIcon;
  Json? _pushInfo;
  bool _advanced = false;
  late final _version = TextEditingController(text: _has(widget.app['version_name']) ? '${widget.app['version_name']}' : '1.0.0');

  AppConverterSession get _session => widget.session;
  AppConverterApi get _api => _session.api;
  String get _slug => _session.slug;
  Json get _app => widget.app;
  Json get _config => widget.config;
  Json get _secrets => asJson(_app['secrets']);
  ConverterFields get _fields => ConverterFields(_config, _session.setConfig);

  @override
  void initState() {
    super.initState();
    _version.addListener(() => setState(() {}));
    if (_wantsPush(widget)) unawaited(_loadPush());
  }

  @override
  void didUpdateWidget(ConverterSettingsPanel old) {
    super.didUpdateWidget(old);
    if (_pushInfo == null && _wantsPush(widget) && !_wantsPush(old)) unawaited(_loadPush());
  }

  @override
  void dispose() {
    _version.dispose();
    super.dispose();
  }

  static bool _wantsPush(ConverterSettingsPanel w) => w.section == 'push' && getPath(w.config, 'push.enabled') == true;

  Future<void> _loadPush() async {
    try {
      final info = await _api.push(_slug);
      if (mounted) setState(() => _pushInfo = info);
    } on ApiException catch (e) {
      _session.notify(e.message);
    }
  }

  void _success(String message) => _session.onSuccess?.call(message);

  /// Resolves whether [task] went through; a refusal is shown as the backend put it.
  Future<bool> _run(String key, Future<void> Function() task) async {
    setState(() => _busyKey = key);
    try {
      await task();
      return true;
    } on ApiException catch (e) {
      _session.notify(e.message);
      return false;
    } finally {
      if (mounted) setState(() => _busyKey = '');
    }
  }

  Future<void> _pick(List<String> extensions, Future<void> Function(PickedUpload file) use) async {
    final PickedUpload? file;
    try {
      file = await ref.read(converterFilePickerProvider)(extensions);
    } catch (_) {
      _session.notify('That file could not be read.'.tr);
      return;
    }
    if (file != null && mounted) await use(file);
  }

  Future<void> _uploadImage(String kind, PickedUpload file) => _run(kind, () async {
    final saved = await _api.upload(_slug, file, kind);
    if (saved == null) return;
    _session.updateConfig((next) {
      next['icon'] = {...asJson(next['icon']), 'url': getPath(saved, 'icon.url') ?? getPath(next, 'icon.url')};
      next['splash'] = {...asJson(next['splash']), 'logo_url': getPath(saved, 'splash.logo_url') ?? getPath(next, 'splash.logo_url')};
    });
    _success(kind == 'icon' ? 'Icon updated.'.tr : 'Splash logo updated.'.tr);
  });

  /// The backend only takes square icons, so anything else is made square first.
  Future<void> _chooseIcon(PickedUpload file) async {
    try {
      final pending = await checkIcon(file);
      if (pending == null) {
        await _uploadImage('icon', file);
        return;
      }
      if (!mounted) return pending.image.dispose();
      await showIconFitDialog(
        context,
        pending: pending,
        background: hexColor(getPath(_config, 'icon.background')) ?? Tw.white,
        onUse: (made) => _uploadImage('icon', made),
        onError: _session.notify,
      );
    } on IconProblem catch (e) {
      _session.notify(e.message);
    }
  }

  Future<void> _uploadSecret(String key, PickedUpload file) => _run(key, () async {
    _session.mergeApp(await _api.saveSecrets(_slug, files: {key: file}));
    _success('Saved.'.tr);
  });

  Future<void> _removeSecret(String key, String name) => showConfirmDialog(
    context,
    title: 'Remove this file?'.tr,
    message: '"{name}" will be removed from this app.'.trf({'name': name}),
    confirmLabel: 'Remove'.tr,
    onConfirm: () => _run(key, () async => _session.mergeApp(await _api.removeSecrets(_slug, [key]))),
  );

  // ── Frame ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final section = widget.section;
    final current = converterSections[section];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: _border(dark)))),
        child: Row(children: [
          if (current != null) ...[
            ConverterIconButton(icon: LucideIcons.arrowLeft, tooltip: 'Back to settings'.tr, onTap: () => widget.onSection(null)),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(current?.title.tr ?? 'Settings'.tr,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: twText(16, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
          ),
          ConverterIconButton(icon: LucideIcons.x, tooltip: 'Close settings'.tr, onTap: widget.onClose),
        ]),
      ),
      Expanded(
        child: SingleChildScrollView(
          key: ValueKey(section),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: switch (section) {
              'info' => spaced(_info(dark)),
              'look' => spaced(_look(dark)),
              'tabs' => spaced(_tabs(dark)),
              'behavior' => spaced(_behavior(dark)),
              'push' => spaced(_push(dark)),
              'admob' => spaced(_admob()),
              'biometric' => spaced(_biometric()),
              'links' => spaced(_links()),
              'ios' => spaced(_ios(dark)),
              'build' => spaced(_build(dark)),
              _ => _list(dark),
            },
          ),
        ),
      ),
    ]);
  }

  static Color _border(bool dark) => dark ? AppColors.darkBorder : Tw.gray200;

  List<Widget> _list(bool dark) {
    var lastGroup = '';
    final rows = <Widget>[];
    for (final MapEntry(:key, value: s) in converterSections.entries) {
      if (s.group != lastGroup) rows.add(ConverterGroupTitle(s.group.tr));
      lastGroup = s.group;
      rows.add(Semantics(
        button: true,
        child: Hoverable(
          onTap: () => widget.onSection(key),
          builder: (h) => Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: h ? (dark ? Tw.gray800.withValues(alpha: .5) : Tw.gray50) : null,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: h && !dark ? Tw.gray300 : _border(dark)),
            ),
            child: Row(children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: dark ? s.darkTone.withValues(alpha: .12) : s.light, borderRadius: BorderRadius.circular(8)),
                child: Icon(s.icon, size: 18, color: dark ? s.darkTone : s.tone),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.title.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
                  Text(converterSummary(key, _app, _config),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
                ]),
              ),
              const SizedBox(width: 12),
              converterNeedsAttention(key, _app, _config)
                  ? Icon(LucideIcons.triangleAlert, size: 16, color: Tw.amber500, semanticLabel: 'Needs attention'.tr)
                  : const Icon(LucideIcons.chevronRight, size: 16, color: Tw.gray400),
            ]),
          ),
        ),
      ));
    }
    return spaced(rows, 6);
  }

  Widget _card(bool dark, Widget child, {double padding = 12}) => Container(
    padding: EdgeInsets.all(padding),
    decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: _border(dark))),
    child: child,
  );

  Widget _picture(bool dark, Object? url, Object? background, BoxFit fit) {
    final empty = Container(
      width: 64,
      height: 64,
      color: dark ? Tw.gray800 : Tw.gray100,
      child: const Icon(LucideIcons.upload, size: 24, color: Tw.gray400),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: !_has(url)
          ? empty
          : ColoredBox(
              color: hexColor(background) ?? const Color(0x00000000),
              child: Image.network('$url', width: 64, height: 64, fit: fit, errorBuilder: (_, _, _) => empty),
            ),
    );
  }

  // ── Design ─────────────────────────────────────────────────────────────────

  List<Widget> _info(bool dark) => [
    _card(
      dark,
      Row(children: [
        _picture(dark, getPath(_config, 'icon.url'), getPath(_config, 'icon.background'), BoxFit.cover),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: spaced([
            Text('App icon'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
            ConverterHint('Square PNG, 1024 × 1024 is best. Any other shape can be cropped or fitted. Transparent parts get the background colour.'.tr),
            ConverterButton(
              label: 'Upload'.tr,
              icon: LucideIcons.upload,
              busy: _busyKey == 'icon',
              onTap: () => unawaited(_pick(_imageTypes, _chooseIcon)),
            ),
          ], 6)),
        ),
      ]),
    ),
    _fields.color('icon.background', 'Icon background'.tr),
    _fields.text('app.name', 'App name'.tr, max: 30, hint: 'Shown under the icon on the phone. Keep it short.'.tr),
    _fields.area('app.description', 'Description'.tr, hint: 'Used for the store listing later.'.tr),
    _fields.text('app.url', 'Start page'.tr, mono: true, hint: 'The page the app opens on.'.tr),
    _fields.text('app.bundle_id', 'App ID (package name)'.tr,
        mono: true, hint: 'Like com.yourbusiness.app. It can’t change once the app is in a store.'.tr),
    ConverterField(
      label: 'Version'.tr,
      hint: 'The build number goes up by itself (now {code}).'.trf({'code': _app['version_code'] ?? '—'}),
      child: Row(children: [
        SizedBox(width: 140, child: ConverterInput(controller: _version, mono: true, semanticLabel: 'Version'.tr)),
        const SizedBox(width: 8),
        Flexible(
          child: ConverterButton(
            label: 'Save'.tr,
            busy: _busyKey == 'version',
            onTap: _version.text.trim().isEmpty
                ? null
                : () => unawaited(_run('version', () async {
                    final name = _version.text.trim();
                    final result = await _api.saveVersion(_slug, name);
                    _session.setApp((current) => {...current, 'version_name': result['version_name'] ?? name});
                    _success('Version saved.'.tr);
                  })),
          ),
        ),
      ]),
    ),
    _fields.select('app.orientation', 'Screen rotation'.tr, [('portrait', 'Portrait only'.tr), ('any', 'Portrait and landscape'.tr)]),
    _left(ConverterButton(
      label: 'Read my website again'.tr,
      icon: LucideIcons.rotateCcw,
      busy: _busyKey == 'reanalyze',
      onTap: () => unawaited(_run('reanalyze', () async {
        final next = await _api.reanalyze(_slug);
        if (next != null) _session.setApp((current) => {...current, 'analysis': next['analysis']});
        _success('Your website was read again.'.tr);
      })),
    )),
  ];

  /// An inline button among stretched fields.
  Widget _left(Widget child) => Align(alignment: Alignment.centerLeft, child: child);

  List<Widget> _look(bool dark) {
    final logo = getPath(_config, 'splash.logo_url');
    return [
      ConverterGroupTitle('Colours'.tr),
      _fields.colors(('theme.primary', 'Brand colour'.tr), ('theme.status_bar_color', 'Status bar'.tr)),
      _fields.select('theme.status_bar', 'Status bar text'.tr, [('dark', 'Dark text (light background)'.tr), ('light', 'Light text (dark background)'.tr)]),
      ConverterGroupTitle('Top bar'.tr),
      _fields.toggle('header.enabled', 'Show a top bar'.tr, 'An app-style title with a back button. Turn it off if your website has its own header.'.tr),
      if (getPath(_config, 'header.enabled') == true) ...[
        _fields.colors(('header.background', 'Background'.tr), ('header.color', 'Text & icons'.tr)),
        _fields.select('header.title', 'Title'.tr, [('page', 'The page’s title'.tr), ('app', 'The app name'.tr)]),
        _fields.toggle('header.back', 'Back button'.tr, 'Shown on pages that aren’t tabs'.tr),
        _fields.toggle('header.share', 'Share button'.tr, 'Share the current page'.tr),
      ],
      ConverterGroupTitle('Splash screen'.tr),
      _fields.toggle('splash.enabled', 'Show a splash screen'.tr, 'Your logo while the app opens'.tr),
      if (getPath(_config, 'splash.enabled') == true) ...[
        _card(
          dark,
          Row(children: [
            _picture(dark, _has(logo) ? logo : getPath(_config, 'icon.url'), getPath(_config, 'splash.background'), BoxFit.contain),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: spaced([
                Text('Splash logo'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
                ConverterHint(_has(logo) ? 'Custom logo.'.tr : 'Uses the app icon.'.tr),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  ConverterButton(
                    label: 'Upload'.tr,
                    icon: LucideIcons.upload,
                    busy: _busyKey == 'splash',
                    onTap: () => unawaited(_pick(_imageTypes, (file) => _uploadImage('splash', file))),
                  ),
                  if (_has(logo)) ConverterButton(label: 'Use the icon'.tr, onTap: () => _session.setConfig('splash.logo_url', null)),
                ]),
              ], 6)),
            ),
          ]),
        ),
        _fields.color('splash.background', 'Background'.tr),
        _fields.select('splash.duration', 'How long'.tr, [(1000, '1 second'.tr), (1500, '1.5 seconds'.tr), (2000, '2 seconds'.tr), (3000, '3 seconds'.tr)]),
        _fields.toggle('splash.spinner', 'Loading spinner'.tr),
        _left(ConverterButton(label: 'Show it in the preview'.tr, icon: LucideIcons.play, onTap: widget.preview.splash)),
      ],
    ];
  }

  List<Widget> _tabs(bool dark) {
    final items = asJsonList(getPath(_config, 'tabs.items'));
    final pages = asJsonList(getPath(_app, 'analysis.tabs'));
    final style = getPath(_config, 'tabs.style');
    Widget styleTile(String key) {
      final (name, detail) = converterTabStyles[key]!;
      final on = style == key;
      return Semantics(
        button: true,
        selected: on,
        child: Hoverable(
          onTap: () => _session.setConfig('tabs.style', key),
          builder: (h) => Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: on ? (dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50) : null,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: on ? Tw.primary500 : (h && !dark ? Tw.gray300 : _border(dark))),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(name.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
              Text(detail.tr, style: twText(11, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 15)),
              const SizedBox(height: 8),
              _StyleMini(style: key),
            ]),
          ),
        ),
      );
    }

    final styles = converterTabStyles.keys.toList();
    return [
      _fields.toggle('tabs.enabled', 'Show a tab bar'.tr, 'Up to 5 tabs at the bottom of every page'.tr),
      if (getPath(_config, 'tabs.enabled') == true) ...[
        ConverterGroupTitle('Style'.tr),
        Column(children: spaced([
          for (var i = 0; i < styles.length; i += 2)
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: styleTile(styles[i])),
              const SizedBox(width: 8),
              Expanded(child: i + 1 < styles.length ? styleTile(styles[i + 1]) : const SizedBox.shrink()),
            ]),
        ], 8)),
        _fields.colors(('tabs.background', 'Bar colour'.tr), ('tabs.active', 'Active tab'.tr)),
        _fields.color('tabs.color', 'Other tabs'.tr),
        ConverterGroupTitle('Tabs'.tr),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: spaced([
          for (var i = 0; i < items.length; i++) _tabRow(dark, i, items, pages),
        ], 8)),
        if (items.length < 5)
          _left(ConverterButton(
            label: 'Add a tab'.tr,
            icon: LucideIcons.plus,
            onTap: () => _session.updateConfig((next) {
              final list = _items(next);
              final used = [for (final item in list) (item as Map)['url']];
              final page = pages.where((p) => !used.contains(p['url'])).firstOrNull;
              list.add(page != null ? {...page} : {'label': 'New tab', 'icon': 'grid', 'url': getPath(next, 'app.url') ?? ''});
            }),
          ))
        else
          ConverterHint('5 tabs is the most a phone shows well.'.tr),
      ],
    ];
  }

  /// The editable `tabs.items` of a config copy.
  static List<dynamic> _items(Json next) {
    final tabs = (next['tabs'] ??= <String, dynamic>{}) as Map;
    return (tabs['items'] ??= <dynamic>[]) as List;
  }

  void _moveTab(int from, int to) => _session.updateConfig((next) {
    final list = _items(next);
    final moved = list[from];
    list[from] = list[to];
    list[to] = moved;
  });

  /// A page address only counts once it's whole: on blur, Enter or a pick.
  void _setTabUrl(int index, String text, List<Json> pages) {
    final url = text.trim();
    final items = asJsonList(getPath(_session.config, 'tabs.items'));
    if (index >= items.length || url == '${items[index]['url'] ?? ''}') return;
    final page = pages.where((p) => p['url'] == url).firstOrNull;
    _session.updateConfig((next) {
      final tab = _items(next)[index] as Map;
      tab['url'] = url;
      if (page != null && (!_has(tab['label']) || tab['label'] == 'New tab')) {
        tab['label'] = page['label'];
        tab['icon'] = page['icon'];
      }
    });
  }

  Widget _tabRow(bool dark, int index, List<Json> items, List<Json> pages) {
    final item = items[index];
    final appIcons = _app['icons'];
    final icons = appIcons is List && appIcons.isNotEmpty ? [for (final i in appIcons) '$i'] : converterIconNames;
    return _card(
      dark,
      padding: 10,
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Semantics(
            button: true,
            label: 'Change icon'.tr,
            child: Hoverable(
              tooltip: 'Change icon'.tr,
              onTap: () => setState(() => _openIcon = _openIcon == index ? null : index),
              builder: (_) => Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: _border(dark))),
                child: Center(child: ConverterTabIcon(name: '${item['icon'] ?? ''}', color: hexColor(getPath(_config, 'tabs.active')) ?? Tw.gray500)),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(children: [
              ConverterTextField(
                value: '${item['label'] ?? ''}',
                max: 14,
                placeholder: 'Label'.tr,
                onChanged: (v) => _session.updateConfig((next) => (_items(next)[index] as Map)['label'] = v),
              ),
              const SizedBox(height: 6),
              Row(children: [
                Expanded(
                  child: ConverterTextField(
                    value: '${item['url'] ?? ''}',
                    mono: true,
                    placeholder: 'https://…',
                    onCommit: (v) => _setTabUrl(index, v, pages),
                  ),
                ),
                // The web's datalist: the pages found in the website's menu.
                if (pages.isNotEmpty)
                  Popover(
                    targetAnchor: Alignment.bottomRight,
                    followerAnchor: Alignment.topRight,
                    anchor: (context, toggle, open) =>
                        ConverterIconButton(icon: LucideIcons.list, tooltip: 'Pages on your website'.tr, padding: 4, onTap: toggle),
                    panel: (context, close) => PopoverCard(
                      width: 260,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        for (final page in pages)
                          TwButton(
                            radius: 0,
                            hoverColor: dark ? Tw.gray800 : Tw.gray100,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            onTap: () {
                              close();
                              _setTabUrl(index, '${page['url'] ?? ''}', pages);
                            },
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('${page['url'] ?? ''}',
                                  maxLines: 1, overflow: TextOverflow.ellipsis, style: twText(12, color: dark ? Tw.gray200 : Tw.gray800)),
                              ConverterHint('${page['label'] ?? ''}'),
                            ]),
                          ),
                      ]),
                    ),
                  ),
              ]),
            ]),
          ),
          const SizedBox(width: 8),
          Column(children: [
            ConverterIconButton(icon: LucideIcons.chevronUp, tooltip: 'Move up'.tr, padding: 4, onTap: index == 0 ? null : () => _moveTab(index, index - 1)),
            ConverterIconButton(
              icon: LucideIcons.chevronDown,
              tooltip: 'Move down'.tr,
              padding: 4,
              onTap: index == items.length - 1 ? null : () => _moveTab(index, index + 1),
            ),
            ConverterIconButton(
              icon: LucideIcons.trash2,
              tooltip: 'Remove tab'.tr,
              padding: 4,
              danger: true,
              onTap: items.length < 2
                  ? null
                  : () {
                      setState(() => _openIcon = null);
                      _session.updateConfig((next) => _items(next).removeAt(index));
                    },
            ),
          ]),
        ]),
        if (_openIcon == index)
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.only(top: 8),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray100))),
            child: GridView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 8, mainAxisExtent: 32, crossAxisSpacing: 4, mainAxisSpacing: 4),
              children: [
                for (final name in icons)
                  Semantics(
                    button: true,
                    label: name,
                    child: Hoverable(
                      tooltip: name,
                      onTap: () {
                        setState(() => _openIcon = null);
                        _session.updateConfig((next) => (_items(next)[index] as Map)['icon'] = name);
                      },
                      builder: (h) {
                        final on = item['icon'] == name;
                        return Container(
                          decoration: BoxDecoration(
                            color: on
                                ? (dark ? Tw.primary900.withValues(alpha: .4) : Tw.primary100)
                                : (h ? (dark ? Tw.gray800 : Tw.gray100) : null),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Center(
                            child: ConverterTabIcon(
                              name: name,
                              size: 18,
                              color: on ? (dark ? Tw.primary300 : Tw.primary700) : (dark ? Tw.gray300 : Tw.gray600),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
      ]),
    );
  }

  List<Widget> _behavior(bool dark) => [
    _fields.toggle('behavior.pull_to_refresh', 'Pull to refresh'.tr, 'Pull down at the top of a page to reload it'.tr),
    _fields.toggle('behavior.offline_screen', 'Offline screen'.tr, 'A branded screen when there’s no internet'.tr),
    if (getPath(_config, 'behavior.offline_screen') == true) ...[
      _fields.text('behavior.offline_title', 'Offline title'.tr, max: 60),
      _fields.text('behavior.offline_message', 'Offline message'.tr, max: 200),
      _left(ConverterButton(label: 'See it in the preview'.tr, icon: LucideIcons.wifiOff, onTap: widget.onOffline)),
    ],
    _fields.select('behavior.external_links', 'Links to other websites'.tr,
        [('inapp', 'Open in an in-app browser'.tr), ('browser', 'Open in the phone’s browser'.tr)]),
    _fields.lines('behavior.internal_hosts', 'Your website addresses'.tr,
        'One per line. These open inside the app; everything else counts as another website. Use *.example.com for all subdomains.'.tr),
    _fields.area('behavior.hide_selectors', 'Hide parts of the website in the app'.tr,
        mono: true,
        placeholder: 'footer, .cookie-banner, #site-header',
        hint: 'CSS selectors, comma separated. Good for the website’s own footer or app download banners.'.tr),
    _fields.toggle('behavior.haptics', 'Haptic feedback'.tr, 'A light tap when switching tabs'.tr),
    _fields.toggle('behavior.zoom', 'Pinch to zoom'.tr),
    _card(
      dark,
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(
          button: true,
          expanded: _advanced,
          child: Hoverable(
            onTap: () => setState(() => _advanced = !_advanced),
            builder: (_) => Row(children: [
              Icon(_advanced ? LucideIcons.chevronDown : LucideIcons.chevronRight, size: 16, color: Tw.gray500),
              const SizedBox(width: 6),
              Expanded(
                child: Text('Advanced: custom CSS and JavaScript'.tr,
                    style: twText(14, weight: FontWeight.w500, color: dark ? Tw.white : Tw.gray900)),
              ),
            ]),
          ),
        ),
        if (_advanced) ...[
          const SizedBox(height: 12),
          _fields.area('behavior.custom_css', 'Custom CSS'.tr, mono: true, hint: 'Added to every page in the app and the preview.'.tr),
          const SizedBox(height: 16),
          _fields.area('behavior.custom_js', 'Custom JavaScript'.tr, mono: true, hint: 'Runs on every page in the real app only.'.tr),
        ],
      ]),
    ),
  ];

  // ── Features ───────────────────────────────────────────────────────────────

  Widget _secretRow(bool dark, String key, String title, String sub, Object? saved, String extension, [String extra = '']) {
    final have = _has(saved);
    return _card(
      dark,
      Row(children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: have ? (dark ? const Color(0x4D14532D) : const Color(0xFFDCFCE7)) : (dark ? Tw.gray800 : Tw.gray100),
          ),
          child: Icon(have ? LucideIcons.check : LucideIcons.keyRound,
              size: 14, color: have ? (dark ? const Color(0xFF86EFAC) : const Color(0xFF15803D)) : Tw.gray500),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: twText(14, weight: FontWeight.w500, color: dark ? Tw.white : Tw.gray900)),
            Text(have ? (extra.isEmpty ? 'Saved. Upload again to replace it.'.tr : extra) : sub,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
          ]),
        ),
        const SizedBox(width: 12),
        ConverterButton(
          key: ValueKey('upload-$key'),
          label: have ? 'Replace'.tr : 'Upload'.tr,
          icon: LucideIcons.upload,
          busy: _busyKey == key,
          onTap: () => unawaited(_pick([extension], (file) => _uploadSecret(key, file))),
        ),
        if (have) ...[
          const SizedBox(width: 4),
          ConverterIconButton(icon: LucideIcons.trash2, tooltip: 'Remove {name}'.trf({'name': title}), danger: true, onTap: () => unawaited(_removeSecret(key, title))),
        ],
      ]),
    );
  }

  List<Widget> _push(bool dark) {
    final devices = _pushInfo?['devices'];
    final pushes = asJsonList(_pushInfo?['pushes']);
    Widget pill(String text) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: dark ? Tw.gray800 : Tw.gray100, borderRadius: BorderRadius.circular(999)),
      child: Text(text, style: twText(12, color: dark ? Tw.gray200 : Tw.gray900)),
    );
    return [
      _fields.toggle('push.enabled', 'Push notifications'.tr, 'Send messages to everyone who has the app'.tr),
      if (getPath(_config, 'push.enabled') == true) ...[
        ConverterNote(spans: [
          TextSpan(text: '${'Push uses your own free Firebase project.'.tr} '),
          linkSpan('Open Firebase'.tr, 'https://console.firebase.google.com/'),
        ]),
        ConverterSteps(steps: [
          [TextSpan(text: 'Create a project, or use one you have.'.tr)],
          trSpans('Add an {app} with ID {id} and download {file}.'.tr, {
            'app': boldSpan('Android app'.tr),
            'id': TextSpan(
              text: '${getPath(_config, 'app.bundle_id') ?? ''}',
              style: converterMono(TextStyle(backgroundColor: dark ? Tw.gray800 : Tw.gray100)),
            ),
            'file': boldSpan('google-services.json'),
          }),
          trSpans(
            'Add an {app} with the same ID and download {file}. In Project settings → Cloud Messaging, upload your APNs key from Apple.'.tr,
            {'app': boldSpan('iOS app'.tr), 'file': boldSpan('GoogleService-Info.plist')},
          ),
          trSpans('In Project settings → Service accounts, choose {action}. This lets Woxelo send.'.tr,
              {'action': boldSpan('Generate new private key'.tr)}),
        ]),
        _secretRow(dark, 'google_services', 'google-services.json', 'For the Android app'.tr, _secrets['google_services'], 'json'),
        _secretRow(dark, 'google_service_plist', 'GoogleService-Info.plist', 'For the iOS app'.tr, _secrets['google_service_plist'], 'plist'),
        _secretRow(dark, 'firebase_account', 'Service account key'.tr, 'Lets you send notifications from here'.tr, _secrets['firebase_account'], 'json',
            _has(_secrets['firebase_project']) ? 'Project {name}'.trf({'name': _secrets['firebase_project']}) : ''),
        _fields.select('push.ask_after', 'Ask for permission'.tr,
            [(1, 'Right away'.tr), (2, 'On the 2nd page'.tr), (3, 'On the 3rd page'.tr), (5, 'On the 5th page'.tr)],
            'People say yes more often once they’ve looked around.'.tr),
        ConverterGroupTitle('Send a notification'.tr),
        if (devices is Map)
          Wrap(spacing: 8, runSpacing: 8, children: [
            pill('{count} Android'.trf({'count': devices['android'] ?? 0})),
            pill('{count} iPhone'.trf({'count': devices['ios'] ?? 0})),
          ]),
        if (_has(_secrets['firebase_account']))
          _PushForm(
            busy: _busyKey == 'push',
            onSend: (message, reset) => _run('push', () async {
              final result = await _api.sendPush(_slug, message);
              final count = result['devices'] ?? 0;
              _success(count == 1 ? 'Sent to 1 phone.'.tr : 'Sent to {count} phones.'.trf({'count': count}));
              reset();
              final info = await _api.push(_slug);
              if (mounted) setState(() => _pushInfo = info);
            }),
          )
        else
          ConverterHint('Upload the service account key to send from here.'.tr),
        for (final push in pushes)
          _card(
            dark,
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${push['title'] ?? ''}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: twText(14, weight: FontWeight.w500, color: dark ? Tw.white : Tw.gray900)),
                  Text('${push['body'] ?? ''}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
                ]),
              ),
              const SizedBox(width: 12),
              Flexible(child: ConverterHint(_when(push['created_at']))),
            ]),
          ),
      ],
    ];
  }

  List<Widget> _admob() {
    const appId = 'ca-app-pub-0000000000000000~0000000000';
    const unit = 'ca-app-pub-0000000000000000/0000000000';
    return [
      _fields.toggle('admob.enabled', 'Show AdMob ads'.tr, 'Earn from ads in the app'.tr),
      if (getPath(_config, 'admob.enabled') == true) ...[
        ConverterNote(
          spans: trSpans(
            'Find these in {admob} → Apps. Make one app for Android and one for iOS. The preview shows where the banner goes; real ads show in the built app.'.tr,
            {'admob': linkSpan('AdMob', 'https://apps.admob.com/')},
          ),
        ),
        for (final (name, key) in const [('Android', 'android'), ('iOS', 'ios')]) ...[
          ConverterGroupTitle(name),
          _fields.text('admob.${key}_app_id', 'App ID'.tr, mono: true, placeholder: appId),
          _fields.text('admob.${key}_banner', 'Banner ad unit'.tr, mono: true, placeholder: unit),
          _fields.text('admob.${key}_interstitial', 'Full-screen ad unit'.tr, mono: true, placeholder: unit),
        ],
        ConverterGroupTitle('Placement'.tr),
        _fields.select('admob.banner_position', 'Banner'.tr, [('bottom', 'Above the tab bar'.tr), ('top', 'Under the status bar'.tr)]),
        _fields.number('admob.interstitial_every', 'Full-screen ad every … pages'.tr, '0 means never. Every 5–8 pages keeps people happy.'.tr),
      ],
    ];
  }

  List<Widget> _biometric() => [
    _fields.toggle('biometric.enabled', 'Lock the app with Face ID or fingerprint'.tr, 'People unlock the app with their face, fingerprint or phone passcode'.tr),
    if (getPath(_config, 'biometric.enabled') == true) ...[
      _fields.text('biometric.reason', 'Message on the lock screen'.tr, max: 80),
      _fields.select('biometric.relock_after', 'Lock again after the app was closed for'.tr,
          [(0, 'Every time'.tr), (60, '1 minute'.tr), (300, '5 minutes'.tr), (1800, '30 minutes'.tr), (3600, '1 hour'.tr)]),
      ConverterHint('The lock appears in the real app. The preview skips it.'.tr),
    ],
  ];

  List<Widget> _links() {
    final assetlinks = getPath(_app, 'deep_links.assetlinks');
    final aasa = getPath(_app, 'deep_links.aasa');
    return [
      _fields.toggle('deep_links.enabled', 'Open my website links in the app'.tr, 'When someone with the app taps a link to your website, it opens in the app'.tr),
      if (getPath(_config, 'deep_links.enabled') == true) ...[
        _fields.lines('deep_links.hosts', 'Website addresses'.tr, 'One per line, e.g. yourbusiness.com'.tr),
        ConverterGroupTitle('Put these files on your website'.tr),
        ConverterField(
          label: 'Android: /.well-known/assetlinks.json'.tr,
          child: _has(assetlinks)
              ? ConverterCopyBox(text: '$assetlinks')
              : ConverterHint('Appears after your first Android build, because it needs the app’s signing key.'.tr),
        ),
        ConverterField(
          label: 'iOS: /.well-known/apple-app-site-association'.tr,
          child: _has(aasa) ? ConverterCopyBox(text: '$aasa') : ConverterHint('Add your Apple Team ID in iOS signing to get this file.'.tr),
        ),
      ],
    ];
  }

  // ── Publish ────────────────────────────────────────────────────────────────

  List<Widget> _ios(bool dark) => [
    ConverterNote(
      spans: trSpans(
        'iOS apps are signed with an {key} from your Apple Developer account ({price} a year). Woxelo creates the certificates and profiles for you.'.tr,
        {'key': boldSpan('App Store Connect API key'.tr), 'price': const TextSpan(text: '\$99')},
      ),
    ),
    ConverterSteps(steps: [
      trSpans('Open {page}.'.tr, {
        'page': linkSpan('App Store Connect → Users and Access → Integrations'.tr, 'https://appstoreconnect.apple.com/access/integrations/api'),
      }),
      trSpans('Create a key with {role} access and download the {file} file. Apple only lets you download it once.'.tr, {
        'role': boldSpan('App Manager'.tr),
        'file': boldSpan('.p8'),
      }),
      [TextSpan(text: 'Copy the Key ID and Issuer ID shown on that page.'.tr)],
    ]),
    _AppleForm(
      secrets: _secrets,
      busy: _busyKey == 'asc',
      keyRow: _secretRow(dark, 'asc_private_key', 'API key (.p8)'.tr, 'The file you downloaded'.tr, _secrets['asc_key'], 'p8'),
      onSave: (fields) => unawaited(_run('asc', () async {
        _session.mergeApp(await _api.saveSecrets(_slug, fields: fields, fallback: /*tr*/ 'Could not save the Apple details.'));
        _success('Saved.'.tr);
      })),
    ),
    _fields.toggle('ios.testflight', 'Upload each iOS build to TestFlight'.tr, 'Then submit it for review from App Store Connect'.tr),
  ];

  List<Widget> _build(bool dark) {
    final builds = asJsonList(_app['builds']);
    return [
      _platform(dark, 'android', builds),
      _platform(dark, 'ios', builds),
      ConverterHint('Builds take 10–20 minutes. You can leave this page; the result will be here.'.tr),
      if (builds.isNotEmpty) ...[
        ConverterGroupTitle('Builds'.tr),
        for (final build in builds) _BuildCard(key: ValueKey('build-${build['id']}'), build: build, session: _session),
      ],
    ];
  }

  Widget _platform(bool dark, String name, List<Json> builds) {
    final ios = name == 'ios';
    final missing = _missing(_app, name);
    final running = builds.any((b) => b['platform'] == name && converterBuildRunning.contains(b['status']));
    final starting = _busyKey == 'build-$name';
    return _card(
      dark,
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: spaced([
        Row(children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: ios ? _slate900 : _green600, borderRadius: BorderRadius.circular(8)),
            child: Icon(ios ? LucideIcons.apple : LucideIcons.smartphone, size: 20, color: Tw.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(ios ? 'iOS' : 'Android', style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
              ConverterHint(ios ? 'IPA for the App Store and TestFlight'.tr : 'APK to install · AAB for Google Play'.tr),
            ]),
          ),
        ]),
        if (missing.isNotEmpty)
          Column(children: spaced([
            for (final item in missing)
              TwButton(
                onTap: () => widget.onSection(converterSectionFor(item)),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                color: dark ? Tw.amber900.withValues(alpha: .2) : Tw.amber50,
                hoverColor: dark ? Tw.amber900.withValues(alpha: .35) : const Color(0xFFFEF3C7),
                child: Row(children: [
                  Icon(LucideIcons.triangleAlert, size: 14, color: dark ? Tw.amber200 : Tw.amber900),
                  const SizedBox(width: 8),
                  Expanded(child: Text(item, style: twText(12, color: dark ? Tw.amber200 : Tw.amber900))),
                  Icon(LucideIcons.chevronRight, size: 14, color: dark ? Tw.amber200 : Tw.amber900),
                ]),
              ),
          ], 4)),
        ConverterPrimaryButton(
          label: running
              ? 'Building…'.tr
              : (starting ? 'Starting…'.tr : 'Build {platform} app'.trf({'platform': ios ? 'iOS' : 'Android'})),
          icon: LucideIcons.hammer,
          busy: running || starting,
          color: ios ? _slate900 : _green600,
          hoverColor: ios ? const Color(0xFF1E293B) : const Color(0xFF15803D),
          onTap: missing.isNotEmpty
              ? null
              : () => unawaited(_run('build-$name', () async {
                  final build = await _api.startBuild(_slug, name);
                  if (build != null) {
                    _session.setApp((current) => {
                      ...current,
                      'builds': [build, ...asJsonList(current['builds'])],
                    });
                  }
                  _success('Build started. It takes about 15 minutes.'.tr);
                })),
        ),
      ], 12)),
    );
  }
}

/// StyleMini: a small drawing of each tab bar style.
class _StyleMini extends StatelessWidget {
  const _StyleMini({required this.style});

  final String style;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final floating = style == 'floating';
    final idle = dark ? Tw.gray600 : Tw.gray300;
    Widget block({double width = 12, double height = 12, double radius = 3, Color? color, List<BoxShadow>? shadow}) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(color: color ?? idle, borderRadius: BorderRadius.circular(radius), boxShadow: shadow),
    );
    final active = switch (style) {
      'classic' => block(width: 22, radius: 6, color: Tw.primary600.withValues(alpha: .25)),
      'pill' => block(width: 34, height: 14, radius: 7, color: Tw.primary600),
      'floating' => block(color: Tw.primary600),
      'minimal' => block(shadow: const [BoxShadow(color: Tw.primary600, offset: Offset(0, 7), spreadRadius: -4)]),
      _ => block(shadow: const [BoxShadow(color: Tw.primary600, offset: Offset(0, -7), spreadRadius: -4)]),
    };
    return Container(
      height: 46,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: dark ? Tw.gray800 : Tw.gray100, borderRadius: BorderRadius.circular(9)),
      alignment: Alignment.bottomCenter,
      padding: floating ? const EdgeInsets.fromLTRB(8, 0, 8, 5) : null,
      child: Container(
        height: floating ? 22 : 26,
        decoration: BoxDecoration(
          color: dark ? Tw.gray900 : Tw.white,
          borderRadius: floating ? BorderRadius.circular(8) : null,
          border: floating ? null : Border(top: BorderSide(color: dark ? Tw.gray700 : Tw.gray200)),
          boxShadow: floating ? const [BoxShadow(color: Color(0x2E0F1A3E), blurRadius: 10, offset: Offset(0, 3))] : null,
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [active, block(), block(), block()]),
      ),
    );
  }
}

/// The "Send a notification" form. Filled-in fields only are sent.
class _PushForm extends StatefulWidget {
  const _PushForm({required this.busy, required this.onSend});

  final bool busy;
  final Future<bool> Function(Map<String, String> message, VoidCallback reset) onSend;

  @override
  State<_PushForm> createState() => _PushFormState();
}

class _PushFormState extends State<_PushForm> {
  final _inputs = {for (final key in const ['title', 'body', 'url', 'image']) key: TextEditingController()};
  bool _tried = false;

  @override
  void dispose() {
    for (final c in _inputs.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() {
    if (widget.busy) return;
    if (_inputs['title']!.text.isEmpty || _inputs['body']!.text.isEmpty) {
      setState(() => _tried = true);
      return;
    }
    unawaited(widget.onSend({
      for (final MapEntry(:key, :value) in _inputs.entries)
        if (value.text.trim().isNotEmpty) key: value.text,
    }, () {
      if (!mounted) return;
      setState(() => _tried = false);
      for (final c in _inputs.values) {
        c.clear();
      }
    }));
  }

  @override
  Widget build(BuildContext context) {
    // The browser's own message for a `required` field.
    Widget field(String key, String placeholder, {int? max, bool mono = false, int lines = 1, bool required = false}) =>
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ConverterInput(
            controller: _inputs[key]!,
            placeholder: placeholder,
            max: max,
            mono: mono,
            lines: lines,
            onChanged: _tried ? (_) => setState(() {}) : null,
            onSubmitted: lines > 1 ? null : (_) => _submit(),
          ),
          if (required && _tried && _inputs[key]!.text.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Please fill out this field.'.tr, style: twText(12, color: context.isDark ? Tw.red400 : Tw.red600)),
            ),
        ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: spaced([
      field('title', 'Title'.tr, max: 120, required: true),
      field('body', 'Message'.tr, max: 500, lines: 3, required: true),
      field('url', 'Open this page (optional) https://…'.tr, mono: true),
      field('image', 'Image address (optional) https://…'.tr, mono: true),
      ConverterPrimaryButton(label: 'Send to everyone'.tr, icon: LucideIcons.send, busy: widget.busy, onTap: _submit),
    ], 10));
  }
}

/// The App Store Connect form. Empty fields are not sent.
class _AppleForm extends StatefulWidget {
  const _AppleForm({required this.secrets, required this.busy, required this.keyRow, required this.onSave});

  final Json secrets;
  final bool busy;
  final Widget keyRow;
  final ValueChanged<Map<String, String>> onSave;

  @override
  State<_AppleForm> createState() => _AppleFormState();
}

class _AppleFormState extends State<_AppleForm> {
  late final _inputs = {
    for (final key in const ['asc_issuer_id', 'asc_key_id', 'apple_team_id']) key: TextEditingController(text: '${widget.secrets[key] ?? ''}'),
  };

  @override
  void dispose() {
    for (final c in _inputs.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() {
    if (widget.busy) return;
    widget.onSave({
      for (final MapEntry(:key, :value) in _inputs.entries)
        if (value.text.trim().isNotEmpty) key: value.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    Widget input(String key, String placeholder) =>
        ConverterInput(controller: _inputs[key]!, mono: true, placeholder: placeholder, onSubmitted: (_) => _submit());
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: spaced([
      ConverterField(label: 'Issuer ID'.tr, child: input('asc_issuer_id', '57246542-96fe-1a63-e053-0824d011072a')),
      ConverterField(label: 'Key ID'.tr, child: input('asc_key_id', '2X9R4HXF34')),
      widget.keyRow,
      ConverterField(
        label: 'Team ID'.tr,
        hint: 'Apple Developer → Membership. Needed for deep links.'.tr,
        child: input('apple_team_id', 'A1B2C3D4E5'),
      ),
      Align(alignment: Alignment.centerLeft, child: ConverterPrimaryButton(label: 'Save'.tr, busy: widget.busy, onTap: _submit)),
    ], 12));
  }
}

/// BuildCard: one build, its progress, its files and the install QR code.
class _BuildCard extends ConsumerStatefulWidget {
  const _BuildCard({super.key, required this.build, required this.session});

  final Json build;
  final AppConverterSession session;

  @override
  ConsumerState<_BuildCard> createState() => _BuildCardState();
}

class _BuildCardState extends ConsumerState<_BuildCard> {
  String _qrUrl = '';

  static const _labels = {
    'queued': /*tr*/ 'Waiting',
    'building': /*tr*/ 'Building',
    'finished': /*tr*/ 'Ready',
    'failed': /*tr*/ 'Failed',
    'canceled': /*tr*/ 'Cancelled',
  };

  Future<String> _url(String type) async {
    try {
      return await widget.session.api.downloadUrl(widget.session.slug, widget.build['id'] ?? '', type);
    } on ApiException catch (e) {
      widget.session.notify(e.message);
      return '';
    }
  }

  Future<void> _download(String type) async {
    final open = ref.read(converterOpenUrlProvider);
    final url = await _url(type);
    if (url.isNotEmpty) await open(url);
  }

  Future<void> _showQr() async {
    final url = await _url('apk');
    if (mounted) setState(() => _qrUrl = url);
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final build = widget.build;
    final status = '${build['status'] ?? ''}';
    final running = converterBuildRunning.contains(status);
    final ios = build['platform'] == 'ios';
    final files = asJsonList(build['files']);
    final error = '${build['error'] ?? ''}';
    final (bg, fg) = switch (status) {
      'finished' => dark ? (const Color(0x4D14532D), const Color(0xFF86EFAC)) : (const Color(0xFFDCFCE7), const Color(0xFF166534)),
      'failed' => dark ? (Tw.red900.withValues(alpha: .3), Tw.red300) : (const Color(0xFFFEE2E2), Tw.red800),
      _ when running => dark ? (Tw.amber900.withValues(alpha: .3), Tw.amber300) : (const Color(0xFFFEF3C7), Tw.amber800),
      _ => dark ? (Tw.gray800, Tw.gray300) : (Tw.gray100, Tw.gray700),
    };
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: spaced([
        Row(children: [
          Icon(ios ? LucideIcons.apple : LucideIcons.smartphone, size: 16, color: dark ? Tw.gray300 : Tw.gray700),
          const SizedBox(width: 8),
          Flexible(
            child: Text('${ios ? 'iOS' : 'Android'} ${build['version'] ?? ''}'.trim(),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: twText(14, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
            child: Text(_labels[status]?.tr ?? status, style: twText(11, weight: FontWeight.w600, color: fg)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(_when(build['created_at']),
                maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
          ),
        ]),
        if (running) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(minHeight: 6, color: Tw.primary500, backgroundColor: dark ? Tw.gray800 : Tw.gray100),
          ),
          ConverterHint(_has(build['step']) ? '${build['step']}' : 'Starting…'.tr),
        ],
        if (status == 'failed' && error.isNotEmpty) ConverterNote(bad: true, spans: [TextSpan(text: error)]),
        if (status == 'finished' && files.isEmpty)
          ConverterNote(bad: true, spans: [TextSpan(text: 'This build finished, but the backend returned no files to download.'.tr)]),
        if (files.isNotEmpty)
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final file in files)
              ConverterButton(
                icon: LucideIcons.download,
                label: '${file['type']}'.toUpperCase() + (file['size'] is num && file['size'] != 0 ? ' · ${((file['size'] as num) / 1048576).toStringAsFixed(1)} MB' : ''),
                onTap: () => unawaited(_download('${file['type']}')),
              ),
            if (files.any((f) => f['type'] == 'apk') && _qrUrl.isEmpty)
              ConverterButton(icon: LucideIcons.qrCode, label: 'Install on a phone'.tr, onTap: () => unawaited(_showQr())),
          ]),
        if (_qrUrl.isNotEmpty)
          Row(children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: Tw.white, borderRadius: BorderRadius.circular(8)),
              child: QrCodeView(value: _qrUrl),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ConverterHint(
                'Scan with an Android phone\'s camera, then open the file to install it. Allow installs from this source if the phone asks.'.tr,
              ),
            ),
          ]),
      ], 10)),
    );
  }
}
