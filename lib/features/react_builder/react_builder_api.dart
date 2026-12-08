import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/i18n/i18n.dart';
import '../../core/network/api_exception.dart';

/// react-site/reactSiteApi.js (createBuilderApi), reactAppApi.js and
/// reactFunnelApi.js: the React builders' requests.
///
/// `/react-sites` (websites), `/react-apps` (mobile apps) and `/react-funnels`
/// answer the same way on the routes they share; funnels call the record
/// `funnel`. Generation and chat run in the background: the request returns
/// at once with `status` queued → generating → building, and the record must
/// be polled until it is `ready` or `failed`.

const _busyStatuses = {'queued', 'generating', 'building'};

/// One React project as the builder polls it. The raw map is kept so panels
/// can read fields this class does not name.
class ReactSite {
  const ReactSite(this.raw);

  final Map<String, dynamic> raw;

  static ReactSite? from(Object? json) => json is Map ? ReactSite(Map<String, dynamic>.from(json)) : null;

  String _s(String key) => raw[key] == null ? '' : '${raw[key]}';

  String get slug => _s('slug');
  String get name => _s('name');
  String get status => _s('status');
  String get previewUrl => _s('preview_url');
  String get liveUrl => _s('live_url');
  String get address => _s('address');
  String get buildError => _s('build_error');
  String get updatedAt => _s('updated_at');
  String get description => _s('description');
  Object? get projectId => raw['project_id'];
  bool get published => raw['published'] == true || raw['published'] == 1;
  bool get unpublishedChanges => raw['unpublished_changes'] == true || raw['unpublished_changes'] == 1;
  bool get isTemplate => raw['is_template'] == true || raw['is_template'] == 1;

  /// isReactSiteBusy.
  bool get isBusy => _busyStatuses.contains(status);

  /// isReactSiteBuilding: a real build, not the AI only replying.
  bool get isBuilding => isBusy && (status == 'building' || progress.length > 1);

  /// The backend's own progress lines for the current job, oldest first.
  List<String> get progress {
    final list = raw['progress'];
    if (list is! List) return const [];
    return [
      for (final step in list)
        if (step is Map) '${step['message'] ?? ''}' else '$step',
    ];
  }

  /// The address the published project lives at.
  String get liveAddress => liveUrl.isNotEmpty ? liveUrl : (published && address.isNotEmpty ? 'https://$address' : '');

  ReactSite copyWith(Map<String, dynamic> changes) => ReactSite({...raw, ...changes});
}

/// One message of a builder's thread (`chats`), oldest first once loaded.
class ReactChat {
  const ReactChat({required this.id, required this.role, required this.message});

  factory ReactChat.fromJson(Map json) =>
      ReactChat(id: '${json['id'] ?? ''}', role: '${json['role'] ?? 'ai'}', message: '${json['message'] ?? ''}');

  final String id;
  final String role;
  final String message;

  bool get isUser => role == 'user';
}

/// A source file from GET /files.
class ReactFile {
  const ReactFile({required this.path, required this.content, this.readonly = false});

  factory ReactFile.fromJson(Map json) => ReactFile(
    path: '${json['path'] ?? ''}',
    content: '${json['content'] ?? ''}',
    readonly: json['readonly'] == true,
  );

  final String path;
  final String content;
  final bool readonly;
}

/// One line of GET /console.
class BuildLogLine {
  const BuildLogLine({required this.n, required this.kind, required this.line, this.t});

  factory BuildLogLine.fromJson(Map json) => BuildLogLine(
    n: (json['n'] as num?)?.toInt() ?? 0,
    t: json['t'] as num?,
    kind: '${json['s'] ?? 'out'}',
    line: '${json['line'] ?? ''}',
  );

  final int n;
  final num? t;

  /// info, cmd, out, ok, err…
  final String kind;
  final String line;
}

class BuildLog {
  const BuildLog({required this.projectStatus, required this.projectBusy, required this.lines, required this.last});

  final String projectStatus;
  final bool projectBusy;
  final List<BuildLogLine> lines;
  final int last;
}

class PackageInfo {
  const PackageInfo(this.name, this.version);

  factory PackageInfo.fromJson(Map json) => PackageInfo('${json['name'] ?? ''}', '${json['version'] ?? ''}');

  final String name;
  final String version;
}

class PackageList {
  const PackageList({required this.packages, required this.core, required this.max});

  final List<PackageInfo> packages;
  final List<PackageInfo> core;
  final int max;
}

class PackageResult {
  const PackageResult({required this.changed, this.site, this.lines = const [], this.message});

