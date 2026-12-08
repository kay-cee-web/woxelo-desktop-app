import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_client.dart';

/// app-converter/appConverterApi.js: requests for the React App Converter
/// (`/app-converters`), which wraps a live website in a native Android and iOS
/// app. Taken from backend's reference page, written against these routes:
///
///   GET    /{slug}                   → { app }
///   POST   /{slug}/reanalyze         → { app } with a fresh `analysis`
///   POST   /{slug}/chat { message }  → { reply, config, changed: ['tabs', …] }
///   PUT    /{slug}/config { config } → { config }
///   POST   /{slug}/upload  form: file, kind (icon|splash) → { config }
///   POST   /{slug}/secrets form: files and fields, or { remove: [key] } → { app }
///   PUT    /{slug}/version { version_name } → { version_name }
///   GET    /{slug}/builds            → { builds, missing }
///   POST   /{slug}/builds { platform } → { build }
///   GET    /{slug}/builds/{id}/download/{type} → { url }
///   GET    /{slug}/push              → { devices: { android, ios }, pushes }
///   POST   /{slug}/push { title, body, url?, image? } → { devices }
///   DELETE /{slug}
///
/// `app` carries: slug, name, url, preview_url, config, analysis, chats
/// ([{ role, content }]), version_name, version_code, secrets, missing
/// ({ android: [], ios: [] }, what blocks a build), deep_links ({ assetlinks, aasa }),
/// builds and icons (the tab icon names). Creating one lives on Home
/// (builder_launch.dart `launchConverter`).
typedef Json = Map<String, dynamic>;

/// BUILD_RUNNING.
const converterBuildRunning = {'queued', 'building'};

/// A file the person picked, read into memory (the web's `File`).
class PickedUpload {
  const PickedUpload({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;

  MultipartFile toMultipart() => MultipartFile.fromBytes(bytes, filename: name);
}

/// The `<input type="file" accept=…>` of the settings: resolves with the
/// picked file, or null when nothing was chosen. Tests override it.
typedef ConverterFilePicker = Future<PickedUpload?> Function(List<String> extensions);

final converterFilePickerProvider = Provider<ConverterFilePicker>((ref) => (extensions) async {
  final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: extensions);
  if (file == null) return null;
  return PickedUpload(name: file.name, bytes: await file.readAsBytes());
});

/// A JSON-safe deep copy (useAppConverter.js `clone`).
Json cloneJson(Object? value) =>
    value is Map ? Map<String, dynamic>.from(jsonDecode(jsonEncode(value)) as Map) : <String, dynamic>{};

/// A map from anything (the backend's JSON), or an empty one.
Json asJson(Object? value) => value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

/// A list of maps from anything.
List<Json> asJsonList(Object? value) => value is List ? [for (final v in value) if (v is Map) asJson(v)] : <Json>[];

/// useAppConverter.js `getPath`: reads `a.b.c`.
Object? getPath(Object? object, String path) {
  Object? node = object;
  for (final key in path.split('.')) {
    if (node is! Map) return null;
    node = node[key];
  }
  return node;
}

/// useAppConverter.js `setPath`: sets `a.b.c` on a copy of [object].
Json setPath(Json object, String path, Object? value) {
  final next = cloneJson(object);
  final keys = path.split('.');
  Map node = next;
  for (final key in keys.take(keys.length - 1)) {
    if (node[key] is! Map) node[key] = <String, dynamic>{};
    node = node[key] as Map;
  }
  node[keys.last] = value;
  return next;
}

/// ConverterChatPanel.jsx `hostOf`: the address without `www.`.
String hostOf(Object? url) {
  final text = '${url ?? ''}';
  final uri = Uri.tryParse(text);
  if (uri == null || uri.host.isEmpty) return text;
  return uri.host.replaceFirst(RegExp(r'^www\.'), '');
}

/// Some answers come back wrapped in `data`.
Json _body(Object? data) {
  final body = asJson(data);
  if (body['data'] is Map) return {...body, ...asJson(body['data'])};
  return body;
}

class AppConverterApi {
  AppConverterApi(this._client);

  final ApiClient? _client;

  ApiClient get _api => _client!;

