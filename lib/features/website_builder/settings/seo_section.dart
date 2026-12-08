import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../gallery/image_gallery.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, TwSelect, twText;
import '../../react_builder/builder_chrome.dart' show PanelBody;
import '../website_settings_bindings.dart';
import 'settings_ui.dart';
import 'website_settings_api.dart';
import 'website_settings_state.dart';

/// Opens the image gallery for the favicon and resolves the picked URL; tests
/// put their own here.
final websiteFaviconPickerProvider = Provider<Future<String?> Function(BuildContext context)>(
  (ref) => (context) async => (await showImageGallery(context, directSelect: true))?.url,
);

/// seoFields.js SEO_TABS.
const seoTabs = [
  ('meta', /*tr*/ 'Meta data'),
  ('favicon', /*tr*/ 'Favicon'),
  ('analytics', /*tr*/ 'Analytics'),
  ('pixels', /*tr*/ 'Pixels'),
  ('verification', /*tr*/ 'Verification'),
];

/// seoFields.js META_FIELDS.
const _metaFields = <({String key, String label, String placeholder, String help, int rows, int limit})>[
  (
    key: 'meta_title',
    label: /*tr*/ 'Page Title',
    placeholder: /*tr*/ 'Woxelo — Describe your business, get a complete website',
    help: /*tr*/ 'Shown in the browser tab and as the headline in search results.',
    rows: 0,
    limit: 60,
  ),
  (
    key: 'meta_description',
    label: /*tr*/ 'Page Meta Description',
    placeholder:
        /*tr*/ 'Woxelo turns a simple description into a complete website or app — copy, design and structure already handled.',
    help: /*tr*/ 'The summary under your title in search results.',
    rows: 3,
    limit: 160,
  ),
  (
    key: 'meta_keyword',
    label: /*tr*/ 'Page Meta Keywords',
    placeholder: /*tr*/ 'website builder, ai website, no-code',
    help: /*tr*/ 'Comma-separated. Most search engines ignore these now, but some tools still read them.',
    rows: 2,
    limit: 0,
  ),
];

/// builder-settings/SeoSection.jsx: five tabs over two pieces of state.
///
/// Meta data is one page's columns, saved by [WebsiteSeoState]; Analytics,
/// Pixels and Verification are site-wide, saved by [SiteTrackingState]. The
/// bar at the bottom commits the tab being looked at. The favicon saves as
/// soon as it is picked.
class SeoSection extends ConsumerStatefulWidget {
  const SeoSection({super.key, required this.seo, required this.tracking, required this.bindings});

  final WebsiteSeoState seo;
  final SiteTrackingState tracking;
  final WebsiteSettingsBindings bindings;

  @override
  ConsumerState<SeoSection> createState() => _SeoSectionState();
}

class _SeoSectionState extends ConsumerState<SeoSection> {
  String _tab = 'meta';

  Future<void> _pickFavicon() async {
    final seo = widget.seo;
    final url = await ref.read(websiteFaviconPickerProvider)(context);
    if (url != null) await seo.setFavicon(url);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([widget.seo, widget.tracking]),
        builder: (context, _) => _content(context),
      );

