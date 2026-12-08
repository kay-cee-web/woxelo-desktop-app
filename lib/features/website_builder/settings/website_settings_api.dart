import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../legal_builder/legal_builder_api.dart' show LegalVersion, parseLegalVersions;

/// The website builder's Site Settings requests and field rules, ported from
/// weviy/src/app/(components)/builder-settings/:
///
///   websiteSettingsRequest.js  the per-page SEO columns (read)
///   pageSeoRequest.js          one page's SEO columns (write)
///   headerIncludes.js          stripping the old generated analytics block
///   trackingFields.js, trackingRequest.js   the site-wide tracking IDs
///   websiteUrlRequest.js       the site address
///   customDomainRequest.js     custom domains
///   versionsRequest.js         version history
///   ../builder-favicon/uploadFaviconRequest.js   the favicon

String _raw(Object? v) => v == null ? '' : '$v';
String _trim(Object? v) => _raw(v).trim();
Map _map(Object? v) => v is Map ? v : const {};

/// JavaScript's truthiness for an id.
bool hasId(Object? id) => id != null && id != 0 && id != false && '$id'.isNotEmpty;

/// The words of whatever a request threw.
String settingsErrorText(Object error, String fallback) {
  final message = switch (error) {
    ApiException e => e.message,
    StateError e => e.message,
    _ => '',
  };
  return message.isEmpty ? fallback : message;
}

// ── Pages ───────────────────────────────────────────────────────────────────

/// The columns the per-page SEO route owns: what a save compares and sends.
const seoKeys = ['meta_title', 'meta_description', 'meta_keyword', 'header_includes'];

/// websiteSettingsRequest.js toSeoPage. The identifiers are never shown: the
/// save route takes one of them in its URL.
@immutable
class SeoPage {
  const SeoPage({required this.id, required this.dataCategory, required this.pagename, required this.columns});

  factory SeoPage.fromJson(Map page, int index) => SeoPage(
        id: _raw(page['id'] ?? page['page_id']),
        dataCategory: _raw(page['data_category'] ?? page['dataCategory']),
        pagename: _raw(page['pagename'] ?? page['pageName'] ?? page['name'] ?? 'page-${index + 1}'),
        columns: {
          'meta_title': _raw(page['meta_title']),
          'meta_description': _raw(page['meta_description']),
          'meta_keyword': _raw(page['meta_keyword'] ?? page['meta_keywords']),
          'header_includes': stripAnalyticsBlock(_raw(page['header_includes'])),
        },
      );

  final String id;
  final String dataCategory;
  final String pagename;

  /// Keyed by [seoKeys].
  final Map<String, String> columns;

  String operator [](String key) => columns[key] ?? '';

  SeoPage withColumns(Map<String, String> changes) =>
      SeoPage(id: id, dataCategory: dataCategory, pagename: pagename, columns: {...columns, ...changes});

  bool sameColumns(SeoPage other) => seoKeys.every((k) => this[k] == other[k]);
}

const _blockStart = '<!-- woxelo:analytics:start -->';
const _blockEnd = '<!-- woxelo:analytics:end -->';

/// headerIncludes.js parseHeaderIncludes (its `custom`).
///
/// Sites saved under the old scheme carry generated tracking tags inside
/// `header_includes`. The server emits those tags itself now, so the block is
/// taken out on load (it would double them up, and show our markup in the
/// person's own box). Whatever they wrote around it is never touched.
String stripAnalyticsBlock(String source) {
  final start = source.indexOf(_blockStart);
  final end = source.indexOf(_blockEnd);
  if (start == -1 || end == -1 || end < start) return source.trim();
  return (source.substring(0, start) + source.substring(end + _blockEnd.length)).trim();
}

// ── trackingFields.js ───────────────────────────────────────────────────────

/// Every field the endpoint accepts, in the order the API lists them.
const trackingKeys = [
  'gtm_container_id',
  'ga4_measurement_id',
  'meta_pixel_id',
  'google_ads_conversion_id',
  'google_ads_conversion_label',
  'tiktok_pixel_id',
  'linkedin_insight_tag',
  'pinterest_tag_id',
  'google_site_verification',
  'bing_webmaster_verification',
  'facebook_domain_verification',
  'hotjar_id',
  'ms_clarity_id',
];

Map<String, String> emptyTracking() => {for (final key in trackingKeys) key: ''};

