import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/config/app_config.dart';
import '../../../../core/i18n/i18n.dart';
import '../../../../core/navigation/app_links.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/form_widgets.dart' show showToast;
import '../../../projects/widgets/react_project_card.dart'
    show SpinIcon, Tw, TwButton, TwSelect, showConfirmDialog, showWoxeloDialog, twInputDecoration, twText;
import '../../builder_chrome.dart';
import 'app_panel_widgets.dart';

/// ReactAppBuildsPanel / BuildsList
/// (weviy src/app/(components)/react-site/ReactAppPanels.jsx): Android and iOS
/// build buttons, the Google Play card, then the builds table with a Play
/// column. Laid out like the backend's react-app-builder.html.

/// BUILD_DONE: a status no longer running.
final appBuildDone = RegExp('finish|success|fail|error|cancel|expire|timeout|skipped', caseSensitive: false);

/// BUILD_POLL_MS.
const appBuildPollInterval = Duration(seconds: 15);

const defaultPlayTracks = {
  'internal': /*tr*/ 'Internal testing',
  'alpha': /*tr*/ 'Closed testing',
  'beta': /*tr*/ 'Open testing',
  'production': /*tr*/ 'Production',
};

/// The address Google sends the person back to after connecting Play: the web
/// builder with this panel open (the desktop app re-reads the status when its
/// window regains focus).
String playReturnUrl(String slug) => '${AppConfig.webAppUrl}/react-app-builder/${Uri.encodeComponent(slug)}?panel=builds';

/// ReactAppBuildsPanel: reads the app settings first (whether the icon and iOS
/// signing are set), then the builds. "Publish it" opens the `publish` section
/// and "App settings" the `info` one.
class AppBuildsPanel extends StatefulWidget {
  const AppBuildsPanel({super.key, required this.panel, this.openUrl = AppLinks.openExternal, this.pollInterval = appBuildPollInterval});

  final BuilderPanelContext panel;

  /// Opens Google's sign-in and the download links in the browser.
  final Future<bool> Function(String url) openUrl;
  final Duration pollInterval;

  @override
  State<AppBuildsPanel> createState() => _AppBuildsPanelState();
}

class _AppBuildsPanelState extends State<AppBuildsPanel> {
  Map<String, dynamic>? _settings;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    Map<String, dynamic> next;
    try {
      next = await widget.panel.api.appSettings(widget.panel.slug);
    } catch (_) {
      next = {};
    }
    if (mounted) setState(() => _settings = next);
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    if (settings == null) {
      return const Align(alignment: Alignment.topCenter, child: Padding(padding: EdgeInsets.only(top: 32), child: SpinIcon(size: 20, color: Tw.gray400)));
    }
    bool set(String key) => settings[key] != null && '${settings[key]}'.isNotEmpty;
    return ListenableBuilder(
      listenable: widget.panel.session,
      builder: (context, _) => _BuildsList(
        panel: widget.panel,
        published: widget.panel.session.site?.published ?? false,
        hasIcon: set('icon_url'),
        hasAppleTeam: set('apple_team_id'),
        openUrl: widget.openUrl,
        pollInterval: widget.pollInterval,
      ),
    );
  }
}

class _BuildsList extends StatefulWidget {
  const _BuildsList({
    required this.panel,
    required this.published,
    required this.hasIcon,
    required this.hasAppleTeam,
    required this.openUrl,
    required this.pollInterval,
  });

  final BuilderPanelContext panel;
  final bool published;
  final bool hasIcon;
  final bool hasAppleTeam;
  final Future<bool> Function(String url) openUrl;
  final Duration pollInterval;

  @override
  State<_BuildsList> createState() => _BuildsListState();
}

class _BuildsListState extends State<_BuildsList> with WidgetsBindingObserver {
  List<Map<String, dynamic>>? _builds;
  String _starting = '';
  Map<String, dynamic>? _play;
  String _playError = '';
  bool _connecting = false;

  /// Google's page is open in the browser; the status is read again on return.
  bool _awaitingGoogle = false;
  bool _refreshing = false;
  Object? _playBusy;
  Timer? _poll;