  static String path(String slug, [String rest = '']) => '/app-converters/${Uri.encodeComponent(slug)}$rest';

  Future<Json?> get(String slug) async {
    final app = _body(await _api.get(path(slug), fallback: 'Could not load this app.'.tr))['app'];
    return app is Map ? asJson(app) : null;
  }

  Future<Json?> reanalyze(String slug) async {
    final app = _body(await _api.post(path(slug, '/reanalyze'), fallback: 'Could not read the website again.'.tr))['app'];
    return app is Map ? asJson(app) : null;
  }

  /// Resolves with the backend's message, if it sent one.
  Future<String?> remove(String slug) async {
    final message = _body(await _api.delete(path(slug), fallback: 'Could not delete this app.'.tr))['message'];
    return message is String && message.isNotEmpty ? message : null;
  }

  /// Spends AI tokens. → { reply, config, changed? }.
  Future<Json> chat(String slug, String message) async =>
      _body(await _api.post(path(slug, '/chat'), body: {'message': message}, fallback: 'Your message could not be sent.'.tr));

  Future<Json?> saveConfig(String slug, Json config) async {
    final saved = _body(await _api.put(path(slug, '/config'), body: {'config': config}, fallback: 'Your changes could not be saved.'.tr))['config'];
    return saved is Map ? asJson(saved) : null;
  }

  /// [kind] is `icon` or `splash`.
  Future<Json?> upload(String slug, PickedUpload file, String kind) async {
    final form = FormData()
      ..files.add(MapEntry('file', file.toMultipart()))
      ..fields.add(MapEntry('kind', kind));
    final saved = _body(await _api.post(path(slug, '/upload'), body: form, fallback: 'Could not upload the image.'.tr))['config'];
    return saved is Map ? asJson(saved) : null;
  }

  /// The multipart form: key files and text fields.
  Future<Json?> saveSecrets(
    String slug, {
    Map<String, PickedUpload> files = const {},
    Map<String, String> fields = const {},
    String fallback = /*tr*/ 'Could not save the file.',
  }) async {
    final form = FormData();
    files.forEach((key, file) => form.files.add(MapEntry(key, file.toMultipart())));
    fields.forEach((key, value) => form.fields.add(MapEntry(key, value)));
    final app = _body(await _api.post(path(slug, '/secrets'), body: form, fallback: fallback.tr))['app'];
    return app is Map ? asJson(app) : null;
  }

  /// `{ remove: [key] }`.
  Future<Json?> removeSecrets(String slug, List<String> keys) async {
    final app = _body(await _api.post(path(slug, '/secrets'), body: {'remove': keys}, fallback: 'Could not remove the file.'.tr))['app'];
    return app is Map ? asJson(app) : null;
  }

  Future<Json> saveVersion(String slug, String versionName) async =>
      _body(await _api.put(path(slug, '/version'), body: {'version_name': versionName}, fallback: 'Could not save the version.'.tr));

  Future<Json> builds(String slug) async => _body(await _api.get(path(slug, '/builds')));

  /// [platform] is `android` or `ios`.
  Future<Json?> startBuild(String slug, String platform) async {
    final build = _body(await _api.post(path(slug, '/builds'), body: {'platform': platform}, fallback: 'Could not start the build.'.tr))['build'];
    return build is Map ? asJson(build) : null;
  }

  Future<String> downloadUrl(String slug, Object buildId, String type) async {
    final url = _body(await _api.get(
      path(slug, '/builds/${Uri.encodeComponent('$buildId')}/download/${Uri.encodeComponent(type)}'),
      fallback: 'Could not get the download.'.tr,
    ))['url'];
    return url is String ? url : '';
  }

  Future<Json> push(String slug) async => _body(await _api.get(path(slug, '/push'), fallback: 'Could not read the push notifications.'.tr));

  Future<Json> sendPush(String slug, Map<String, String> message) async =>
      _body(await _api.post(path(slug, '/push'), body: message, fallback: 'Could not send the notification.'.tr));
}

/// Tests override this with a fake.
final appConverterApiProvider = Provider<AppConverterApi>((ref) => AppConverterApi(ref.watch(apiClientProvider)));