class TrackingField {
  const TrackingField({
    required this.label,
    required this.placeholder,
    required this.help,
    required this.pattern,
    required this.normalize,
  });

  final String label;
  final String placeholder;
  final String help;

  /// Gates the "doesn't look right" hint; empty is always valid.
  final RegExp pattern;

  /// Applied on blur and on save, to fix the shapes people actually paste.
  final String Function(String value) normalize;
}

String _upper(String v) => v.trim().toUpperCase();
String _plain(String v) => v.trim();

/// Verification tokens are often pasted as the whole meta tag.
String _contentOfMetaTag(String v) {
  final match = RegExp('content\\s*=\\s*["\']([^"\']+)["\']', caseSensitive: false).firstMatch(v);
  return (match?.group(1) ?? v).trim();
}

final trackingFields = <String, TrackingField>{
  'gtm_container_id': TrackingField(
    label: /*tr*/ 'Google Tag Manager Container ID',
    placeholder: 'GTM-XXXXXXX',
    help: /*tr*/ 'Manage every tag from one container instead of filling in each field here.',
    pattern: RegExp(r'^GTM-[A-Z0-9]{4,20}$'),
    normalize: _upper,
  ),
  'ga4_measurement_id': TrackingField(
    label: /*tr*/ 'Google Analytics 4 Measurement ID',
    placeholder: 'G-XXXXXXXXXX',
    help: /*tr*/ 'Found in Google Analytics under Admin → Data streams.',
    pattern: RegExp(r'^G-[A-Z0-9]{4,20}$'),
    normalize: _upper,
  ),
  'meta_pixel_id': TrackingField(
    label: /*tr*/ 'Meta Pixel ID',
    placeholder: '1234567890123456',
    help: /*tr*/ 'Facebook and Instagram ads. Numeric ID from Meta Events Manager.',
    pattern: RegExp(r'^[0-9]{6,20}$'),
    normalize: _plain,
  ),
  'google_ads_conversion_id': TrackingField(
    label: /*tr*/ 'Google Ads Conversion ID',
    placeholder: 'AW-123456789',
    help: /*tr*/ 'Paste the AW- ID, or just the digits and we will add the prefix.',
    pattern: RegExp(r'^AW-[0-9]{6,20}$'),
    normalize: (v) {
      final t = _upper(v);
      return RegExp(r'^[0-9]{6,20}$').hasMatch(t) ? 'AW-$t' : t;
    },
  ),
  'google_ads_conversion_label': TrackingField(
    label: /*tr*/ 'Google Ads Conversion Label',
    placeholder: 'AbC-D_efGh12',
    help: /*tr*/ 'Pairs with the conversion ID above.',
    pattern: RegExp(r'^[A-Za-z0-9_-]{3,40}$'),
    normalize: _plain,
  ),
  'tiktok_pixel_id': TrackingField(
    label: /*tr*/ 'TikTok Pixel ID',
    placeholder: 'CXXXXXXXXXXXXXXXXXXX',
    help: /*tr*/ 'From TikTok Ads Manager → Assets → Events.',
    pattern: RegExp(r'^[A-Z0-9]{10,30}$'),
    normalize: _upper,
  ),
  'linkedin_insight_tag': TrackingField(
    label: /*tr*/ 'LinkedIn Insight Tag (Partner ID)',
    placeholder: '1234567',
    help: /*tr*/ 'The Insight Tag partner ID, for B2B campaign tracking.',
    pattern: RegExp(r'^[0-9]{4,12}$'),
    normalize: _plain,
  ),
  'pinterest_tag_id': TrackingField(
    label: /*tr*/ 'Pinterest Tag ID',
    placeholder: '2612345678901',
    help: /*tr*/ 'For e-commerce and DTC campaigns.',
    pattern: RegExp(r'^[0-9]{10,20}$'),
    normalize: _plain,
  ),
  'google_site_verification': TrackingField(
    label: 'Google Search Console',
    placeholder: 'wXyZ1234_abcDEF...',
    help: /*tr*/ 'Paste the token, or the whole <meta> tag — we will pull the token out.',
    pattern: RegExp(r'^[A-Za-z0-9_-]{20,100}$'),
    normalize: _contentOfMetaTag,
  ),
  'bing_webmaster_verification': TrackingField(
    label: 'Bing Webmaster Tools',
    placeholder: '1A2B3C4D5E6F...',
    help: /*tr*/ 'The msvalidate.01 value from Bing Webmaster Tools.',
    pattern: RegExp(r'^[A-Za-z0-9_-]{16,100}$'),
    normalize: _contentOfMetaTag,
  ),
  'facebook_domain_verification': TrackingField(
    label: /*tr*/ 'Meta Domain Verification',
    placeholder: 'abc123def456...',
    help: /*tr*/ 'From Meta Business Manager → Brand Safety → Domains.',
    pattern: RegExp(r'^[A-Za-z0-9_-]{16,100}$'),
    normalize: _contentOfMetaTag,
  ),
  'hotjar_id': TrackingField(
    label: /*tr*/ 'Hotjar Site ID',
    placeholder: '3456789',
    help: /*tr*/ 'Heatmaps and session recordings. Numeric site ID from Hotjar.',
    pattern: RegExp(r'^[0-9]{5,12}$'),
    normalize: _plain,
  ),
  'ms_clarity_id': TrackingField(
    label: /*tr*/ 'Microsoft Clarity ID',
    placeholder: 'abcdefghij',
    help: /*tr*/ 'Free heatmaps and recordings from Microsoft Clarity.',
    pattern: RegExp(r'^[a-z0-9]{6,20}$', caseSensitive: false),
    normalize: (v) => v.trim().toLowerCase(),
  ),
};