  BuilderPanelContext get _panel => widget.panel;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadPlay().then((_) => _loadBuilds()));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    super.dispose();
  }

  /// Coming back from the browser (Google's sign-in) re-reads Play.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_refresh());
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    await _loadPlay();
    await _loadBuilds();
    if (mounted) setState(() => _refreshing = false);
  }

  Future<void> _loadBuilds() async {
    try {
      final next = await _panel.api.builds(_panel.slug);
      if (mounted) setState(() => _builds = next);
    } catch (e) {
      if (!mounted) return;
      setState(() => _builds ??= []);
      _panel.notify(appPanelError(e, 'Could not load the builds.'.tr));
    }
    _syncPoll();
  }

  Future<void> _loadPlay() async {
    try {
      final next = await _panel.api.play(_panel.slug);
      if (!mounted) return;
      setState(() {
        _play = next;
        _playError = '';
        if (next['connected'] == true) _awaitingGoogle = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _play = null;
        _playError = appPanelError(e, 'Could not load Google Play.'.tr);
      });
    }
  }

  /// GET /builds also refreshes the builds still running at Codemagic.
  bool get _running => (_builds ?? const []).any((b) {
    final play = b['play'] is Map ? b['play'] as Map : const {};
    return !appBuildDone.hasMatch('${b['status'] ?? ''}') || play['status'] == 'uploading';
  });

  void _syncPoll() {
    if (!mounted) return;
    if (_running) {
      _poll ??= Timer.periodic(widget.pollInterval, (_) => unawaited(_loadBuilds()));
    } else {
      _poll?.cancel();
      _poll = null;
    }
  }

  Future<void> _start(String platform) async {
    setState(() => _starting = platform);
    try {
      final result = await _panel.api.startBuild(_panel.slug, platform);
      final message = result['message'];
      if (mounted && message is String && message.isNotEmpty) showToast(context, message);
      await _loadBuilds();
    } catch (e) {
      if (mounted) _panel.notify(appPanelError(e, 'Could not start the build.'.tr));
    } finally {
      if (mounted) setState(() => _starting = '');
    }
  }

  /// Google sends the person back to the web builder with this panel open; the
  /// desktop app picks the status up when its window is focused again.
  Future<void> _connect() async {
    setState(() => _connecting = true);
    try {
      final result = await _panel.api.connectPlay(_panel.slug, playReturnUrl(_panel.slug));
      final authUrl = '${result['auth_url'] ?? ''}';
      if (authUrl.isEmpty) throw StateError('No auth_url');
      await widget.openUrl(authUrl);
      if (mounted) setState(() => _awaitingGoogle = true);
    } catch (e) {
      if (mounted) _panel.notify(appPanelError(e, 'Could not connect Google Play.'.tr));
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  Future<void> _disconnect() async {
    Object? failure;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Disconnect Google Play?'.tr,
      message: 'Disconnect Google Play for this workspace? You can connect again any time.'.tr,
      confirmLabel: 'Disconnect'.tr,
      onConfirm: () async {
        try {
          await _panel.api.disconnectPlay(_panel.slug);
        } catch (e) {
          failure = e;
        }
      },
    );
    if (!confirmed || !mounted) return;
    if (failure != null) {
      _panel.notify(appPanelError(failure!, 'Could not disconnect Google Play.'.tr));
      return;
    }
    showToast(context, 'Google Play disconnected.'.tr);
    await _loadPlay();
    await _loadBuilds();
  }

  Future<void> _runPlay(Map<String, dynamic> build, Future<Map<String, dynamic>> Function() call, String failure) async {
    setState(() => _playBusy = build['id']);
    try {
      final result = await call();
      final message = result['message'];
      if (mounted && message is String && message.isNotEmpty) showToast(context, message);
    } catch (e) {
      if (mounted) _panel.notify(appPanelError(e, failure));
    }
    if (!mounted) return;
    setState(() => _playBusy = null);
    unawaited(_loadBuilds());
  }

  Map<String, String> get _tracks {
    final raw = _play?['tracks'];
    if (raw is Map && raw.isNotEmpty) return {for (final e in raw.entries) '${e.key}': '${e.value}'};
    return {for (final e in defaultPlayTracks.entries) e.key: e.value.tr};
  }

  Future<void> _openDialog(Map<String, dynamic> build, {required bool promote}) async {
    final choice = await showWoxeloDialog<({String track, String notes})>(
      context,
      builder: (_) => _PlayTrackDialog(
        title: promote ? 'Move to another track'.tr : 'Publish to Google Play'.tr,
        button: promote ? 'Move'.tr : 'Publish'.tr,
        promote: promote,
        tracks: _tracks,
      ),
    );
    if (choice == null || !mounted) return;
    final id = build['id'] as Object;
    if (promote) {
      await _runPlay(build, () => _panel.api.promoteOnPlay(_panel.slug, id, choice.track), 'Could not move the build.'.tr);
    } else {
      await _runPlay(
        build,
        () => _panel.api.publishToPlay(_panel.slug, id, track: choice.track, releaseNotes: choice.notes),
        'Could not publish to Google Play.'.tr,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final muted = dark ? Tw.gray400 : Tw.gray500;
    final ready = widget.published && widget.hasIcon;
    final builds = _builds;

    Widget link(String label, VoidCallback onTap) => MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Text(label, style: twText(13, weight: FontWeight.w600, decoration: TextDecoration.underline, color: AppNote.foreground(context, AppNoteTone.amber))),
      ),
    );

    final children = <Widget>[
      Text(
        'Generate an installable build of your app. Make sure the app is published and your icon, credentials and store listing are complete before building.'.tr,
        style: twText(14, color: dark ? Tw.gray300 : Tw.gray600),
      ),
      if (!widget.published)
        AppNote(
          child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('Publish the app first — the build loads the published version.'.tr),
            const Text(' '),
            link('Publish it'.tr, () => _panel.openSection('publish')),
          ]),
        ),
      if (!widget.hasIcon)
        AppNote(
          child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('Add an app icon in App settings first.'.tr),
            const Text(' '),
            link('App settings'.tr, () => _panel.openSection('info')),
          ]),
        ),
      LayoutBuilder(builder: (context, constraints) {
        final android = _BuildCard(
          glyph: const Text('🤖', style: TextStyle(fontSize: 20, height: 1)),
          title: 'Android',
          subtitle: 'Build an APK / AAB for Google Play'.tr,
          color: const Color(0xFF1F8A4C),
          hover: const Color(0xFF19753F),
          label: _starting == 'android' ? 'Starting…'.tr : 'Build Android'.tr,
          spinning: _starting == 'android',
          onTap: !ready || _starting.isNotEmpty ? null : () => _start('android'),
        );
        final ios = _BuildCard(
          glyph: AppleGlyph(color: dark ? Tw.white : const Color(0xFF0F1A3E)),
          title: 'iOS',
          subtitle: 'Build an IPA for the Apple App Store'.tr,
          color: const Color(0xFF0F1A3E),
          hover: const Color(0xFF1D2A5C),
          label: _starting == 'ios' ? 'Starting…'.tr : 'Build iOS'.tr,
          spinning: _starting == 'ios',
          tooltip: widget.hasAppleTeam ? null : 'Add your iOS signing details in App settings → iOS signing'.tr,
          onTap: !ready || !widget.hasAppleTeam || _starting.isNotEmpty ? null : () => _start('ios'),
        );
        if (constraints.maxWidth < 480) return Column(children: [android, const SizedBox(height: 14), ios]);
        return IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: android),
            const SizedBox(width: 14),
            Expanded(child: ios),
          ]),
        );
      }),
      _PlayCard(
        play: _play,
        error: _playError,
        connecting: _connecting,
        awaitingGoogle: _awaitingGoogle,
        refreshing: _refreshing,
        onConnect: _connect,
        onDisconnect: _disconnect,
        onRefresh: _refresh,
      ),
      AppNote(
        tone: AppNoteTone.primary,
        child: Text(
          "Builds take several minutes. Leave this panel open to watch progress — closing it doesn't cancel the build, and reopening picks the status back up.".tr,
        ),
      ),
      AppSectionLabel('Builds'.tr),
      if (builds == null) const Center(child: SpinIcon(size: 20, color: Tw.gray400)),
      if (builds != null && builds.isEmpty) Text('No builds yet.'.tr, style: twText(14, color: muted)),
      if (builds != null && builds.isNotEmpty)
        _BuildsTable(
          builds: builds,
          connected: _play?['connected'] == true,
          busyId: _playBusy,
          openUrl: widget.openUrl,
          onPublish: (b) => _openDialog(b, promote: false),
          onPromote: (b) => _openDialog(b, promote: true),
        ),
    ];

    return PanelBody(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 16), children[i]],
      ]),
    );
  }
}

