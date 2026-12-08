import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../analytics/website_analytics_view.dart';
import '../projects/widgets/react_project_card.dart' show SpinIcon, Tw, TwButton, twText;
import '../react_builder/builder_chrome.dart' show BuilderPanelContext, PanelBody, chatPanelTransition;
import '../react_builder/panels/activity_panel.dart' show ReactActivityPanel, formatClockTime, formatDayLabel, formatRelativeTime;
import '../react_builder/panels/panel_shared.dart' show formatPanelDateOrBlank, parsePanelDate;
import '../react_builder/panels/theme_panel.dart' show ReactThemePanel;
import '../react_builder/react_builder_api.dart' show ReactProduct, reactBuilderApiProvider;
import '../react_builder/react_site_session.dart';
import '../workspace/workspace_integrations_tab.dart';
import 'legal_builder_api.dart';

/// projectSettingsSections.jsx PROJECT_SETTINGS_ITEMS: (key, label, title, icon).
const legalSettingsItems = [
  ('theme', /*tr*/ 'Theme', /*tr*/ 'Colour Theme', LucideIcons.palette),
  ('integrations', /*tr*/ 'Integrations', /*tr*/ 'Connected Services', LucideIcons.workflow),
  ('versions', /*tr*/ 'Version History', /*tr*/ 'Version History', LucideIcons.history),
  ('logs', /*tr*/ 'Activity Logs', /*tr*/ 'Activity Logs', LucideIcons.scrollText),
  ('analytics', /*tr*/ 'Analytics', /*tr*/ 'Analytics', LucideIcons.chartNoAxesCombined),
];

/// builder-settings/ProjectSettingsDrawer.jsx + ProjectSettingsPanel.jsx, as
/// the legal builder opens it ("Page Settings"): the sections that belong to a
/// project rather than a website.
///
/// Theme, Activity Logs, Analytics and Integrations are the screens already
/// ported for the other builders; Version History is [LegalVersionsSection].
/// The sections mount only while the drawer is open, so each opens fresh.
class LegalSettingsDrawer extends ConsumerStatefulWidget {
  const LegalSettingsDrawer({
    super.key,
    required this.open,
    required this.onClose,
    required this.data,
    required this.onSendToChat,
    required this.onToast,
    required this.onVersionRestored,
  });

  final bool open;
  final VoidCallback onClose;
  final LegalPageData data;

  /// Fills the chat box; never sends.
  final void Function(String prompt) onSendToChat;
  final void Function(String message, {bool error}) onToast;
  final VoidCallback onVersionRestored;

  @override
  ConsumerState<LegalSettingsDrawer> createState() => _LegalSettingsDrawerState();
}

class _LegalSettingsDrawerState extends ConsumerState<LegalSettingsDrawer> {
  final _focus = FocusNode();
  String _section = legalSettingsItems.first.$1;

  /// The shared panels take the React builders' context. Only its sendToChat
  /// is used here; the session is never loaded.
  ReactSiteSession? _session;

