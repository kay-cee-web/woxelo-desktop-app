import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart' show sharedPreferencesProvider;
import '../../core/widgets/form_widgets.dart' show showToast;
import '../../core/widgets/hoverable.dart';
import '../home/catalog/continue_prompt.dart';
import '../projects/widgets/react_project_card.dart' show SpinIcon, Tw, TwButton, showConfirmDialog, twText;
import '../react_builder/builder_chrome.dart' show HeaderIconButton, HeaderOutlineButton, builderHeaderHeight;
import 'app_converter_api.dart';
import 'app_converter_session.dart';
import 'converter_chat_panel.dart';
import 'converter_fields.dart';
import 'converter_phone_preview.dart';
import 'converter_settings_panel.dart';

/// DEVICE_KEY.
const converterDeviceKey = 'woxelo:converter-device';

/// pathOf: the page's path, without the preview's own `__wx…` values.
String converterPathOf(String url) {
  final address = Uri.tryParse(url);
  if (address == null || !address.hasScheme) return '/';
  final query = address.query.split('&').where((part) => part.isNotEmpty && !part.startsWith('__wx')).join('&');
  return '${address.path.isEmpty ? '/' : address.path}${query.isEmpty ? '' : '?$query'}';
}

/// AppConverterBuilder.jsx (`/react-app-converter/<slug>`): the assistant on
/// the left, the app running in a phone in the middle, and settings on the
/// right. Settings sit beside the phone rather than over it, so every change
/// can be seen as it's made.
///
/// A message staged by Home's "continue" card is sent once it has loaded.
class AppConverterScreen extends ConsumerStatefulWidget {
  const AppConverterScreen({super.key, required this.slug});

  final String slug;

  @override
  ConsumerState<AppConverterScreen> createState() => _AppConverterScreenState();
}

class _AppConverterScreenState extends ConsumerState<AppConverterScreen> {
  late AppConverterSession _session;
  final _preview = ConverterPreviewController();
  late String _device;
  String? _section;
  bool _settingsOpen = true;
  bool _chatOpen = false;
  bool _offline = false;
  String _page = '';

  @override
  void initState() {
    super.initState();
    final saved = ref.read(sharedPreferencesProvider).getString(converterDeviceKey);
    _device = converterDevices.containsKey(saved) ? saved! : 'iphone';
    _open();
  }

  @override
  void didUpdateWidget(AppConverterScreen old) {
    super.didUpdateWidget(old);
    if (old.slug == widget.slug) return;
    _session.dispose();
    _section = null;
    _offline = false;
    _page = '';
    _open();
  }

  void _open() {
    _session = AppConverterSession(api: ref.read(appConverterApiProvider), slug: widget.slug)
      ..onError = ((message) {
        if (mounted) showToast(context, message, error: true);
      })
      ..onSuccess = ((message) {
        if (mounted) showToast(context, message);
      })
      ..addListener(() {
        if (!mounted) return;
        setState(() {});
        _sendContinuePrompt();
      });
    unawaited(_session.load());
  }

  @override
  void dispose() {
    _session.dispose();
    super.dispose();
  }

  /// A message typed on Home's "continue" card, sent once the app has loaded.
  void _sendContinuePrompt() {
    if (_session.app == null || _session.config == null) return;
    final text = ref.read(continuePromptProvider.notifier).take(widget.slug);
    if (text != null) unawaited(_session.sendChat(text));
  }

  void _setDevice(String key) {
    setState(() => _device = key);
    unawaited(ref.read(sharedPreferencesProvider).setString(converterDeviceKey, key));
  }

  void _openSection(String? key) => setState(() {
    _section = key;
    _settingsOpen = true;
  });

  void _setOffline(bool on) {
    _preview.offline(on);
    setState(() => _offline = on);
  }

  Future<void> _delete(String name) async {
    String? failure;
    String? message;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete this app?'.tr,
      message: '"{name}" will be permanently removed, along with its settings and builds. This cannot be undone.'.trf({'name': name}),
      confirmLabel: 'Delete'.tr,
      onConfirm: () async {
        try {
          message = await _session.api.remove(widget.slug);
        } on ApiException catch (e) {
          failure = e.message;
        }
      },
    );
    if (!confirmed || !mounted) return;
    if (failure != null) {
      _session.notify(failure!);
      return;
    }
    // Nothing left to save to.
    _session.discard();
    showToast(context, message ?? '{name} was deleted.'.trf({'name': name}));
    context.go('/react-projects');
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final page = dark ? AppColors.darkPage : Tw.gray50;
    final app = _session.app;
    final config = _session.config;