class _BuildCard extends StatelessWidget {
  const _BuildCard({
    required this.glyph,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.hover,
    required this.label,
    required this.spinning,
    required this.onTap,
    this.tooltip,
  });

  final Widget glyph;
  final String title;
  final String subtitle;
  final Color color;
  final Color hover;
  final String label;
  final bool spinning;
  final VoidCallback? onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Row(children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: dark ? Tw.gray800 : Tw.gray100, borderRadius: BorderRadius.circular(10)),
            child: glyph,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: twText(14, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
              Text(subtitle, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        TwButton(
          onTap: onTap,
          tooltip: tooltip,
          height: 40,
          radius: 10,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          color: color,
          hoverColor: hover,
          border: color,
          alignment: Alignment.center,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (spinning) ...[const SpinIcon(size: 16, color: Tw.white), const SizedBox(width: 8)],
            Text(label, style: twText(14, weight: FontWeight.w700, color: Tw.white)),
          ]),
        ),
      ]),
    );
  }
}

/// PlayCard: connected or not, the package name and upload key, first-time help.
class _PlayCard extends StatelessWidget {
  const _PlayCard({
    required this.play,
    required this.error,
    required this.connecting,
    required this.awaitingGoogle,
    required this.refreshing,
    required this.onConnect,
    required this.onDisconnect,
    required this.onRefresh,
  });