  @override
  void didUpdateWidget(LegalSettingsDrawer old) {
    super.didUpdateWidget(old);
    if (widget.open && !old.open) {
      _section = legalSettingsItems.first.$1;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _session?.dispose();
    super.dispose();
  }

  BuilderPanelContext _panelContext() {
    final api = ref.read(reactBuilderApiProvider(ReactProduct.site));
    return BuilderPanelContext(
      api: api,
      session: _session ??= ReactSiteSession(api: api, slug: widget.data.slug),
      notify: (m) => widget.onToast(m, error: true),
      close: widget.onClose,
      sendToChat: widget.onSendToChat,
      openSection: (_) {},
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final window = MediaQuery.sizeOf(context).width;
    // w-full md:w-[45%], never too narrow for the section beside its nav.
    final width = window < 768 ? window : min(window, max(window * .45, 640.0));
    return IgnorePointer(
      ignoring: !widget.open,
      child: Stack(children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: widget.onClose,
            child: AnimatedOpacity(
              opacity: widget.open ? 1 : 0,
              duration: chatPanelTransition,
              child: const ColoredBox(color: Color(0x66000000)),
            ),
          ),
        ),
        AnimatedPositioned(
          duration: chatPanelTransition,
          curve: Curves.easeOut,
          top: 0,
          bottom: 0,
          right: widget.open ? 0 : -width - 40,
          width: width,
          child: !widget.open
              ? const SizedBox.shrink()
              : Focus(
                  focusNode: _focus,
                  onKeyEvent: (_, event) {
                    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) {
                      widget.onClose();
                      return KeyEventResult.handled;
                    }
                    return KeyEventResult.ignored;
                  },
                  child: Semantics(
                    label: 'Project settings'.tr,
                    scopesRoute: true,
                    explicitChildNodes: true,
                    child: Material(color: dark ? const Color(0xFF030712) : Tw.white, elevation: 24, child: _panel(dark)),
                  ),
                ),
        ),
      ]),
    );
  }

  Widget _panel(bool dark) {
    final border = dark ? Tw.gray800 : Tw.gray200;
    final current = legalSettingsItems.firstWhere((s) => s.$1 == _section);
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        width: 224,
        decoration: BoxDecoration(border: Border(right: BorderSide(color: border))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: border))),
            child: Row(children: [
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(color: const Color(0xFF2563EB), borderRadius: BorderRadius.circular(4)),
                child: const Icon(LucideIcons.settings, size: 12, color: Tw.white),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text('Page Settings'.tr,
                    overflow: TextOverflow.ellipsis,
                    style: twText(14, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
              ),
            ]),
          ),
          const SizedBox(height: 8),
          for (final (key, label, _, icon) in legalSettingsItems) _navRow(key, label.tr, icon, dark),
        ]),
      ),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: border))),
            child: Row(children: [
              Expanded(
                child: Text(current.$3.tr,
                    overflow: TextOverflow.ellipsis,
                    style: twText(18, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
              ),
              TwButton(
                onTap: widget.onClose,
                tooltip: 'Close settings'.tr,
                padding: const EdgeInsets.all(8),
                hoverColor: dark ? Tw.gray800 : Tw.gray100,
                child: const Icon(LucideIcons.x, size: 20, color: Tw.gray500),
              ),
            ]),
          ),
          Expanded(child: KeyedSubtree(key: ValueKey(_section), child: _sectionBody(dark))),
        ]),
      ),
    ]);
  }

  Widget _navRow(String key, String label, IconData icon, bool dark) {
    final active = key == _section;
    final blue = dark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);
    return Hoverable(
      onTap: () => setState(() => _section = key),
      builder: (h) {
        final fg = active ? blue : (h ? (dark ? Tw.gray200 : Tw.gray900) : (dark ? Tw.gray400 : Tw.gray600));
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          decoration: BoxDecoration(
            color: active
                ? (dark ? const Color(0x331E3A8A) : Tw.blue50)
                : (h ? (dark ? const Color(0x801F2937) : Tw.gray50) : null),
            border: Border(left: BorderSide(width: 2, color: active ? blue : const Color(0x00000000))),
          ),
          child: Row(children: [
            Icon(icon, size: 16, color: fg),
            const SizedBox(width: 10),
            Expanded(
              child: Text(label,
                  overflow: TextOverflow.ellipsis,
                  style: twText(14, weight: active ? FontWeight.w600 : FontWeight.w400, color: fg)),
            ),
          ]),
        );
      },
    );
  }

  Widget _sectionBody(bool dark) {
    final data = widget.data;
    switch (_section) {
      case 'theme':
        return ReactThemePanel(panel: _panelContext());
      case 'logs':
        return ReactActivityPanel(panel: _panelContext(), projectId: data.projectId);
      case 'versions':
        return LegalVersionsSection(data: data, onToast: widget.onToast, onRestored: widget.onVersionRestored);
      case 'analytics':
        return PanelBody(
          child: _DrawerSized(
            child: WebsiteAnalyticsView(
              projectId: '${data.projectId ?? ''}',
              projectType: data.projectKind.isEmpty ? 'legal_page' : data.projectKind,
              drawer: true,
              onToast: (message, {error = true}) => widget.onToast(message, error: error),
            ),
          ),
        );
      default:
        return PanelBody(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _GroupTitle(
              'Connected services'.tr,
              'Connect email, payment, analytics and messaging services once. Every project in this workspace shares them.'.tr,
            ),
            const _DrawerSized(child: WorkspaceIntegrationsTab()),
          ]),
        );
    }
  }
}

/// The shared sections pick their columns from the window's width, and the
/// drawer is far narrower: this makes them use two where they fit, else one.
class _DrawerSized extends StatelessWidget {
  const _DrawerSized({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            size: Size(box.maxWidth >= 520 ? 800 : 600, MediaQuery.sizeOf(context).height),
          ),
          child: child,
        ),
      );
}