  final bool changed;
  final ReactSite? site;
  final List<String> lines;
  final String? message;
}

/// A page of a paginated list (submissions, customers, orders).
class ReactPage {
  const ReactPage({required this.items, required this.currentPage, required this.lastPage, required this.total});

  factory ReactPage.from(Object? result, int page) {
    final map = result is Map ? result : const {};
    final data = map['data'];
    return ReactPage(
      items: data is List ? [for (final e in data) if (e is Map) Map<String, dynamic>.from(e)] : const [],
      currentPage: (map['current_page'] as num?)?.toInt() ?? page,
      lastPage: (map['last_page'] as num?)?.toInt() ?? 1,
      total: (map['total'] as num?)?.toInt() ?? 0,
    );
  }

  final List<Map<String, dynamic>> items;
  final int currentPage;
  final int lastPage;
  final int total;
}

/// A whole answer with the record pulled out as [site] (withSite).
class ReactReply {
  const ReactReply(this.data, this.site);

  final Map<String, dynamic> data;
  final ReactSite? site;

  String? get message => data['message'] is String ? data['message'] as String : null;

  /// A file save answers `build_in`: the seconds until its build starts.
  bool get hasBuildIn => data.containsKey('build_in');
  num? get buildIn => data['build_in'] as num?;
}

/// Which builder: the API root, the record's key, and how the UI names it.
enum ReactProduct {
  site('/react-sites', 'site', 'sites', 'website', '/react-site-builder'),
  app('/react-apps', 'site', 'sites', 'app', '/react-app-builder'),
  funnel('/react-funnels', 'funnel', 'funnels', 'funnel', '/react-funnel-builder');

  const ReactProduct(this.root, this.one, this.many, this.noun, this.builderPath);

  final String root;
  final String one;
  final String many;
  final String noun;
  final String builderPath;

  /// The sentence written for this product. Each is whole, so it translates on
  /// its own instead of a translated noun put into an English frame.
  String pick({required String site, required String app, required String funnel}) => switch (this) {
    ReactProduct.site => site,
    ReactProduct.app => app,
    ReactProduct.funnel => funnel,
  };
}

/// createBuilderApi(root, keys) plus the app and funnel extras.
class ReactBuilderApi {
  ReactBuilderApi(this._client, this.product);

  final ApiClient _client;
  final ReactProduct product;

  Dio get _dio => _client.dio;

  String path(String slug, [String rest = '']) => '${product.root}/${Uri.encodeComponent(slug)}$rest';

  ReactSite? recordFrom(Object? data) => data is Map ? ReactSite.from(data[product.one]) : null;

  ReactReply _withSite(Object? data) {
    final map = data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
    return ReactReply(map, recordFrom(map));
  }

  Future<List<ReactSite>> list() async {
    final data = await _client.get(product.root);
    final list = data is Map ? data[product.many] : null;
    return list is List ? [for (final e in list) ?ReactSite.from(e)] : const [];
  }

  Future<({ReactSite? site, List<ReactChat> chats})> get(String slug) async {
    final data = await _client.get(path(slug));
    final chats = data is Map && data['chats'] is List ? data['chats'] as List : const [];
    return (site: recordFrom(data), chats: [for (final c in chats) if (c is Map) ReactChat.fromJson(c)]);
  }

  /// POST /{slug}/chat → 202 { site }; 409 { message, site } while a change runs.
  /// [context] carries the page being viewed, any file open in Code and images.
  Future<ReactSite?> chat(String slug, String message, {String? model, Map<String, dynamic> context = const {}}) async {
    final data = await _client.post(
      path(slug, '/chat'),
      body: {'message': message, ...context, 'model': ?model},
      fallback: 'Your message could not be sent. Please try again.'.tr,
    );
    return recordFrom(data);
  }

  Future<ReactSite?> rebuild(String slug) async =>
      recordFrom(await _client.post(path(slug, '/rebuild'), fallback: 'Could not start the build.'.tr));

  Future<List<ReactFile>> files(String slug) async {
    final data = await _client.get(path(slug, '/files'));
    final list = data is Map ? data['files'] : null;
    return list is List ? [for (final f in list) if (f is Map) ReactFile.fromJson(f)] : const [];
  }

  /// Saves (or creates, under src/) a file. Answers at once; the backend builds
  /// `build_in` seconds after the last save. Readonly files answer 422.
  Future<ReactReply> saveFile(String slug, String filePath, String content) async =>
      _withSite(await _client.put(path(slug, '/files'), body: {'path': filePath, 'content': content}));

