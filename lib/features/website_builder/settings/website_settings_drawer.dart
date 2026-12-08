import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../analytics/website_analytics_view.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, TwButton, twText;
import '../../react_builder/builder_chrome.dart' show BuilderPanelContext, PanelBody, chatPanelTransition;
import '../../react_builder/panels/activity_panel.dart' show ReactActivityPanel;
import '../../react_builder/panels/theme_panel.dart' show ReactThemePanel;
import '../../react_builder/react_builder_api.dart' show ReactProduct, reactBuilderApiProvider;
import '../../react_builder/react_site_session.dart';
import '../../workspace/workspace_integrations_tab.dart';
import '../website_settings_bindings.dart';
import 'general_section.dart';
import 'seo_section.dart';
import 'settings_ui.dart';
import 'versions_section.dart';
import 'website_settings_api.dart';
import 'website_settings_state.dart';

/// WebsiteSettingsPanel.jsx SIDEBAR_ITEMS + PANEL_TITLES: (key, label, title, icon).
const websiteSettingsItems = [
  ('general', /*tr*/ 'General', /*tr*/ 'General Settings', LucideIcons.settings),
  ('seo', /*tr*/ 'SEO', /*tr*/ 'SEO & Tracking', LucideIcons.search),
  ('theme', /*tr*/ 'Theme', /*tr*/ 'Theme', LucideIcons.palette),
  ('integrations', /*tr*/ 'Integrations', /*tr*/ 'Integrations', LucideIcons.workflow),
  ('versions', /*tr*/ 'Version History', /*tr*/ 'Version History', LucideIcons.history),
  ('logs', /*tr*/ 'Activity Logs', /*tr*/ 'Activity Logs', LucideIcons.scrollText),
  ('analytics', /*tr*/ 'Analytics', /*tr*/ 'Website Analytics', LucideIcons.chartNoAxesCombined),
];

/// builder-settings/WebsiteSettingsDrawer.jsx + WebsiteSettingsPanel.jsx: the
/// HTML website builder's Site Settings, a panel from the right closed by Esc,
/// the ✕ or the backdrop.
///
/// Put it in a Stack over the builder (`Positioned.fill`). Its contents exist
/// only while it is [open], so each opening reads the server again. Opening it
/// or a section writes nothing.
///
/// Theme, Integrations, Activity Logs and Analytics are the screens the other
/// builders use.
class WebsiteSettingsDrawer extends StatefulWidget {
  const WebsiteSettingsDrawer({super.key, required this.open, required this.bindings});

  final bool open;
  final WebsiteSettingsBindings bindings;

  @override
  State<WebsiteSettingsDrawer> createState() => _WebsiteSettingsDrawerState();
}

class _WebsiteSettingsDrawerState extends State<WebsiteSettingsDrawer> {
  /// A scope, so when a focused field goes away Esc still reaches the drawer.
  final _focus = FocusScopeNode(debugLabel: 'Site settings');

  @override
  void initState() {
    super.initState();
    if (widget.open) _takeFocus();
  }

  @override
  void didUpdateWidget(WebsiteSettingsDrawer old) {
    super.didUpdateWidget(old);
    if (widget.open && !old.open) _takeFocus();
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _takeFocus() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.open) _focus.requestFocus();
      });

  // A request can outlive the drawer's contents, or the builder itself. These
  // go to the builder's newest callbacks, and nowhere once it is gone.
  void _notify(String message, {bool error = false}) {
    if (mounted) widget.bindings.notify(message, error: error);
  }

  void _urlUpdated(String url) {
    if (mounted) widget.bindings.onUrlUpdated(url);
  }

  void _restored() {
    if (mounted) widget.bindings.onVersionRestored();
  }

  @override
  Widget build(BuildContext context) {
    final window = MediaQuery.sizeOf(context).width;
    // w-full md:w-[45%], never too narrow for the section beside its nav.
    final width = window < 768 ? window : max(window * .45, 640.0);
    return IgnorePointer(
      ignoring: !widget.open,
      child: Stack(children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: widget.bindings.close,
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
              : FocusScope(
                  node: _focus,
                  onKeyEvent: (_, event) {
                    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) {
                      widget.bindings.close();
                      return KeyEventResult.handled;
                    }
                    return KeyEventResult.ignored;
                  },
                  child: Semantics(
                    label: 'Site settings'.tr,
                    scopesRoute: true,
                    explicitChildNodes: true,
                    child: Material(
                      color: context.isDark ? const Color(0xFF030712) : Tw.white,
                      elevation: 24,
                      child: _SettingsPanel(
                        key: ValueKey(widget.bindings.slug),
                        bindings: widget.bindings,
                        notify: _notify,
                        onUrlUpdated: _urlUpdated,
                        onRestored: _restored,
                      ),
                    ),
                  ),
                ),
        ),
      ]),
    );
  }
}

class _SettingsPanel extends ConsumerStatefulWidget {
  const _SettingsPanel({
    super.key,
    required this.bindings,
    required this.notify,
    required this.onUrlUpdated,
    required this.onRestored,
  });

  final WebsiteSettingsBindings bindings;
  final SettingsNotify notify;
  final ValueChanged<String> onUrlUpdated;
  final VoidCallback onRestored;