/// Which fields belong to which SEO tab, in display order.
const trackingGroups = {
  'analytics': ['ga4_measurement_id', 'gtm_container_id', 'hotjar_id', 'ms_clarity_id'],
  'pixels': [
    'meta_pixel_id',
    'google_ads_conversion_id',
    'google_ads_conversion_label',
    'tiktok_pixel_id',
    'linkedin_insight_tag',
    'pinterest_tag_id',
  ],
  'verification': ['google_site_verification', 'bing_webmaster_verification', 'facebook_domain_verification'],
};

String normalizeTracking(String key, String value) {
  final raw = value.trim();
  return raw.isEmpty ? '' : trackingFields[key]!.normalize(raw);
}

/// Empty means "not configured" and is always valid.
bool isValidTrackingValue(String key, String value) =>
    value.trim().isEmpty || trackingFields[key]!.pattern.hasMatch(normalizeTracking(key, value));

/// trackingRequest.js findTrackingContainer: the first plausible container
/// that holds at least one known key.
Map _findTracking(Object? result) {
  final r = _map(result);
  final data = r['data'] is Map ? r['data'] as Map : r;
  for (final c in [
    r['tracking'],
    data['tracking'],
    _map(data['website'])['tracking'],
    _map(data['item'])['tracking'],
    data['website'],
    data['item'],
    data,
    r,
  ]) {
    if (c is Map && trackingKeys.any(c.containsKey)) return c;
  }
  return const {};
}

// ── websiteUrlRequest.js ────────────────────────────────────────────────────

/// The host every site sits under. The API stores only the name in front.
const siteDomain = 'woxelosites.com';

/// Whatever was typed, reduced to one hostname label; people paste full URLs.
String toUrlName(String value) => value
    .trim()
    .toLowerCase()
    .replaceFirst(RegExp(r'^https?://'), '')
    .split('/')
    .first
    .split('.')
    .first
    .replaceAll(RegExp(r'[^a-z0-9-]'), '-')
    .replaceAll(RegExp(r'-{2,}'), '-')
    .replaceAll(RegExp(r'^-+|-+$'), '');

/// The problem with a site address, or '' when it is usable.
String validateUrlName(String value) {
  final name = toUrlName(value);
  if (name.isEmpty) return 'Enter a name for your site address.'.tr;
  if (name.length < 3) return 'Use at least 3 characters.'.tr;
  if (name.length > 63) return 'Use 63 characters or fewer.'.tr;
  if (!RegExp(r'^[a-z0-9](?:[a-z0-9-]{1,61}[a-z0-9])?$').hasMatch(name)) {
    return 'Use letters, numbers and hyphens only, starting and ending with a letter or number.'.tr;
  }
  return '';
}

/// "noxora" → "https://noxora.woxelosites.com"; '' without a usable name.
String buildSiteUrl(String name) {
  final label = toUrlName(name);
  return label.isEmpty ? '' : 'https://$label.$siteDomain';
}

// ── customDomainRequest.js ──────────────────────────────────────────────────

const woxeloNameservers = ['ns1.woxelosites.com', 'ns2.woxelosites.com'];