  /// `content: null` deletes the file and rebuilds.
  Future<ReactReply> deleteFile(String slug, String filePath) async =>
      _withSite(await _client.put(path(slug, '/files'), body: {'path': filePath, 'content': null}));

  /// The build log; `after` returns only lines numbered above it.
  Future<BuildLog> buildLog(String slug, {int? after}) async {
    final data = await _client.get(path(slug, '/console'), query: after != null && after > 0 ? {'after': after} : null);
    final map = data is Map ? data : const {};
    final project = map['project'] is Map ? map['project'] as Map : const {};
    final lines = map['lines'] is List ? map['lines'] as List : const [];
    return BuildLog(
      projectStatus: '${project['status'] ?? ''}',
      projectBusy: project['busy'] == true,
      lines: [for (final l in lines) if (l is Map) BuildLogLine.fromJson(l)],
      last: (map['last'] as num?)?.toInt() ?? after ?? 0,
    );
  }

  Future<PackageList> packages(String slug) async {
    final data = await _client.get(path(slug, '/packages'));
    final map = data is Map ? data : const {};
    List<PackageInfo> read(Object? list) =>
        list is List ? [for (final p in list) if (p is Map) PackageInfo.fromJson(p)] : const [];
    return PackageList(packages: read(map['packages']), core: read(map['core']), max: (map['max'] as num?)?.toInt() ?? 0);
  }

  /// 202 { site, lines } when something changed, 200 { message, lines } otherwise.
  Future<PackageResult> addPackages(String slug, List<String> names) =>
      _packageCall(path(slug, '/packages'), {'add': names});

  Future<PackageResult> removePackages(String slug, List<String> names) =>
      _packageCall(path(slug, '/packages/remove'), {'names': names});

  Future<PackageResult> _packageCall(String url, Map<String, dynamic> body) async {
    try {
      final response = await _dio.post(url, data: body);
      final data = response.data;
      final lines = data is Map && data['lines'] is List ? [for (final l in data['lines'] as List) '$l'] : <String>[];
      return PackageResult(
        changed: response.statusCode == 202,
        site: recordFrom(data),
        lines: lines,
        message: data is Map && data['message'] is String ? data['message'] as String : null,
      );
    } on DioException catch (e) {
      throw ApiException.fromDio(e, fallback: 'Could not change the packages.'.tr);
    }
  }

  Future<ReactReply> publish(String slug) async =>
      _withSite(await _client.post(path(slug, '/publish'), fallback: 'That did not go through. Please try again.'.tr));

  Future<ReactReply> unpublish(String slug) async =>
      _withSite(await _client.post(path(slug, '/unpublish'), fallback: 'That did not go through. Please try again.'.tr));

  /// The project as a ZIP.
  Future<Uint8List> download(String slug) async {
    try {
      final response = await _dio.get<List<int>>(path(slug, '/download'), options: Options(responseType: ResponseType.bytes));
      return Uint8List.fromList(response.data ?? const []);
    } on DioException catch (e) {
      // The error body is bytes too; read it as the backend's words.
      final data = e.response?.data;
      if (data is List<int>) {
        final text = String.fromCharCodes(data);
        throw ApiException(text.trim().isEmpty ? 'Could not prepare the download.'.tr : _messageFromText(text),
            statusCode: e.response?.statusCode);
      }
      throw ApiException.fromDio(e, fallback: 'Could not prepare the download.'.tr);
    }
  }

  /// Newest first: [{ id, created_at, … }].
  Future<List<Map<String, dynamic>>> versions(String slug) async {
    final data = await _client.get(path(slug, '/versions'));
    final list = data is Map ? data['versions'] : null;
    return list is List ? [for (final v in list) if (v is Map) Map<String, dynamic>.from(v)] : const [];
  }

  Future<ReactSite?> restore(String slug, Object version) async =>
      recordFrom(await _client.post(path(slug, '/versions/restore'), body: {'version': version}));

  /// name, description, favicon_url, head_code, body_code.
  Future<ReactSite?> saveSettings(String slug, Map<String, dynamic> fields) async =>
      recordFrom(await _client.put(path(slug, '/settings'), body: fields));

  /// The analytics, pixel and verification fields, each a string or null.
  Future<Map<String, dynamic>> tracking(String slug) async {
    final data = await _client.get(path(slug, '/tracking'));
    return data is Map && data['data'] is Map ? Map<String, dynamic>.from(data['data'] as Map) : {};
  }

  Future<ReactReply> saveTracking(String slug, Map<String, dynamic> fields) async =>
      _withSite(await _client.put(path(slug, '/tracking'), body: fields));

