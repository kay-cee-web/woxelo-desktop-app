import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/i18n/i18n.dart';
import 'website_settings_api.dart';

typedef SettingsNotify = void Function(String message, {bool error});

String get _noSlug => 'This site has no slug yet. Reload the project and try again.'.tr;

/// A notifier whose requests may still be running when the drawer closes.
abstract class _SettingsState extends ChangeNotifier {
  _SettingsState(this.api, this.slug, this.notify);

  final WebsiteSettingsApi api;
  final String slug;
  final SettingsNotify notify;
  bool closed = false;

  void changed() {
    if (!closed) notifyListeners();
  }

  @override
  void dispose() {
    closed = true;
    super.dispose();
  }
}

/// builder-settings/useWebsiteSettings.js: the pages' SEO columns (load, edit,
/// which pages changed, save) and the favicon.
///
/// It lives as long as the drawer is open, so edits survive switching
/// sections, and every opening reads the server again.
class WebsiteSeoState extends _SettingsState {
  WebsiteSeoState(super.api, super.slug, super.notify) {
    unawaited(_load());
  }

  List<SeoPage> pages = const [];

  /// The pages as last loaded or saved, by name.
  Map<String, SeoPage> _baseline = const {};
  String selectedPage = '';
  String faviconUrl = '';

  bool loading = true;
  bool saving = false;

  /// The refetch after an AI optimize, which keeps the Optimize button busy.
  bool syncingAi = false;
  String loadError = '';
  String saveError = '';

  bool uploadingFavicon = false;
  ({String text, bool error})? faviconMessage;

  SeoPage? get currentPage => pages.where((p) => p.pagename == selectedPage).firstOrNull;

  /// Only these are sent. A page missing from the baseline is new to us, and
  /// saves.
  List<SeoPage> get changedPages => [
        for (final page in pages)
          if (!(_baseline[page.pagename]?.sameColumns(page) ?? false)) page,
      ];

  bool get dirty => changedPages.isNotEmpty;

  Future<void> _load() async {
    if (slug.isEmpty) {
      loadError = _noSlug;
      loading = false;
      return;
    }
    try {
      final result = await api.loadSettings(slug);
      faviconUrl = result.favicon;
      _take(result.pages);
    } catch (e) {
      loadError = settingsErrorText(e, 'Could not load your site settings.'.tr);
    }
    loading = false;
    changed();
  }

  void _take(List<SeoPage> loaded) {
    pages = loaded;
    _baseline = {for (final p in loaded) p.pagename: p};
    if (!loaded.any((p) => p.pagename == selectedPage)) {
      selectedPage =
          (loaded.where((p) => p.pagename.toLowerCase() == 'index').firstOrNull ?? loaded.firstOrNull)?.pagename ?? '';
    }
  }

  /// applyAiResult: the optimizer writes the meta into the page rows itself
  /// and its answer carries none of it, so the rows are read again.
  ///
  /// The builder's callback doesn't say whether the AI run worked, and the web
  /// refetches only when it did. So a column the server still holds as we knew
  /// it keeps what the person typed; one the AI rewrote is replaced.
  Future<void> syncAfterOptimize() async {
    if (syncingAi || loading || slug.isEmpty) return;
    syncingAi = true;
    saveError = '';
    changed();
    try {
      final result = await api.loadSettings(slug);
      final edited = {for (final p in pages) p.pagename: p};
      final before = _baseline;
      loadError = '';
      faviconUrl = result.favicon;
      _take(result.pages);
      pages = [
        for (final p in result.pages)
          p.withColumns({
            for (final key in seoKeys)
              if (edited.containsKey(p.pagename) && before[p.pagename]?[key] == p[key]) key: edited[p.pagename]![key],
          }),
      ];
    } catch (e) {
      notify(settingsErrorText(e, 'Could not load your site settings.'.tr), error: true);
    }
    syncingAi = false;
    changed();
  }

  void selectPage(String pagename) {
    selectedPage = pagename;
    changed();
  }

  void updateField(String key, String value) {
    pages = [for (final p in pages) p.pagename == selectedPage ? p.withColumns({key: value}) : p];
    changed();
  }