    if (_session.loadError.isNotEmpty) {
      return Scaffold(
        backgroundColor: page,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 448),
                child: Text(_session.loadError, textAlign: TextAlign.center, style: twText(14, color: dark ? Tw.red400 : Tw.red600)),
              ),
              const SizedBox(height: 16),
              HeaderOutlineButton(icon: LucideIcons.arrowLeft, label: 'Back'.tr, labelMinWidth: 0, onTap: () => context.go('/')),
            ]),
          ),
        ),
      );
    }
    if (app == null || config == null) {
      return Scaffold(backgroundColor: page, body: const Center(child: SpinIcon(size: 24, color: Tw.primary600)));
    }

    final width = MediaQuery.sizeOf(context).width;
    final chatDocked = width >= 1024;
    // The web floats settings over the phone below 1280 (xl). The app's default
    // window is just under that, so it docks from 1200, where both still fit.
    final settingsDocked = width >= 1200;
    final settings = _settingsOpen ? _settings(dark, app, config, floating: !settingsDocked) : null;

    return Scaffold(
      backgroundColor: page,
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _header(dark, app, config, width),
        Expanded(
          child: Stack(children: [
            Positioned.fill(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (chatDocked) _chat(dark, app),
                Expanded(child: _stage(dark, app, config, width)),
                if (settingsDocked) ?settings,
              ]),
            ),
            if (!chatDocked && _chatOpen) Positioned(top: 0, bottom: 0, left: 0, child: _chat(dark, app, floating: true)),
            if (!settingsDocked && settings != null) Positioned(top: 0, bottom: 0, right: 0, child: settings),
          ]),
        ),
      ]),
    );
  }

  Widget _header(bool dark, Json app, Json config, double width) {
    final name = '${getPath(config, 'app.name') ?? ''}'.isEmpty ? '${app['name'] ?? ''}' : '${getPath(config, 'app.name')}';
    final url = '${getPath(config, 'app.url') ?? ''}';
    final icon = '${getPath(config, 'icon.url') ?? ''}';
    final noIcon = Container(width: 32, height: 32, color: dark ? Tw.gray800 : Tw.gray100);
    final faint = twText(12, color: dark ? Tw.gray400 : Tw.gray500);

    return Container(
      height: builderHeaderHeight,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: dark ? AppColors.darkCard : Tw.white,
        border: Border(bottom: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray200)),
      ),
      child: Row(children: [
        Expanded(
          child: Row(children: [
            HeaderIconButton(icon: LucideIcons.arrowLeft, tooltip: 'Back'.tr, onTap: () => context.go('/')),
            const SizedBox(width: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: icon.isEmpty
                  ? noIcon
                  : ColoredBox(
                      color: hexColor(getPath(config, 'icon.background')) ?? const Color(0x00000000),
                      child: Image.network(icon, width: 32, height: 32, fit: BoxFit.cover, errorBuilder: (_, _, _) => noIcon),
                    ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
                Text(hostOf(url.isEmpty ? app['url'] : url), maxLines: 1, overflow: TextOverflow.ellipsis, style: faint),
              ]),
            ),
            if (width >= 640) ...[
              const SizedBox(width: 16),
              Semantics(
                liveRegion: true,
                child: switch (_session.saveState) {
                  'saving' => Row(mainAxisSize: MainAxisSize.min, children: [
                    SpinIcon(size: 14, color: faint.color),
                    const SizedBox(width: 4),
                    Text('Saving'.tr, style: faint),
                  ]),
                  'saved' => Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(LucideIcons.check, size: 14, color: Color(0xFF16A34A)),
                    const SizedBox(width: 4),
                    Text('Saved'.tr, style: faint),
                  ]),
                  _ => Text('Not saved'.tr, style: twText(12, color: dark ? Tw.red400 : Tw.red600)),
                },
              ),
            ],
          ]),
        ),
        const SizedBox(width: 12),
        if (width >= 768) ...[_deviceSwitch(dark), const SizedBox(width: 12)],
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (width < 1024) ...[
                  HeaderIconButton(icon: LucideIcons.messageSquare, tooltip: 'Assistant'.tr, onTap: () => setState(() => _chatOpen = !_chatOpen)),
                  const SizedBox(width: 8),
                ],
                HeaderIconButton(icon: LucideIcons.trash2, tooltip: 'Delete app'.tr, onTap: () => unawaited(_delete(name))),
                const SizedBox(width: 8),
                HeaderOutlineButton(
                  icon: LucideIcons.settings,
                  label: 'Settings'.tr,
                  labelMinWidth: 640,
                  onTap: () {
                    if (_settingsOpen && _section == null) {
                      setState(() => _settingsOpen = false);
                    } else {
                      _openSection(null);
                    }
                  },
                ),
                const SizedBox(width: 8),
                Semantics(
                  button: true,
                  child: TwButton(
                    onTap: () => _openSection('build'),
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    color: Tw.primary600,
                    hoverColor: Tw.primary700,
                    shadow: Tw.shadowSm,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(LucideIcons.hammer, size: 16, color: Tw.white),
                      const SizedBox(width: 8),
                      Text('Build app'.tr, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _deviceSwitch(bool dark) => Semantics(
    label: 'Device'.tr,
    container: true,
    explicitChildNodes: true,
    child: Container(
      height: 36,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: dark ? Tw.gray800 : Tw.gray100, borderRadius: BorderRadius.circular(8)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (final MapEntry(:key, :value) in converterDevices.entries)
          Semantics(
            button: true,
            selected: _device == key,
            child: Hoverable(
              onTap: () => _setDevice(key),
              builder: (h) {
                final on = _device == key;
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: on ? (dark ? Tw.gray700 : Tw.white) : null,
                    borderRadius: BorderRadius.circular(6),
                    boxShadow: on ? Tw.shadowSm : null,
                  ),
                  child: Text(
                    value.label,
                    style: twText(12,
                        weight: FontWeight.w500,
                        color: on
                            ? (dark ? Tw.primary300 : Tw.primary700)
                            : (dark ? (h ? Tw.white : Tw.gray300) : (h ? Tw.gray900 : Tw.gray600))),
                  ),
                );
              },
            ),
          ),
      ]),
    ),
  );

  Widget _chat(bool dark, Json app, {bool floating = false}) => Container(
    width: 340,
    decoration: BoxDecoration(
      color: dark ? AppColors.darkCard : Tw.white,
      border: Border(right: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray200)),
      boxShadow: floating ? Tw.shadow2xl : null,
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // Only when it's a slide-over on a small window, to close it.
      if (floating)
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray200))),
          child: Row(children: [
            Expanded(child: Text('Assistant'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900))),
            ConverterIconButton(icon: LucideIcons.x, tooltip: 'Close the assistant'.tr, onTap: () => setState(() => _chatOpen = false)),
          ]),
        ),
      Expanded(child: ConverterChatPanel(app: app, sending: _session.sending, onSend: _session.sendChat)),
    ]),
  );

  Widget _settings(bool dark, Json app, Json config, {required bool floating}) => Container(
    width: 380,
    decoration: BoxDecoration(
      color: dark ? AppColors.darkCard : Tw.white,
      border: Border(left: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray200)),
      boxShadow: floating ? Tw.shadow2xl : null,
    ),
    child: ConverterSettingsPanel(
      key: ValueKey(widget.slug),
      session: _session,
      app: app,
      config: config,
      section: _section,
      onSection: _openSection,
      onClose: () => setState(() => _settingsOpen = false),
      preview: _preview,
      onOffline: () => _setOffline(true),
    ),
  );

  Widget _stage(bool dark, Json app, Json config, double width) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: dark ? null : const RadialGradient(center: Alignment(0, -.2), radius: .7, colors: [Color(0xFFEAF0FF), Color(0x00EAF0FF)]),
    ),
    child: Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Row(children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: dark ? AppColors.darkCard : Tw.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
                  boxShadow: Tw.shadowSm,
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  ConverterIconButton(icon: LucideIcons.arrowLeft, tooltip: 'Back in the app'.tr, onTap: _preview.back),
                  const SizedBox(width: 4),
                  ConverterIconButton(icon: LucideIcons.refreshCw, tooltip: 'Reload'.tr, onTap: () => _preview.reload(_page)),
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text(_page.isEmpty ? '/' : converterPathOf(_page),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: converterMono(twText(12, color: dark ? Tw.gray300 : Tw.gray600))),
                    ),
                  ),
                ]),
              ),
            ),
          ),
          const SizedBox(width: 8),
          HeaderOutlineButton(icon: LucideIcons.play, label: 'Splash'.tr, labelMinWidth: 1280, tooltip: 'Show the splash screen again'.tr, onTap: _preview.splash),
          const SizedBox(width: 8),
          if (_offline)
            Semantics(
              button: true,
              selected: true,
              label: 'Offline'.tr,
              child: TwButton(
                onTap: () => _setOffline(false),
                tooltip: 'See the offline screen'.tr,
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                color: Tw.primary600,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(LucideIcons.wifiOff, size: 16, color: Tw.white),
                  if (width >= 1280) ...[
                    const SizedBox(width: 8),
                    Text('Offline'.tr, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
                  ],
                ]),
              ),
            )
          else
            HeaderOutlineButton(
              icon: LucideIcons.wifiOff,
              label: 'Offline'.tr,
              labelMinWidth: 1280,
              tooltip: 'See the offline screen'.tr,
              onTap: () => _setOffline(true),
            ),
        ]),
      ),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: ConverterPhonePreview(
            key: ValueKey(widget.slug),
            previewUrl: '${app['preview_url'] ?? ''}',
            config: config,
            device: _device,
            controller: _preview,
            onPage: (url) => setState(() => _page = url),
          ),
        ),
      ),
    ]),
  );
}