  /// { providers, currency?, paystack_currencies? }, at the top level or under `data`.
  Future<Map<String, dynamic>> payments(String slug) async {
    final data = await _client.get(path(slug, '/payments'));
    final body = data is Map && data['data'] is Map ? data['data'] : data;
    return body is Map ? Map<String, dynamic>.from(body) : {};
  }

  /// Only changes what it is sent; answers the same plus `message`.
  Future<Map<String, dynamic>> savePayments(String slug, Map<String, dynamic> fields) async {
    final data = await _client.put(path(slug, '/payments'), body: fields);
    final body = data is Map && data['data'] is Map ? data['data'] : data;
    return {
      if (body is Map) ...Map<String, dynamic>.from(body),
      if (data is Map) 'message': data['message'],
    };
  }

  /// [subdomain]: the part before the free domain (.woxelosites.com).
  Future<ReactReply> saveAddress(String slug, String subdomain) async =>
      _withSite(await _client.put(path(slug, '/address'), body: {'subdomain': subdomain}));

  /// { cname_target, nameservers?, allocation, used, domains: [{ id, domain, method,
  /// status, ssl_status, url, details }] }, plus `message` after a change.
  Future<Map<String, dynamic>> domains(String slug) async => _map(await _client.get(path(slug, '/domains')));
  Future<Map<String, dynamic>> addDomain(String slug, String domain) async =>
      _map(await _client.post(path(slug, '/domains'), body: {'domain': domain}));
  Future<Map<String, dynamic>> verifyDomain(String slug, Object id) async =>
      _map(await _client.post(path(slug, '/domains/${Uri.encodeComponent('$id')}/verify')));
  Future<Map<String, dynamic>> removeDomain(String slug, Object id) async =>
      _map(await _client.delete(path(slug, '/domains/${Uri.encodeComponent('$id')}')));

  Future<ReactPage> submissions(String slug, {int page = 1}) async {
    final data = await _client.get(path(slug, '/submissions'), query: {'page': page});
    return ReactPage.from(data is Map ? data['submissions'] : null, page);
  }

  /// DELETE /{slug}.
  Future<String?> remove(String slug) async {
    final data = await _client.delete(path(slug), fallback: 'Could not delete this project.'.tr);
    return data is Map && data['message'] is String ? data['message'] as String : null;
  }

  // ── Templates ──────────────────────────────────────────────────────────────

  /// Copies a project into the public gallery. 201 { message, site }.
  Future<ReactReply> makeTemplate(String slug, Map<String, dynamic> fields) async =>
      _withSite(await _client.post(path(slug, '/template'), body: fields));

  Future<ReactReply> updateTemplate(String slug, Map<String, dynamic> fields) async =>
      _withSite(await _client.put(path(slug, '/template'), body: fields));

  // ── Mobile apps (/react-apps) ──────────────────────────────────────────────

  /// [{ path, title, file }].
  Future<List<Map<String, dynamic>>> screens(String slug) async {
    final data = await _client.get(path(slug, '/screens'));
    final list = data is Map ? data['screens'] : null;
    return list is List ? [for (final s in list) if (s is Map) Map<String, dynamic>.from(s)] : const [];
  }

  /// Flat, with `aso` nested.
  Future<Map<String, dynamic>> appSettings(String slug) async {
    final data = await _client.get(path(slug, '/app-settings'));
    return data is Map && data['settings'] is Map ? Map<String, dynamic>.from(data['settings'] as Map) : {};
  }

  /// Merges only the fields sent. → { message, settings }.
  Future<Map<String, dynamic>> saveAppSettings(String slug, Map<String, dynamic> fields) async =>
      _map(await _client.put(path(slug, '/app-settings'), body: fields));

  /// Spends AI tokens. → { message, settings }.
  Future<Map<String, dynamic>> generateAso(String slug) async => _map(await _client.post(path(slug, '/aso/generate')));

  /// [platform]: android or ios. 422 until published and with an icon.
  Future<Map<String, dynamic>> startBuild(String slug, String platform) async =>
      _map(await _client.post(path(slug, '/build'), body: {'platform': platform}));

  /// [{ id, platform, status, failure_reason, apk_url, aab_url, ipa_url, expires_at, triggered_at, finished_at }].
  Future<List<Map<String, dynamic>>> builds(String slug) async {
    final data = await _client.get(path(slug, '/builds'));
    final list = data is Map ? data['builds'] : null;
    return list is List ? [for (final b in list) if (b is Map) Map<String, dynamic>.from(b)] : const [];
  }