String normalizeDomain(String raw) => raw
    .trim()
    .replaceFirst(RegExp(r'^https?://', caseSensitive: false), '')
    .replaceFirst(RegExp(r'^www\.', caseSensitive: false), '')
    .split('/')
    .first
    .toLowerCase();

/// The problem with this domain, or '' when it is usable.
String validateDomain(String raw) {
  final domain = normalizeDomain(raw);
  if (domain.isEmpty) return 'Enter the domain you want to connect.'.tr;
  if (domain.length > 253) return 'That domain is too long.'.tr;
  if (!RegExp(r'^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$').hasMatch(domain)) {
    return 'Enter a domain like techie.com — without www or https://.'.tr;
  }
  return '';
}

String _firstValidationError(Object? errors) {
  if (errors is! Map || errors.isEmpty) return '';
  final first = errors.values.first;
  return first is List ? (first.isEmpty ? '' : '${first.first}') : _raw(first);
}

// ── Requests ────────────────────────────────────────────────────────────────

/// Every method throws an [ApiException] or a [StateError] with readable
/// words; see [settingsErrorText].
class WebsiteSettingsApi {
  WebsiteSettingsApi(this._client);

  final ApiClient _client;

  /// What the page SEO route took last time, for this session only: a deploy
  /// can change the answer (pageSeoRequest.js `learned`).
  String? _seoMethod;
  String? _seoKey;

  static String _path(List<Object> segments) => '/${segments.map((s) => Uri.encodeComponent('$s')).join('/')}';

  /// builderRequest: a failure without words of its own reads
  /// `<fallback> (<status>)`.
  Future<dynamic> _send(String method, String path, {Object? body, required String fallback}) async {
    try {
      switch (method) {
        case 'GET':
          return await _client.get(path, fallback: fallback);
        case 'POST':
          return await _client.post(path, body: body, fallback: fallback);
        default:
          // ApiClient has no PATCH.
          final response = await _client.dio.request<dynamic>(path, data: body, options: Options(method: method));
          final data = response.data;
          if (data is Map && data['status'] == false && data['message'] is String) {
            throw ApiException(data['message'] as String, statusCode: response.statusCode);
          }
          return data;
      }
    } on DioException catch (e) {
      throw _named(ApiException.fromDio(e, fallback: fallback), fallback);
    } on ApiException catch (e) {
      throw _named(e, fallback);
    }
  }

  static ApiException _named(ApiException e, String fallback) => e.statusCode == null || e.message != fallback
      ? e
      : ApiException('$fallback (${e.statusCode})', statusCode: e.statusCode, fieldErrors: e.fieldErrors, body: e.body);

  /// loadWebsiteSettings: GET /projects/website/{slug}.
  Future<({List<SeoPage> pages, String favicon})> loadSettings(String slug) async {
    final result = await _send('GET', _path(['projects', 'website', slug]), fallback: 'Failed to load site settings'.tr);
    final item = _map(_map(_map(result)['project'])['item']);
    final pages = item['pages'];
    return (
      pages: [
        if (pages is List)
          for (final (i, page) in pages.indexed) SeoPage.fromJson(_map(page), i),
      ],
      favicon: [item['favicon'], item['favicon_url'], item['faviconUrl']]
          .map(_raw)
          .firstWhere((v) => v.isNotEmpty, orElse: () => ''),
    );
  }