  @override
  ConsumerState<_SettingsPanel> createState() => _SettingsPanelState();
}

class _SettingsPanelState extends ConsumerState<_SettingsPanel> {
  String _section = websiteSettingsItems.first.$1;
  late final WebsiteSeoState _seo;
  late final SiteTrackingState _tracking;

  /// The shared panels take the React builders' context. Only its sendToChat
  /// is used here; the session is never loaded.
  ReactSiteSession? _session;

  @override
  void initState() {
    super.initState();
    final api = ref.read(websiteSettingsApiProvider);
    _seo = WebsiteSeoState(api, widget.bindings.slug, widget.notify);
    _tracking = SiteTrackingState(api, widget.bindings.slug, widget.notify);
  }

  @override
  void didUpdateWidget(_SettingsPanel old) {
    super.didUpdateWidget(old);
    if (old.bindings.isOptimizing && !widget.bindings.isOptimizing) {
      // Not during the builder's build: it notifies the open section.
      scheduleMicrotask(() {
        if (mounted) unawaited(_seo.syncAfterOptimize());
      });
    }
  }

  @override
  void dispose() {
    _seo.dispose();
    _tracking.dispose();
    _session?.dispose();
    super.dispose();
  }

  BuilderPanelContext _panelContext() {
    final api = ref.read(reactBuilderApiProvider(ReactProduct.site));
    return BuilderPanelContext(
      api: api,
      session: _session ??= ReactSiteSession(api: api, slug: widget.bindings.slug),
      notify: (m) => widget.notify(m, error: true),
      close: widget.bindings.close,
      sendToChat: widget.bindings.sendToChat,
      openSection: (_) {},
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final border = dark ? Tw.gray800 : Tw.gray200;
    final current = websiteSettingsItems.firstWhere((s) => s.$1 == _section);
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
                child: Text('Site Settings'.tr,
                    overflow: TextOverflow.ellipsis,
                    style: twText(14, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
              ),
            ]),
          ),
          Expanded(
            child: ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
              for (final (key, label, _, icon) in websiteSettingsItems) _navRow(key, label, icon, dark),
            ]),
          ),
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
                onTap: widget.bindings.close,
                tooltip: 'Close settings'.tr,
                padding: const EdgeInsets.all(8),
                hoverColor: dark ? Tw.gray800 : Tw.gray100,
                child: const Icon(LucideIcons.x, size: 20, color: Tw.gray500),
              ),
            ]),
          ),
          Expanded(child: KeyedSubtree(key: ValueKey(_section), child: _body(dark))),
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
              child: Text(label.tr,
                  overflow: TextOverflow.ellipsis,
                  style: twText(14, weight: active ? FontWeight.w600 : FontWeight.w400, color: fg)),
            ),
          ]),
        );
      },
    );
  }

  Widget _body(bool dark) {
    final b = widget.bindings;
    switch (_section) {
      case 'general':
        return GeneralSection(bindings: b, notify: widget.notify, onUrlUpdated: widget.onUrlUpdated);
      case 'seo':
        return SeoSection(seo: _seo, tracking: _tracking, bindings: b);
      case 'theme':
        return ReactThemePanel(panel: _panelContext());
      case 'integrations':
        return PanelBody(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SettingsGroupTitle('Connected services'.tr,
                hint:
                    'Connect email, payment, analytics and messaging services once. Every project in this workspace shares them.'.tr),
            const _DrawerSized(child: WorkspaceIntegrationsTab()),
          ]),
        );
      case 'versions':
        return WebsiteVersionsSection(bindings: b, notify: widget.notify, onRestored: widget.onRestored);
      case 'logs':
        // Never null: the panel would fall back to a React record there isn't.
        return ReactActivityPanel(panel: _panelContext(), projectId: hasId(b.projectId) ? b.projectId : '');
      default:
        return PanelBody(child: hasId(b.projectId) ? _analytics(b) : _noAnalytics(dark));
    }
  }

  Widget _analytics(WebsiteSettingsBindings b) => _DrawerSized(
        child: WebsiteAnalyticsView(
          projectId: '${b.projectId}',
          projectType: b.projectType.isEmpty ? '—' : b.projectType,
          drawer: true,
          onToast: (message, {error = true}) => widget.notify(message, error: error),
        ),
      );

  /// WebsiteAnalyticsSection.jsx, before the builder knows its project.
  Widget _noAnalytics(bool dark) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 64, horizontal: 24),
        child: Column(children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: dark ? Tw.gray800 : Tw.gray100, borderRadius: BorderRadius.circular(16)),
            child: Icon(LucideIcons.chartColumn, size: 24, color: settingsMuted(context)),
          ),
          const SizedBox(height: 16),
          Text("Analytics aren't available yet".tr,
              textAlign: TextAlign.center,
              style: twText(16, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 384),
            child: Text(
              'This site has no project attached, so there is nothing to report on. Save the site and reopen '
              'settings to see its traffic.'.tr,
              textAlign: TextAlign.center,
              style: twText(14, color: dark ? Tw.gray400 : Tw.gray500),
            ),
          ),
        ]),
      );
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