  Widget _content(BuildContext context) {
    final seo = widget.seo;
    final tracking = widget.tracking;
    if (seo.loading) return PanelBody(child: SettingsLoading('Loading your site settings…'.tr));
    if (seo.loadError.isNotEmpty) return PanelBody(child: SettingsCallout.error(seo.loadError));

    final siteWide = trackingGroups.containsKey(_tab);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: PanelBody(
          key: ValueKey(_tab),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SettingsTabs(tabs: seoTabs, active: _tab, onChanged: (key) => setState(() => _tab = key)),
            if (_tab == 'meta') ..._meta(context) else if (_tab == 'favicon') ..._favicon(context) else ..._tracking(),
          ]),
        ),
      ),
      if (siteWide)
        SettingsSaveBar(
          onSave: () => unawaited(tracking.save()),
          saving: tracking.saving,
          dirty: tracking.dirty,
          disabled: tracking.errors.isNotEmpty || tracking.loading || tracking.loadError.isNotEmpty,
          error: tracking.saveError,
          label: 'Save tracking'.tr,
        )
      else if (_tab == 'meta' && seo.pages.isNotEmpty)
        SettingsSaveBar(
          onSave: () => unawaited(seo.save()),
          saving: seo.saving,
          dirty: seo.dirty,
          error: seo.saveError,
        ),
    ]);
  }

  // ── Meta data ─────────────────────────────────────────────────────────────

  List<Widget> _meta(BuildContext context) {
    final dark = context.isDark;
    final seo = widget.seo;
    final page = seo.currentPage;
    if (page == null) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 64),
          child: Text(
            'This site has no saved pages yet. Generate or save a page first, then come back to set its SEO.'.tr,
            textAlign: TextAlign.center,
            style: twText(14, color: dark ? Tw.gray400 : Tw.gray500),
          ),
        ),
      ];
    }
    final count = widget.tracking.activeCount;
    return [
      SettingsLabel('Editing page'.tr),
      TwSelect(
        value: seo.selectedPage,
        options: [for (final p in seo.pages) p.pagename],
        labelOf: (name) => name,
        onChanged: seo.selectPage,
      ),
      const SizedBox(height: 6),
      Text('Title, description and keywords are saved per page. Favicon and tracking apply to the whole site.'.tr,
          style: twText(12, color: settingsMuted(context))),
      const SizedBox(height: 24),
      for (final f in _metaFields)
        SettingsTextField(
          key: ValueKey('seo-${f.key}'),
          label: f.label.tr,
          value: page[f.key],
          onChanged: (v) => seo.updateField(f.key, v),
          placeholder: f.placeholder.tr,
          help: f.help.tr,
          rows: f.rows,
          limit: f.limit,
        ),
      Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.only(top: 24),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: dark ? Tw.gray800 : Tw.gray200))),
        child: SettingsGroupTitle('Header includes'.tr,
            hint: 'Goes into "{page}"\'s <head>. Switch pages with the picker above.'.trf({'page': seo.selectedPage})),
      ),
      // The person's own markup only: the server adds the tracking tags.
      SettingsTextField(
        key: const ValueKey('seo-header_includes'),
        label: 'Custom head markup'.tr,
        value: page['header_includes'],
        onChanged: (v) => seo.updateField('header_includes', v),
        placeholder: '<link rel="stylesheet" href="https://..." />\n<meta name="author" content="..." />',
        help: 'Custom fonts, third-party stylesheets, anything else your page needs.'.tr,
        rows: 8,
        mono: true,
      ),
      _card(
        dark,
        icon: LucideIcons.shieldCheck,
        iconSize: 14,
        iconColor: settingsMuted(context),
        iconBg: dark ? Tw.gray800 : Tw.gray100,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            count == 1 ? '1 tracking ID is configured'.tr : count > 0 ? '{count} tracking IDs are configured'.trf({'count': count}) : 'No tracking configured'.tr,
            style: twText(12, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray700),
          ),
          const SizedBox(height: 2),
          Text(
            'Tracking and verification tags are added by the server from the Analytics, Pixels and Verification '
            "tabs — they never appear in the box above, and editing it can't overwrite them.".tr,
            style: twText(12, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 19.5),
          ),
        ]),
      ),
      const SizedBox(height: 24),
      _optimize(dark),
    ];
  }

  /// The endpoint reads the live page, so it needs a published one.
  Widget _optimize(bool dark) {
    final b = widget.bindings;
    const purple = Color(0xFF9333EA);
    final blocked = 'Publish your site to optimize with AI.'.tr;
    final syncing = widget.seo.syncingAi;
    final busy = b.isOptimizing || syncing;
    return _card(
      dark,
      icon: LucideIcons.sparkles,
      iconSize: 16,
      iconColor: dark ? const Color(0xFFC084FC) : purple,
      iconBg: dark ? const Color(0x4D581C87) : const Color(0xFFFAF5FF),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Auto-optimize with AI'.tr,
            style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
        const SizedBox(height: 2),
        Text(
          b.canOptimize ? 'We read your live page, write the fields above and save them for you.'.tr : blocked,
          style: twText(12, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 19.5),
        ),
        const SizedBox(height: 12),
        SettingsButton(
          label: syncing ? 'Loading results…'.tr : (b.isOptimizing ? 'Optimizing…'.tr : 'Optimize with AI'.tr),
          icon: LucideIcons.sparkles,
          busy: busy,
          tooltip: b.canOptimize ? 'Optimize this page with AI'.tr : blocked,
          color: purple,
          hoverColor: const Color(0xFF7E22CE),
          disabledOpacity: .4,
          onTap: !b.canOptimize || busy ? null : b.onOptimizeWithAi,
        ),
      ]),
    );
  }

  Widget _card(
    bool dark, {
    required IconData icon,
    required double iconSize,
    required Color iconColor,
    required Color iconBg,
    required Widget child,
  }) =>
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: dark ? Tw.gray900.withValues(alpha: .4) : Tw.gray50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: dark ? Tw.gray800 : Tw.gray200),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
            child: Icon(icon, size: iconSize, color: iconColor),
          ),
          const SizedBox(width: 12),
          Expanded(child: child),
        ]),
      );

  // ── Favicon ───────────────────────────────────────────────────────────────

  List<Widget> _favicon(BuildContext context) {
    final dark = context.isDark;
    final seo = widget.seo;
    final url = seo.faviconUrl;
    final empty = Icon(LucideIcons.globe, size: 24, color: dark ? Tw.gray600 : Tw.gray300);
    final message = seo.faviconMessage;
    return [
      SettingsGroupTitle('Site favicon'.tr,
          hint: 'The small icon shown in browser tabs, bookmarks and search results. Applies to every page.'.tr),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: dark ? Tw.gray800 : Tw.gray200),
        ),
        child: Row(children: [
          Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: dark ? Tw.gray800 : Tw.gray50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
            ),
            child: url.isEmpty
                ? empty
                : Image.network(url,
                    width: 40,
                    height: 40,
                    fit: BoxFit.contain,
                    semanticLabel: 'Current favicon'.tr,
                    errorBuilder: (_, _, _) => empty),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(url.isEmpty ? 'No favicon yet'.tr : 'Favicon set'.tr,
                  style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray200 : Tw.gray800)),
              const SizedBox(height: 2),
              Text(url.isEmpty ? 'Square PNG or ICO, 32×32 or larger works best.'.tr : url,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: twText(12, color: settingsMuted(context))),
              const SizedBox(height: 10),
              SettingsButton(
                label: 'Choose from gallery'.tr,
                icon: LucideIcons.images,
                weight: FontWeight.w500,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                foreground: dark ? Tw.gray200 : Tw.gray700,
                border: dark ? Tw.gray700 : Tw.gray200,
                hoverColor: dark ? Tw.gray800 : Tw.gray50,
                onTap: seo.uploadingFavicon ? null : () => unawaited(_pickFavicon()),
              ),
            ]),
          ),
        ]),
      ),
      if (message != null) ...[
        const SizedBox(height: 16),
        Text(message.text,
            style: twText(12,
                lineHeight: 19.5,
                color: message.error
                    ? (dark ? Tw.red400 : Tw.red500)
                    : (dark ? settingsGreen.dark : settingsGreen.light))),
      ],
      const SizedBox(height: 16),
      Text("The favicon saves as soon as you pick it — it doesn't wait for a Save button.".tr,
          style: twText(12, color: settingsMuted(context), lineHeight: 19.5)),
    ];
  }

  // ── Analytics, Pixels, Verification ───────────────────────────────────────

  List<Widget> _tracking() {
    final tracking = widget.tracking;
    if (tracking.loading) return [SettingsLoading('Loading your tracking settings…'.tr)];
    if (tracking.loadError.isNotEmpty) return [SettingsCallout.error(tracking.loadError)];
    final errors = tracking.errors;
    return [
      ...switch (_tab) {
        'analytics' => [
            SettingsCallout.info(
                'If you use Google Tag Manager, you usually only need the GTM container ID — manage GA4 and every '
                'pixel from inside GTM instead of filling in each field separately.'.tr),
            SettingsGroupTitle('Analytics'.tr,
                hint: 'Saved for the whole site. We hand these to the server, which adds the tags to every published page.'.tr),
          ],
        'pixels' => [
            SettingsGroupTitle('Ad platform pixels'.tr,
                hint: 'For conversion tracking and retargeting. Applied to every page.'.tr),
          ],
        _ => [
            SettingsCallout.info(
                'These prove you own the site so search engines and Meta will unlock their tools for it. Paste the '
                'token or the whole <meta> tag — we pull the token out either way.'.tr),
            SettingsGroupTitle('Ownership verification'.tr, hint: 'Applied to every page on your site.'.tr),
          ],
      },
      for (final key in trackingGroups[_tab]!)
        SettingsTextField(
          key: ValueKey('tracking-$key'),
          label: trackingFields[key]!.label.tr,
          value: tracking.values[key]!,
          onChanged: (v) => tracking.updateField(key, v),
          onBlur: () => tracking.normalizeField(key),
          placeholder: trackingFields[key]!.placeholder,
          help: trackingFields[key]!.help.tr,
          error: errors[key],
          mono: true,
        ),
    ];
  }
}