  /// savePageSeo: POST /websites/{slug}/pages/{page}/seo with one page's four
  /// columns, so a save touches only the page that changed. Returns the
  /// server's message.
  ///
  /// What goes in `{page}` was never confirmed, so this walks the identifiers
  /// and reads the failures: 404 means the next identifier; 405 means the URL
  /// is right and names the verb to use; a "must be of type Websitepage,
  /// string given" 500 reached the controller with the wrong identifier. Any
  /// other answer is about the request itself and ends the walk.
  Future<String> savePageSeo({required String slug, required SeoPage page}) async {
    final fallback = 'Failed to save page SEO'.tr;
    // `meta_keywords`: the read says `meta_keyword`, the write wants the plural.
    final body = {
      'meta_title': page['meta_title'],
      'meta_description': page['meta_description'],
      'meta_keywords': page['meta_keyword'],
      'header_includes': page['header_includes'],
    };
    final ids = {'id': page.id, 'data_category': page.dataCategory, 'pagename': page.pagename};
    final keys = {_seoKey ?? 'id', ...ids.keys}.where((k) => ids[k]!.isNotEmpty);
    if (page.pagename.isEmpty) throw StateError('That page has no name to save against'.tr);

    ApiException? best;
    int rank(ApiException e) => switch (e.statusCode) { 405 => 3, 422 => 2, 404 => 0, _ => 1 };
    ApiException shown(ApiException e) => e.statusCode == null || e.message.endsWith('(${e.statusCode})')
        ? e
        : ApiException('${e.message} (${e.statusCode})', statusCode: e.statusCode, body: e.body);

    for (final key in keys) {
      final verbs = [_seoMethod ?? 'POST'];
      for (var i = 0; i < verbs.length; i++) {
        try {
          final result =
              await _send(verbs[i], _path(['websites', slug, 'pages', ids[key]!, 'seo']), body: body, fallback: fallback);
          _seoMethod = verbs[i];
          _seoKey = key;
          final message = _raw(_map(result)['message']);
          return message.isEmpty ? 'SEO settings saved.'.tr : message;
        } on ApiException catch (e) {
          debugPrint('[pageSeo] ${verbs[i]} {$key} "${page.pagename}": ${e.statusCode} ${e.message}');
          if (best == null || rank(e) > rank(best)) best = e;
          if (e.statusCode == 405) {
            for (final verb in _supportedMethods(e.message)) {
              if (!verbs.contains(verb)) verbs.add(verb);
            }
            continue;
          }
          if (e.statusCode == 404 || _bindingMismatch.hasMatch(e.message)) break;
          throw shown(e);
        }
      }
    }
    throw best == null ? ApiException(fallback) : shown(best);
  }

  static final _bindingMismatch =
      RegExp(r'must be of type\s+[\w\\]*\\?\w+,\s+string given', caseSensitive: false);

  static List<String> _supportedMethods(String message) =>
      (RegExp(r'Supported methods:\s*([A-Z,\s]+)', caseSensitive: false).firstMatch(message)?.group(1) ?? '')
          .split(',')
          .map((m) => m.trim().toUpperCase())
          .where((m) => m.isNotEmpty && m != 'HEAD' && m != 'GET' && m != 'DELETE')
          .toList();

  /// loadTracking. The tracking route only takes PATCH, so the saved IDs are
  /// read out of POST /websites/builder-settings, which is a read. Only the
  /// keys we manage are kept, so nothing else is echoed back on a save.
  Future<Map<String, String>> loadTracking(String slug) async {
    final result = await _send('POST', '/websites/builder-settings',
        body: {'slug': slug}, fallback: 'Failed to load tracking settings'.tr);
    final raw = _findTracking(result);
    return {for (final key in trackingKeys) key: _trim(raw[key])};
  }

  /// saveTracking: PATCH /websites/{slug}/tracking with all 13 fields. Returns
  /// what is stored now (the server's echo first) and its message.
  Future<({Map<String, String> tracking, String message})> saveTracking(String slug, Map<String, String> values) async {
    final payload = {for (final key in trackingKeys) key: normalizeTracking(key, values[key] ?? '')};
    final result = await _send('PATCH', _path(['websites', slug, 'tracking']),
        body: payload, fallback: 'Failed to save tracking settings'.tr);
    final echoed = _findTracking(result);
    final message = _raw(_map(result)['message']);
    return (
      tracking: {for (final key in trackingKeys) key: echoed.containsKey(key) ? _trim(echoed[key]) : payload[key]!},
      message: message.isEmpty ? 'Tracking settings saved.'.tr : message,
    );
  }

  /// uploadFaviconRequest: POST /websites/upload-favicon takes the URL of an
  /// image already in the gallery, never a file.
  Future<({String url, String message})> saveFavicon(String slug, String url) async {
    if (url.trim().isEmpty) throw StateError('That image has no URL to use as a favicon.'.tr);
    final result = _map(await _send('POST', '/websites/upload-favicon',
        body: {'slug': slug, 'favicon': url.trim()}, fallback: 'Failed to upload favicon'.tr));
    final saved = [result['url'], result['image_url'], result['favicon'], result['image']]
        .map(_trim)
        .firstWhere((v) => v.isNotEmpty, orElse: () => url.trim());
    final message = _raw(result['message']);
    return (url: saved, message: message.isEmpty ? 'Favicon updated.'.tr : message);
  }