  final Map<String, dynamic>? play;
  final String error;
  final bool connecting;
  final bool awaitingGoogle;
  final bool refreshing;
  final VoidCallback onConnect;
  final VoidCallback onDisconnect;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final border = dark ? AppColors.darkBorder : Tw.gray200;
    final muted = dark ? Tw.gray400 : Tw.gray500;
    final refresh = _IconTap(
      tooltip: 'Refresh'.tr,
      onTap: refreshing ? null : onRefresh,
      child: refreshing ? SpinIcon(size: 16, color: muted) : Icon(LucideIcons.refreshCw, size: 16, color: muted),
    );

    if (error.isNotEmpty) {
      return AppNote(
        tone: AppNoteTone.red,
        child: Row(children: [Expanded(child: Text(error)), const SizedBox(width: 8), refresh]),
      );
    }
    final play = this.play;
    if (play == null) {
      return Container(
        padding: const EdgeInsets.all(16),
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: border)),
        child: SpinIcon(size: 16, color: Tw.gray400),
      );
    }

    final connected = play['connected'] == true;
    final codeStyle = TextStyle(fontFamily: 'monospace', fontSize: 12, color: dark ? Tw.gray300 : Tw.gray700);
    Widget code(String text) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: dark ? Tw.gray800 : Tw.gray100, borderRadius: BorderRadius.circular(6)),
      child: SelectableText(text, style: codeStyle),
    );
    final small = twText(13, color: muted);
    final upload = '${play['upload_key_sha256'] ?? ''}';
    final firstTime = '${play['first_time'] ?? ''}';
    final packageLabel = 'Package'.tr;
    final packageNote = play['package_locked'] == true
        ? 'fixed'.tr
        : 'change it in App settings → App info until the first upload'.tr;
    final uploadLabel = 'Upload key SHA-256'.tr;
    final firstLabel = 'First version:'.tr;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: dark ? Tw.gray800 : Tw.gray100, borderRadius: BorderRadius.circular(10)),
            child: const PlayIcon(),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Google Play', style: twText(14, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
              Text(
                connected ? 'Connected — publish any finished Android build below'.tr : 'Connect once, then publish builds straight to your Play Console'.tr,
                style: twText(12, color: muted),
              ),
            ]),
          ),
          const SizedBox(width: 8),
          refresh,
          const SizedBox(width: 8),
          if (connected)
            AppOutlineButton(label: 'Disconnect'.tr, onTap: onDisconnect)
          else
            PlayButton(
              onTap: connecting ? null : onConnect,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (connecting) ...[const SpinIcon(size: 12, color: Tw.white), const SizedBox(width: 6)],
                Text(connecting ? 'Opening Google…'.tr : 'Connect Google Play'.tr),
              ]),
            ),
        ]),
        if (awaitingGoogle && !connected) ...[
          const SizedBox(height: 12),
          Text(
            'Finish connecting in your browser. This refreshes when you come back to Woxelo, or press Refresh.'.tr,
            style: twText(13, color: muted),
          ),
        ],
        const SizedBox(height: 12),
        Wrap(spacing: 16, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('$packageLabel ', style: small),
            code('${play['package_name'] ?? ''}'),
            Text(' · $packageNote', style: small),
          ]),
          if (upload.isNotEmpty)
            Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('$uploadLabel ', style: small),
              code(upload),
            ]),
        ]),
        if (firstTime.isNotEmpty) ...[
          const SizedBox(height: 12),
          AppNote(
            child: Text.rich(TextSpan(children: [
              TextSpan(text: '$firstLabel ', style: const TextStyle(fontWeight: FontWeight.w700)),
              TextSpan(text: firstTime),
            ])),
          ),
        ],
      ]),
    );
  }
}