  /// { connected, package_name, package_locked, upload_key_sha256, first_time, tracks }.
  Future<Map<String, dynamic>> play(String slug) async => _map(await _client.get(path(slug, '/play')));
  Future<Map<String, dynamic>> connectPlay(String slug, String returnTo) async =>
      _map(await _client.post(path(slug, '/play/connect'), body: {'return_to': returnTo}));
  Future<Map<String, dynamic>> disconnectPlay(String slug) async => _map(await _client.delete(path(slug, '/play')));
  Future<Map<String, dynamic>> publishToPlay(String slug, Object buildId, {required String track, String? releaseNotes}) async =>
      _map(await _client.post(path(slug, '/builds/$buildId/play'), body: {
        'track': track,
        'release_notes': (releaseNotes ?? '').isEmpty ? null : releaseNotes,
      }));
  Future<Map<String, dynamic>> promoteOnPlay(String slug, Object buildId, String track) async =>
      _map(await _client.post(path(slug, '/builds/$buildId/play/promote'), body: {'track': track}));

  // ── Funnels (/react-funnels) ───────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> steps(String slug) async {
    final data = await _client.get(path(slug, '/steps'));
    final list = data is Map ? data['steps'] : null;
    return list is List ? [for (final s in list) if (s is Map) Map<String, dynamic>.from(s)] : const [];
  }

  /// → { message, steps, funnel } with the record as [ReactReply.site].
  Future<ReactReply> saveSteps(String slug, List<Map<String, dynamic>> steps) async =>
      _withSite(await _client.put(path(slug, '/steps'), body: {'steps': steps}));

  /// The AI writes version B: spends tokens and must be polled.
  Future<ReactReply> createVariant(String slug, Object stepId) async =>
      _withSite(await _client.post(path(slug, '/steps/${Uri.encodeComponent('$stepId')}/variant')));

  Future<ReactReply> removeVariant(String slug, Object stepId) async =>
      _withSite(await _client.delete(path(slug, '/steps/${Uri.encodeComponent('$stepId')}/variant')));

  Future<ReactPage> customers(String slug, {int page = 1}) async {
    final data = await _client.get(path(slug, '/customers'), query: {'page': page});
    return ReactPage.from(data is Map ? data['customers'] : null, page);
  }

  /// text/csv.
  Future<String> exportCustomers(String slug) async {
    try {
      final response = await _dio.get<String>(path(slug, '/customers/export'), options: Options(responseType: ResponseType.plain));
      return response.data ?? '';
    } on DioException catch (e) {
      throw ApiException.fromDio(e, fallback: 'Could not export the customers.'.tr);
    }
  }

  Future<ReactPage> orders(String slug, {int page = 1}) async {
    final data = await _client.get(path(slug, '/orders'), query: {'page': page});
    return ReactPage.from(data is Map ? data['orders'] : null, page);
  }

  /// { days, totals, steps, series }.
  Future<Map<String, dynamic>> stats(String slug, {int? days}) async =>
      _map(await _client.get(path(slug, '/stats'), query: days == null ? null : {'days': days}));

  static Map<String, dynamic> _map(Object? data) => data is Map ? Map<String, dynamic>.from(data) : {};

  static String _messageFromText(String text) {
    final match = RegExp(r'"message"\s*:\s*"([^"]+)"').firstMatch(text);
    return match?.group(1) ?? text.trim();
  }
}

final reactBuilderApiProvider = Provider.family<ReactBuilderApi, ReactProduct>(
  (ref, product) => ReactBuilderApi(ref.watch(apiClientProvider), product),
);

/// reactSiteRoutesFrom: the pages a preview can open directly, read from
/// src/routes.jsx. Dynamic routes and the catch-all need a real item.
List<String> reactSiteRoutesFrom(List<ReactFile> files) {
  final source = files.where((f) => f.path == 'src/routes.jsx').firstOrNull?.content ?? '';
  final paths = RegExp(r'''\bpath:\s*['"`]([^'"`]+)['"`]''').allMatches(source).map((m) => m.group(1)!);
  return {'/', ...paths}.where((p) => !p.contains(':') && !p.contains('*')).toList();
}

const _earlierHeading = 'Our conversation so far:';
const _newMessageLabel = '\n\nMy new message: ';

/// reactSiteMessageText: a stored prompt as the person wrote it, without the
/// earlier messages a pre-project chat folds into it.
String reactSiteMessageText(String message) {
  if (!message.startsWith(_earlierHeading)) return message;
  final at = message.lastIndexOf(_newMessageLabel);
  return at == -1 ? message : message.substring(at + _newMessageLabel.length);
}