/// SettingsUI.jsx GroupTitle.
class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.title, this.hint);

  final String title;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title.toUpperCase(),
            style: twText(12, weight: FontWeight.w600, color: dark ? Tw.gray400 : Tw.gray500).copyWith(letterSpacing: .6)),
        const SizedBox(height: 4),
        Text(hint, style: twText(12, color: dark ? Tw.gray500 : Tw.gray400)),
      ]),
    );
  }
}

/// builder-settings/VersionHistorySection.jsx + useVersionHistory.js: the saved
/// snapshots, newest first, each with Restore, under a pinned "Current" row.
/// Restoring happens on the server; [onRestored] refetches the document.
class LegalVersionsSection extends ConsumerStatefulWidget {
  const LegalVersionsSection({super.key, required this.data, required this.onToast, required this.onRestored});

  final LegalPageData data;
  final void Function(String message, {bool error}) onToast;
  final VoidCallback onRestored;

  @override
  ConsumerState<LegalVersionsSection> createState() => _LegalVersionsSectionState();
}

class _LegalVersionsSectionState extends ConsumerState<LegalVersionsSection> {
  List<LegalVersion> _versions = const [];
  bool _loading = true;
  String _loadError = '';
  String _restoringId = '';
  String _restoreError = '';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final projectId = widget.data.projectId;
    if (projectId == null) {
      setState(() => _loading = false);
      return;
    }
    setState(() {
      _loading = true;
      _loadError = '';
      _restoreError = '';
    });
    try {
      final versions = await ref.read(legalBuilderApiProvider).loadVersions(projectId);
      if (mounted) setState(() => _versions = versions);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _versions = const [];
        _loadError = extractLegalError(e, 'Failed to load version history'.tr).message;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _restore(LegalVersion version) async {
    if (_restoringId.isNotEmpty) return;
    setState(() {
      _restoringId = version.id;
      _restoreError = '';
    });
    final (projectId, pageId) = (widget.data.projectId, widget.data.itemId);
    try {
      if (projectId == null) throw StateError('Missing project id'.tr);
      if (pageId == null) throw StateError('This site has no saved pages to restore yet.'.tr);
      final message = await ref
          .read(legalBuilderApiProvider)
          .restoreVersion(projectId: projectId, pageId: pageId, versionId: version.id);
      widget.onRestored();
      widget.onToast(message);
      if (mounted) {
        setState(() => _restoringId = '');
        unawaited(_load());
      }
    } catch (e) {
      final message = extractLegalError(e, 'Failed to restore this version'.tr).message;
      widget.onToast(message, error: true);
      if (mounted) {
        setState(() {
          _restoringId = '';
          _restoreError = message;
        });
      }
    }
  }

  static String _cap(String s) => s.isEmpty ? '' : s[0].toUpperCase() + s.substring(1);

  static String _time(String value) {
    if (parsePanelDate(value) == null) return 'Time unknown'.tr;
    // formatDayLabel may answer in the interface language.
    final day = formatDayLabel(value);
    return day == 'Yesterday' || day == 'Yesterday'.tr
        ? 'Yesterday, {time}'.trf({'time': formatClockTime(value)})
        : formatRelativeTime(value);
  }

  static String _title(LegalVersion v, int index) => v.versionNumber.isNotEmpty
      ? 'Version {number}'.trf({'number': v.versionNumber})
      : (v.pageName.isNotEmpty ? _cap(v.pageName) : 'Version {number}'.trf({'number': index + 1}));

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final restoring = _restoringId.isNotEmpty;
    final muted = dark ? Tw.gray500 : Tw.gray400;
    final line = dark ? Tw.gray800 : Tw.gray200;
    return PanelBody(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _GroupTitle(
          'Version history'.tr,
          'Every save is kept as a snapshot of the whole site. Restore one to roll the site back to how it looked then.'.tr,
        ),
        Row(children: [
          Expanded(
            child: Text(
              _loading
                  ? 'Loading versions…'.tr
                  : (_versions.length == 1 ? '1 saved version'.tr : '{count} saved versions'.trf({'count': _versions.length})),
              overflow: TextOverflow.ellipsis,
              style: twText(12, color: muted),
            ),
          ),
          const SizedBox(width: 12),
          TwButton(
            onTap: _loading || restoring ? null : () => unawaited(_load()),
            tooltip: 'Reload version history'.tr,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            border: dark ? Tw.gray700 : Tw.gray200,
            hoverColor: dark ? Tw.gray800 : Tw.gray50,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              _loading
                  ? SpinIcon(icon: LucideIcons.refreshCw, size: 14, color: dark ? Tw.gray300 : Tw.gray600)
                  : Icon(LucideIcons.refreshCw, size: 14, color: dark ? Tw.gray300 : Tw.gray600),
              const SizedBox(width: 6),
              Text('Refresh'.tr, style: twText(12, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray600)),
            ]),
          ),
        ]),
        const SizedBox(height: 20),
        if (_loadError.isNotEmpty) _errorBox(_loadError, dark, retry: true),
        if (_restoreError.isNotEmpty) _errorBox(_restoreError, dark),
        if (_loading)
          const Padding(padding: EdgeInsets.only(top: 32), child: Center(child: SpinIcon(size: 20, color: Tw.gray400)))
        else if (_versions.isEmpty && _loadError.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 48),
            child: Column(children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: dark ? Tw.gray800 : Tw.gray50,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
                ),
                child: Icon(LucideIcons.history, size: 24, color: muted),
              ),
              const SizedBox(height: 16),
              Text('No earlier versions yet'.tr,
                  textAlign: TextAlign.center,
                  style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Text(
                  'This site only has the version that is live. The next time you save, the one before it is kept here.'.tr,
                  textAlign: TextAlign.center,
                  style: twText(12, color: dark ? Tw.gray400 : Tw.gray500),
                ),
              ),
            ]),
          )
        else if (_versions.isNotEmpty)
          Container(
            decoration: BoxDecoration(
              color: dark ? Tw.gray900 : Tw.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: line),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _row(
                dark,
                'Current'.tr,
                'Live now'.tr,
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: dark ? const Color(0x4014532D) : const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: dark ? const Color(0x8014532D) : const Color(0xFFBBF7D0)),
                  ),
                  child: Text('Live'.tr,
                      style: twText(12,
                          weight: FontWeight.w600, color: dark ? const Color(0xFF4ADE80) : const Color(0xFF15803D))),
                ),
              ),
              for (final (i, v) in _versions.indexed) ...[
                Divider(height: 1, thickness: 1, color: line),
                _row(
                  dark,
                  _title(v, i),
                  [_time(v.createdAt), _cap(v.pageName)].where((s) => s.isNotEmpty).join(' · '),
                  TwButton(
                    onTap: restoring ? null : () => unawaited(_restore(v)),
                    tooltip: 'Restore the site to {version}'.trf({'version': _title(v, i)}),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    border: dark ? Tw.gray700 : Tw.gray200,
                    hoverColor: dark ? Tw.gray800 : Tw.primary50,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (_restoringId == v.id) ...[
                        SpinIcon(size: 14, color: dark ? Tw.gray200 : Tw.gray700),
                        const SizedBox(width: 6),
                      ],
                      Text(_restoringId == v.id ? 'Restoring…'.tr : 'Restore'.tr,
                          style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray200 : Tw.gray700)),
                    ]),
                  ),
                  tooltip: formatPanelDateOrBlank(v.createdAt),
                ),
              ],
            ]),
          ),
      ]),
    );
  }

  Widget _row(bool dark, String title, String subtitle, Widget action, {String tooltip = ''}) {
    final time = Text(subtitle,
        overflow: TextOverflow.ellipsis, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                overflow: TextOverflow.ellipsis,
                style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
            const SizedBox(height: 2),
            tooltip.isEmpty ? time : Tooltip(message: tooltip, child: time),
          ]),
        ),
        const SizedBox(width: 12),
        action,
      ]),
    );
  }

  Widget _errorBox(String message, bool dark, {bool retry = false}) => Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: dark ? Tw.red900.withValues(alpha: .2) : Tw.red50,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: dark ? Tw.red800 : Tw.red200),
        ),
        child: Wrap(spacing: 4, runSpacing: 4, children: [
          Text(message, style: twText(14, color: dark ? Tw.red300 : Tw.red700)),
          if (retry)
            Hoverable(
              onTap: () => unawaited(_load()),
              builder: (h) => Text('Try again'.tr,
                  style: twText(14,
                      weight: FontWeight.w600,
                      color: dark ? Tw.red300 : Tw.red700,
                      decoration: h ? null : TextDecoration.underline)),
            ),
        ]),
      );
}
