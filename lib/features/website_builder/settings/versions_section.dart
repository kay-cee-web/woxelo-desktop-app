import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../legal_builder/legal_builder_api.dart' show LegalVersion;
import '../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, TwButton, twText;
import '../../react_builder/builder_chrome.dart' show PanelBody;
import '../../react_builder/panels/activity_panel.dart' show formatClockTime, formatDayLabel, formatRelativeTime;
import '../../react_builder/panels/panel_shared.dart' show formatPanelDateOrBlank, parsePanelDate;
import '../website_settings_bindings.dart';
import 'settings_ui.dart';
import 'website_settings_api.dart';
import 'website_settings_state.dart';

/// builder-settings/VersionHistorySection.jsx + useVersionHistory.js: the
/// project's saved snapshots, newest first, under a pinned "Current" row (the
/// live site is not one of the saved versions).
///
/// Restoring rolls the whole site back on the server, page by page (see
/// [WebsiteSettingsApi.restoreVersion]); [onRestored] makes the builder read
/// the project again.
class WebsiteVersionsSection extends ConsumerStatefulWidget {
  const WebsiteVersionsSection({super.key, required this.bindings, required this.notify, required this.onRestored});

  final WebsiteSettingsBindings bindings;
  final SettingsNotify notify;
  final VoidCallback onRestored;

  @override
  ConsumerState<WebsiteVersionsSection> createState() => _WebsiteVersionsSectionState();
}

class _WebsiteVersionsSectionState extends ConsumerState<WebsiteVersionsSection> {
  List<LegalVersion> _versions = const [];
  bool _loading = true;
  String _loadError = '';
  String _restoringId = '';
  String _restoreError = '';
  int _token = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(WebsiteVersionsSection old) {
    super.didUpdateWidget(old);
    if (old.bindings.projectId != widget.bindings.projectId) unawaited(_load());
  }

  Future<void> _load() async {
    final token = ++_token;
    final projectId = widget.bindings.projectId;
    setState(() {
      _loadError = '';
      _restoreError = '';
      _loading = hasId(projectId);
      if (!_loading) _versions = const [];
    });
    if (!hasId(projectId)) return;
    var versions = const <LegalVersion>[];
    var error = '';
    try {
      versions = await ref.read(websiteSettingsApiProvider).loadVersions(projectId!);
    } catch (e) {
      error = settingsErrorText(e, 'Failed to load version history'.tr);
    }
    if (!mounted || token != _token) return;
    setState(() {
      _versions = versions;
      _loadError = error;
      _loading = false;
    });
  }

  Future<void> _restore(LegalVersion version) async {
    if (_restoringId.isNotEmpty) return;
    final (b, notify, onRestored) = (widget.bindings, widget.notify, widget.onRestored);
    setState(() {
      _restoringId = version.id;
      _restoreError = '';
    });
    try {
      final message = await ref.read(websiteSettingsApiProvider).restoreVersion(
          projectId: b.projectId, pageType: b.builderKind, pages: b.pages, versionId: version.id);
      onRestored();
      notify(message);
      if (!mounted) return;
      setState(() => _restoringId = '');
      // The rollback is itself a new entry.
      unawaited(_load());
    } catch (e) {
      final message = settingsErrorText(e, 'Failed to restore this version'.tr);
      notify(message, error: true);
      if (!mounted) return;
      setState(() {
        _restoringId = '';
        _restoreError = message;
      });
    }
  }

  static String _cap(String s) => s.isEmpty ? '' : s[0].toUpperCase() + s.substring(1);

  /// "Yesterday" alone covers 24 hours, so it carries the clock time too.
  static String _time(String value) {
    if (parsePanelDate(value) == null) return 'Time unknown'.tr;
    // formatDayLabel may already be translated by its owner.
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
    final muted = settingsMuted(context);
    final line = dark ? Tw.gray800 : Tw.gray200;
    final button = dark ? Tw.gray200 : Tw.gray700;
    return PanelBody(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SettingsGroupTitle('Version history'.tr,
            hint:
                'Every save is kept as a snapshot of the whole site. Restore one to roll the site back to how it looked then.'.tr),
        Row(children: [
          Expanded(
            child: Text(
              _loading
                  ? 'Loading versions…'.tr
                  : _versions.length == 1
                      ? '1 saved version'.tr
                      : '{count} saved versions'.trf({'count': _versions.length}),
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
        if (_loadError.isNotEmpty) SettingsCallout.error(_loadError, onRetry: () => unawaited(_load())),
        if (_restoreError.isNotEmpty) SettingsCallout.error(_restoreError),
        if (_loading)
          _skeleton(dark, line)
        else if (_versions.isEmpty && _loadError.isEmpty)
          _empty(dark, muted)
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
                    color: dark ? settingsGreen.bgDark : settingsGreen.bg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: dark ? settingsGreen.borderDark : settingsGreen.border),
                  ),
                  child: Text('Live'.tr,
                      style: twText(12,
                          weight: FontWeight.w600, color: dark ? settingsGreen.dark : const Color(0xFF15803D))),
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
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    border: dark ? Tw.gray700 : Tw.gray200,
                    hoverColor: dark ? Tw.gray800 : Tw.primary50,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (_restoringId == v.id) ...[SpinIcon(size: 14, color: button), const SizedBox(width: 6)],
                      Text(_restoringId == v.id ? 'Restoring…'.tr : 'Restore'.tr,
                          style: twText(14, weight: FontWeight.w500, color: button)),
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
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: twText(12, color: dark ? Tw.gray400 : Tw.gray500));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                maxLines: 1,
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

  Widget _empty(bool dark, Color muted) => Padding(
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
              style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Text(
              'This site only has the version that is live. The next time you save, the one before it is kept here.'.tr,
              textAlign: TextAlign.center,
              style: twText(12, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 19.5),
            ),
          ),
        ]),
      );

  /// VersionsSkeleton: rows shaped like the card, so the layout doesn't jump.
  Widget _skeleton(bool dark, Color line) {
    Widget bar(double w, double h) => Container(
          width: w,
          height: h,
          decoration: BoxDecoration(color: dark ? Tw.gray800 : Tw.gray100, borderRadius: BorderRadius.circular(4)),
        );
    return Container(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: line)),
      child: Column(children: [
        for (var i = 0; i < 4; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Row(children: [
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                bar(96, 12),
                const SizedBox(height: 8),
                bar(128, 10),
              ]),
              const Spacer(),
              bar(96, 36),
            ]),
          ),
      ]),
    );
  }
}