  /// One request per changed page. If any fails the baseline stays, so Save
  /// stays live and a retry sends them all again: re-sending a saved page is
  /// harmless, while moving the baseline would make a failed one look saved.
  Future<void> save() async {
    final sent = changedPages;
    if (saving || slug.isEmpty || sent.isEmpty) return;
    final snapshot = pages;
    saving = true;
    saveError = '';
    changed();

    final results = await Future.wait([
      for (final page in sent)
        () async {
          try {
            return (ok: true, text: await api.savePageSeo(slug: slug, page: page));
          } catch (e) {
            return (ok: false, text: 'Couldn\'t save "{page}": {error}'.trf({'page': page.pagename, 'error': settingsErrorText(e, 'unknown error'.tr)}));
          }
        }(),
    ]);

    saving = false;
    final failed = results.where((r) => !r.ok);
    if (failed.isNotEmpty) {
      saveError = failed.map((r) => r.text).join(' ');
      notify(saveError, error: true);
    } else {
      _baseline = {for (final p in snapshot) p.pagename: p};
      notify(results.first.text);
    }
    changed();
  }

  /// useUploadFavicon.js handleGallerySelect. The outcome also stays beside
  /// the button: a toast goes away, and this endpoint's failures are worth
  /// leaving on screen.
  Future<void> setFavicon(String url) async {
    if (uploadingFavicon) return;
    uploadingFavicon = true;
    changed();
    try {
      final result = await api.saveFavicon(slug, url);
      faviconUrl = result.url;
      faviconMessage = (text: result.message, error: false);
    } catch (e) {
      faviconMessage = (text: settingsErrorText(e, 'Could not update the favicon.'.tr), error: true);
    }
    uploadingFavicon = false;
    notify(faviconMessage!.text, error: faviconMessage!.error);
    changed();
  }
}

/// builder-settings/useSiteTracking.js: the site-wide tracking IDs. Kept apart
/// from [WebsiteSeoState] because they have their own endpoint, so a save on
/// one tab can never touch the other's columns.
class SiteTrackingState extends _SettingsState {
  SiteTrackingState(super.api, super.slug, super.notify) {
    unawaited(_load());
  }

  Map<String, String> values = emptyTracking();
  Map<String, String> _baseline = emptyTracking();
  bool loading = true;
  bool saving = false;
  String loadError = '';
  String saveError = '';

  bool get dirty => !mapEquals(values, _baseline);

  /// Per-field format hints; empty when everything is usable.
  Map<String, String> get errors => {
        for (final key in trackingKeys)
          if (!isValidTrackingValue(key, values[key]!))
            key: "Doesn't look like a valid {field}.".trf({'field': trackingFields[key]!.label.tr}),
      };

  /// activeTrackingCount.
  int get activeCount => values.values.where((v) => v.trim().isNotEmpty).length;

  Future<void> _load() async {
    if (slug.isEmpty) {
      loadError = _noSlug;
      loading = false;
      return;
    }
    try {
      values = await api.loadTracking(slug);
      _baseline = values;
    } catch (e) {
      loadError = settingsErrorText(e, 'Could not load your tracking settings.'.tr);
    }
    loading = false;
    changed();
  }

  void updateField(String key, String value) {
    values = {...values, key: value};
    changed();
  }

  /// On blur, so the field shows exactly what will be sent.
  void normalizeField(String key) {
    final normalized = normalizeTracking(key, values[key]!);
    if (normalized.isEmpty || normalized == values[key]) return;
    updateField(key, normalized);
  }

  /// The request replaces all 13 IDs, so it never goes out unless the stored
  /// ones were read first: after a failed load the form is blank, and saving
  /// it would wipe them.
  Future<void> save() async {
    if (saving || loading || loadError.isNotEmpty || slug.isEmpty) return;
    if (errors.isNotEmpty) {
      saveError = 'Fix the highlighted tracking IDs before saving.'.tr;
      changed();
      return;
    }
    final sent = values;
    saving = true;
    saveError = '';
    changed();
    try {
      final result = await api.saveTracking(slug, sent);
      _baseline = result.tracking;
      // What was typed while it was saving stays, and stays unsaved.
      values = {for (final key in trackingKeys) key: values[key] == sent[key] ? result.tracking[key]! : values[key]!};
      notify(result.message);
    } catch (e) {
      saveError = settingsErrorText(e, 'Could not save your tracking settings.'.tr);
      notify(saveError, error: true);
    }
    saving = false;
    changed();
  }
}