/// A small icon button with a tooltip.
class _IconTap extends StatelessWidget {
  const _IconTap({required this.child, required this.onTap, required this.tooltip});

  final Widget child;
  final VoidCallback? onTap;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Semantics(
      button: true,
      label: tooltip,
      child: TwButton(
        onTap: onTap,
        tooltip: tooltip,
        width: 32,
        height: 32,
        alignment: Alignment.center,
        hoverColor: dark ? Tw.gray800 : Tw.gray100,
        child: child,
      ),
    );
  }
}

/// The builds table: Platform, Status, Started, Download, Google Play.
class _BuildsTable extends StatelessWidget {
  const _BuildsTable({
    required this.builds,
    required this.connected,
    required this.busyId,
    required this.openUrl,
    required this.onPublish,
    required this.onPromote,
  });

  final List<Map<String, dynamic>> builds;
  final bool connected;
  final Object? busyId;
  final Future<bool> Function(String url) openUrl;
  final ValueChanged<Map<String, dynamic>> onPublish;
  final ValueChanged<Map<String, dynamic>> onPromote;

  static const _widths = [90.0, 160.0, 150.0, 170.0, 250.0];
  static const _headings = [/*tr*/ 'Platform', /*tr*/ 'Status', /*tr*/ 'Started', /*tr*/ 'Download', 'Google Play'];

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final border = dark ? AppColors.darkBorder : Tw.gray200;
    final cell = twText(13, color: dark ? Tw.gray300 : Tw.gray700);
    final dash = Text('—', style: twText(13, color: Tw.gray400));