  /// updateWebsiteUrl: POST /websites/update-website-url. Returns the saved
  /// name segment ('' when the server answers with only a message).
  Future<({String name, String message})> updateAddress({required String slug, required String name}) async {
    final result = _map(await _send('POST', '/websites/update-website-url',
        body: {'temp_name': toUrlName(name), 'slug': slug}, fallback: 'Failed to update the site address'.tr));
    final message = _raw(result['message']);
    return (name: toUrlName(_raw(result['temp_name'])), message: message.isEmpty ? 'Site address updated.'.tr : message);
  }

  /// connectCustomDomain: POST /store-custom-domain. `website` is the website
  /// item's id. The endpoint can answer 200 with `success: false`.
  Future<({String domain, String message})> connectDomain({required Object websiteId, required String domain}) async {
    final fallback = 'Failed to connect domain'.tr;
    final clean = normalizeDomain(domain);
    final Map result;
    try {
      result = _map(await _client.post('/store-custom-domain',
          body: {'website': websiteId, 'custom_domain': clean}, fallback: fallback));
    } on ApiException catch (e) {
      final body = _map(e.body);
      final words = [_raw(body['message']), _firstValidationError(body['errors']), e.message, fallback];
      throw ApiException(words.firstWhere((w) => w.isNotEmpty), statusCode: e.statusCode, body: e.body);
    }
    if (result['success'] == false) {
      final words = [_firstValidationError(result['errors']), _raw(result['message']), fallback];
      throw ApiException(words.firstWhere((w) => w.isNotEmpty));
    }
    final message = _raw(result['message']);
    return (
      domain: clean,
      message: message.isEmpty ? 'Domain connected. DNS can take up to 48 hours to propagate.'.tr : message,
    );
  }

  /// loadProjectVersions: GET /projects-version-history/{projectId}/versions,
  /// newest first. The list is the whole project's.
  Future<List<LegalVersion>> loadVersions(Object projectId) async => parseLegalVersions(await _send(
        'GET',
        _path(['projects-version-history', projectId, 'versions']),
        fallback: 'Failed to load version history'.tr,
      ));

  /// restoreProjectVersion: the same version id sent for every saved page, one
  /// request at a time (these are writes against one project, and a dozen at
  /// once would race over the entries the rollback records).
  ///
  /// A version usually touches a page or two and the rest answer "nothing to
  /// restore", so it succeeds when any page did and fails only when all did.
  ///
  /// [pageType] is the route's own word for the project's kind, not always
  /// `project.type`: they match for websites, which is why the builder passes
  /// its `builderKind` through and nothing here checks it against a list.
  Future<String> restoreVersion({
    required Object? projectId,
    required String pageType,
    required List<Map<String, dynamic>> pages,
    required String versionId,
  }) async {
    final fallback = 'Failed to restore this version'.tr;
    final ids = restorablePageIds(pages);
    if (!hasId(projectId)) throw StateError('Missing project id'.tr);
    if (pageType.trim().isEmpty) throw StateError('Missing project type'.tr);
    if (versionId.isEmpty) throw StateError('Missing version id'.tr);
    if (ids.isEmpty) throw StateError('This site has no saved pages to restore yet.'.tr);

    var restored = 0;
    var message = '';
    var lastError = '';
    for (final id in ids) {
      try {
        final result = await _send(
          'POST',
          _path(['projects-version-history', projectId!, 'pages', pageType, id, 'versions', versionId, 'restore']),
          fallback: fallback,
        );
        restored++;
        if (message.isEmpty) message = _trim(_map(result)['message']);
      } on ApiException catch (e) {
        lastError = e.message;
        debugPrint('[versions] page $id not restored: ${e.message}');
      }
    }
    if (restored == 0) throw ApiException(lastError.isEmpty ? fallback : lastError);
    return message.isEmpty ? 'This version has been restored.'.tr : message;
  }
}

/// restorablePages: one entry per distinct server-side id. A page that never
/// reached the server has a `local-…` id and no history.
List<String> restorablePageIds(List<Map<String, dynamic>> pages) => {
      for (final page in pages)
        if (_trim(page['id']).isNotEmpty && !_trim(page['id']).startsWith('local-')) _trim(page['id']),
    }.toList();

final websiteSettingsApiProvider =
    Provider<WebsiteSettingsApi>((ref) => WebsiteSettingsApi(ref.watch(apiClientProvider)));
