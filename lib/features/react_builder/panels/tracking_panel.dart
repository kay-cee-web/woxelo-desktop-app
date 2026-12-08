import 'package:flutter/material.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart' show showToast;
import '../../projects/widgets/react_project_card.dart' show Tw, twText;
import '../builder_chrome.dart';
import 'panel_shared.dart';

/// react-site/ReactSitePanels.jsx TRACKING_GROUPS.
const trackingGroups = <({String title, List<({String key, String label, String? placeholder})> fields})>[
  (
    title: /*tr*/ 'Analytics',
    fields: [
      (key: 'ga4_measurement_id', label: 'Google Analytics 4', placeholder: 'G-XXXXXXXXXX'),
      (key: 'gtm_container_id', label: 'Google Tag Manager', placeholder: 'GTM-XXXXXXX'),
      (key: 'hotjar_id', label: /*tr*/ 'Hotjar site ID', placeholder: null),
      (key: 'ms_clarity_id', label: 'Microsoft Clarity', placeholder: null),
    ],
  ),
  (
    title: /*tr*/ 'Ads and pixels',
    fields: [
      (key: 'meta_pixel_id', label: 'Meta Pixel', placeholder: null),
      (key: 'google_ads_conversion_id', label: /*tr*/ 'Google Ads conversion ID', placeholder: 'AW-XXXXXXXXX'),
      (key: 'google_ads_conversion_label', label: /*tr*/ 'Google Ads conversion label', placeholder: null),
      (key: 'tiktok_pixel_id', label: 'TikTok Pixel', placeholder: null),
      (key: 'linkedin_insight_tag', label: 'LinkedIn Insight Tag', placeholder: null),
      (key: 'pinterest_tag_id', label: 'Pinterest Tag', placeholder: null),
    ],
  ),
  (
    title: /*tr*/ 'Site verification',
    fields: [
      (key: 'google_site_verification', label: 'Google Search Console', placeholder: null),
      (key: 'bing_webmaster_verification', label: 'Bing Webmaster Tools', placeholder: null),
      (key: 'facebook_domain_verification', label: /*tr*/ 'Facebook domain verification', placeholder: null),
    ],
  ),
];

/// react-site/ReactSitePanels.jsx ReactSiteTrackingPanel (TrackingForm): the
/// analytics, pixel and verification codes. Saving rebuilds the project, so
/// it waits while the AI is working on it.
class ReactTrackingPanel extends StatefulWidget {
  const ReactTrackingPanel({super.key, required this.panel, this.noun});

  final BuilderPanelContext panel;

  /// What is rebuilt: 'website', 'app', 'funnel'. Defaults to the product's.
  final String? noun;

  @override
  State<ReactTrackingPanel> createState() => _ReactTrackingPanelState();
}

class _ReactTrackingPanelState extends State<ReactTrackingPanel> {
  Map<String, TextEditingController>? _form;
  Map<String, List<String>> _errors = {};
  bool _saving = false;

  static Iterable<String> get _keys => trackingGroups.expand((g) => g.fields).map((f) => f.key);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final panel = widget.panel;
    Map<String, dynamic> data;
    try {
      data = await panel.api.tracking(panel.slug);
    } catch (e) {
      data = {};
      if (mounted) panel.notify(panelErrorMessage(e, 'Could not load the tracking codes.'.tr));
    }
    if (!mounted) return;
    setState(() => _form = {
      for (final key in _keys) key: TextEditingController(text: data[key] == null ? '' : '${data[key]}'),
    });
  }

  @override
  void dispose() {
    for (final c in _form?.values ?? const <TextEditingController>[]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    final form = _form;
    if (form == null || _saving || widget.panel.busy) return;
    final panel = widget.panel;
    setState(() {
      _saving = true;
      _errors = {};
    });
    try {
      // The backend expects null, not an empty string, for a field left blank.
      final fields = {
        for (final key in _keys) key: form[key]!.text.trim().isEmpty ? null : form[key]!.text.trim(),
      };
      final result = await panel.api.saveTracking(panel.slug, fields);
      if (mounted && (result.message ?? '').isNotEmpty) showToast(context, result.message!);
      panel.onSaved(result.site);
      panel.close();
    } catch (e) {
      if (mounted) setState(() => _errors = panelFieldErrors(e));
      panel.notify(panelErrorMessage(e, 'Could not save the tracking codes.'.tr));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final form = _form;
    if (form == null) return const PanelBody(child: PanelSpinner());
    final dark = context.isDark;
    final noun = widget.noun ?? widget.panel.noun;
    return PanelBody(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          switch (noun) {
            'website' => 'Saving rebuilds the website. Publish to put the changes live. Leave a field empty to turn it off.'.tr,
            'app' => 'Saving rebuilds the app. Publish to put the changes live. Leave a field empty to turn it off.'.tr,
            'funnel' => 'Saving rebuilds the funnel. Publish to put the changes live. Leave a field empty to turn it off.'.tr,
            _ => 'Saving rebuilds the {noun}. Publish to put the changes live. Leave a field empty to turn it off.'.trf({'noun': noun}),
          },
          style: twText(12, color: dark ? Tw.gray400 : Tw.gray500),
        ),
        for (final group in trackingGroups) ...[
          const SizedBox(height: 24),
          Text(group.title.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
          for (final f in group.fields) ...[
            const SizedBox(height: 12),
            Text(f.label.tr, style: twText(12, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700)),
            const SizedBox(height: 4),
            TextField(
              key: ValueKey('tracking-${f.key}'),
              controller: form[f.key],
              enableSuggestions: false,
              autocorrect: false,
              style: panelFieldText(context),
              decoration: panelFieldDecoration(context, hint: f.placeholder, error: _errors[f.key] != null),
              onSubmitted: (_) => _submit(),
            ),
            PanelFieldError(_errors[f.key]),
          ],
        ],
        const SizedBox(height: 24),
        // `busy` changes while the drawer is open: follow the session.
        ListenableBuilder(
          listenable: widget.panel.session,
          builder: (context, _) {
            final busy = widget.panel.busy;
            return PanelSubmitButton(
              label: 'Save tracking'.tr,
              saving: _saving,
              tooltip: busy ? 'Wait for the current build to finish'.tr : null,
              onTap: _saving || busy ? null : _submit,
            );
          },
        ),
      ]),
    );
  }
}