    Widget pad(Widget child) => Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), child: child);

    final rows = <TableRow>[
      TableRow(
        decoration: BoxDecoration(color: dark ? const Color(0x661F2937) : Tw.gray50),
        children: [
          for (final h in _headings) pad(Text(h.tr, style: twText(12, weight: FontWeight.w700, color: dark ? Tw.gray400 : Tw.gray500))),
        ],
      ),
      for (final build in builds)
        TableRow(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: border))),
          children: [
            pad(Text(build['platform'] == 'ios' ? 'iOS' : 'Android', style: twText(13, color: dark ? Tw.white : Tw.gray900))),
            pad(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _BuildStatus('${build['status'] ?? ''}'),
              if ('${build['failure_reason'] ?? ''}'.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('${build['failure_reason']}', style: twText(12, color: dark ? Tw.red400 : Tw.red600)),
                ),
            ])),
            pad(Text(appPanelDate(build['triggered_at'] ?? build['finished_at']), style: cell)),
            pad(_downloads(context, build, dash)),
            pad(_PlayCell(item: build, connected: connected, busyId: busyId, onPublish: onPublish, onPromote: onPromote)),
          ],
        ),
    ];

    return Container(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: border)),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(
          columnWidths: {for (var i = 0; i < _widths.length; i++) i: FixedColumnWidth(_widths[i])},
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: rows,
        ),
      ),
    );
  }

  Widget _downloads(BuildContext context, Map<String, dynamic> build, Widget dash) {
    final dark = context.isDark;
    final links = [
      for (final (label, key) in const [('APK', 'apk_url'), ('AAB', 'aab_url'), ('IPA', 'ipa_url')])
        if ('${build[key] ?? ''}'.isNotEmpty) (label, '${build[key]}'),
    ];
    final expires = '${build['expires_at'] ?? ''}';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (links.isEmpty)
        dash
      else
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final (label, url) in links)
            AppOutlineButton(
              label: label,
              tooltip: url,
              icon: Icon(LucideIcons.download, size: 14, color: dark ? Tw.gray200 : Tw.gray800),
              onTap: () => unawaited(openUrl(url)),
            ),
        ]),
      if (expires.isNotEmpty && build['status'] == 'finished' && links.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text('Links expire {date}'.trf({'date': appPanelDate(expires)}), style: twText(11.5, color: dark ? Tw.gray400 : Tw.gray500)),
        ),
    ]);
  }
}

/// BuildStatus: Ready, Failed (or the ended status), else running with a spinner.
class _BuildStatus extends StatelessWidget {
  const _BuildStatus(this.status);

  final String status;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    if (status == 'finished') {
      return AppPill(label: 'Ready'.tr, background: dark ? const Color(0x33064E3B) : Tw.emerald50, foreground: dark ? Tw.emerald400 : Tw.emerald700);
    }
    if (appBuildDone.hasMatch(status)) {
      return AppPill(
        label: status == 'failed' ? 'Failed'.tr : _capitalize(status),
        background: dark ? const Color(0x337F1D1D) : Tw.red50,
        foreground: dark ? Tw.red400 : Tw.red600,
      );
    }
    final fg = dark ? Tw.primary300 : Tw.primary700;
    return AppPill(
      label: _capitalize(status),
      background: dark ? const Color(0x334C1D95) : Tw.primary50,
      foreground: fg,
      leading: SpinIcon(size: 12, color: fg),
    );
  }
}

String _capitalize(String s) => s.split(' ').map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}').join(' ');

/// PlayCell: uploading, on a track (with Move to track), Publish, or why not.
class _PlayCell extends StatelessWidget {
  const _PlayCell({required this.item, required this.connected, required this.busyId, required this.onPublish, required this.onPromote});

  final Map<String, dynamic> item;
  final bool connected;
  final Object? busyId;
  final ValueChanged<Map<String, dynamic>> onPublish;
  final ValueChanged<Map<String, dynamic>> onPromote;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final dash = Text('—', style: twText(13, color: Tw.gray400));
    if (item['platform'] != 'android') return dash;
    final play = item['play'] is Map ? item['play'] as Map : const {};
    final working = busyId != null && busyId == item['id'];
    final note = twText(12, color: dark ? Tw.gray400 : Tw.gray500);
    final List<Widget> body;

    if (working || play['status'] == 'uploading') {
      final fg = dark ? Tw.primary300 : Tw.primary700;
      body = [AppPill(label: 'Uploading…'.tr, background: dark ? const Color(0x334C1D95) : Tw.primary50, foreground: fg, leading: SpinIcon(size: 12, color: fg))];
    } else if (play['published'] == true) {
      final draft = play['status'] == 'draft';
      body = [
        AppPill(
          label: draft
              ? '{track} · draft'.trf({'track': play['track_label'] ?? play['track'] ?? ''})
              : '${play['track_label'] ?? play['track'] ?? ''}',
          background: draft ? (dark ? const Color(0x3378350F) : Tw.amber50) : (dark ? const Color(0x33064E3B) : Tw.emerald50),
          foreground: draft ? (dark ? Tw.amber400 : Tw.amber700) : (dark ? Tw.emerald400 : Tw.emerald700),
        ),
        if (play['track'] != 'production') AppOutlineButton(label: 'Move to track'.tr, onTap: () => onPromote(item)),
      ];
    } else if (play['can_publish'] == true) {
      body = [
        connected
            ? PlayButton(
                onTap: () => onPublish(item),
                child: Row(mainAxisSize: MainAxisSize.min, children: [const PlayIcon(size: 14), const SizedBox(width: 6), Text('Publish'.tr)]),
              )
            : Text('Connect Google Play above to publish this build.'.tr, style: note),
      ];
    } else if (play['needs_rebuild'] == true) {
      body = [Text('Made before Play signing — start a new Android build to publish.'.tr, style: note)];
    } else {
      body = [dash];
    }

    final error = '${play['error'] ?? ''}';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var i = 0; i < body.length; i++) ...[if (i > 0) const SizedBox(height: 6), body[i]],
      if (error.isNotEmpty) ...[
        const SizedBox(height: 6),
        Text(error, style: twText(12, color: dark ? Tw.red400 : Tw.red600)),
      ],
    ]);
  }
}

/// PlayTrackDialog: which Play track, and (publishing only) what's new.
/// Pops with `(track, notes)`, or null when cancelled.
class _PlayTrackDialog extends StatefulWidget {
  const _PlayTrackDialog({required this.title, required this.button, required this.promote, required this.tracks});

  final String title;
  final String button;
  final bool promote;
  final Map<String, String> tracks;

  @override
  State<_PlayTrackDialog> createState() => _PlayTrackDialogState();
}

class _PlayTrackDialogState extends State<_PlayTrackDialog> {
  late final List<String> _keys = widget.tracks.keys.where((k) => !widget.promote || k != 'internal').toList();
  late String _track = _keys.isNotEmpty ? _keys.first : 'internal';
  final _notes = TextEditingController();

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  void _submit() => Navigator.of(context).pop((track: _track, notes: _notes.text.trim()));

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final label = twText(12, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray700);
    final whatsNew = "What's new".tr;
    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 460,
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: dark ? AppColors.darkCard : Tw.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: Tw.shadow2xl,
          ),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const PlayIcon(),
              const SizedBox(width: 10),
              Expanded(child: Text(widget.title, style: twText(18, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900))),
            ]),
            const SizedBox(height: 14),
            Text('Track'.tr, style: label),
            const SizedBox(height: 4),
            TwSelect(
              value: _track,
              options: _keys,
              labelOf: (k) => widget.tracks[k] ?? k,
              onChanged: (k) => setState(() => _track = k),
            ),
            if (!widget.promote) ...[
              const SizedBox(height: 14),
              Text.rich(TextSpan(style: label, children: [
                TextSpan(text: '$whatsNew '),
                TextSpan(text: '(optional)'.tr, style: twText(12, color: Tw.gray400)),
              ])),
              const SizedBox(height: 4),
              TextField(
                controller: _notes,
                minLines: 3,
                maxLines: 3,
                maxLength: 500,
                style: twText(14, color: dark ? Tw.white : Tw.gray900),
                decoration: twInputDecoration(context, hint: 'e.g. Faster checkout and a new rewards screen.'.tr, focus: Tw.primary600),
              ),
            ],
            const SizedBox(height: 14),
            AppNote(
              tone: AppNoteTone.primary,
              child: Text("Internal testing reaches your testers in minutes. Closed, open testing and Production go live after Google's review.".tr),
            ),
            const SizedBox(height: 14),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              AppOutlineButton(label: 'Cancel'.tr, height: 36, fontSize: 14, onTap: () => Navigator.of(context).pop()),
              const SizedBox(width: 8),
              PlayButton(
                height: 36,
                onTap: _submit,
                child: Text(widget.button, style: twText(14, weight: FontWeight.w700, color: Tw.white)),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}
