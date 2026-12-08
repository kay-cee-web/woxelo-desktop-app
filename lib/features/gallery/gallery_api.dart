import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../core/i18n/i18n.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';

/// gallery/galleryApi.js plus the two web-host helpers the media library
/// uses (`/api/pexels` and `/api/image-processing/remove-bg`).
///
///   GET    /gallery?type=&page=&per_page=   → one media type's page (API)
///   POST   /gallery                         → multipart upload, field `file`
///   DELETE /gallery/{id}
///   GET    {web}/api/pexels?endpoint=…      → raw Pexels JSON (no auth)
///   POST   {web}/api/image-processing/remove-bg {imageUrl} → image/png bytes

/// One tile's worth of media: a library row, a Pexels hit or a pasted URL.
class MediaItem {
  const MediaItem({
    required this.id,
    required this.url,
    required this.thumbnail,
    this.name = '',
    this.alt = '',
    this.type = 'image',
    this.source,
    this.photographer,
    this.downloadUrl,
    this.isVideo = false,
    this.isPasted = false,
    this.aspect,
    this.createdAt = '',
  });

  final Object id;
  final String url;
  final String thumbnail;
  final String name;
  final String alt;

  /// Library rows: image | video | document (| audio).
  final String type;

  /// null for library rows on the /gallery page (the web's `!source` check);
  /// 'gallery' | 'pexels' | 'url' otherwise.
  final String? source;
  final String? photographer;
  final String? downloadUrl;
  final bool isVideo;
  final bool isPasted;

  /// width / height when the source reports it (Pexels does).
  final double? aspect;
  final String createdAt;

  MediaItem copyWith({String? alt, String? source}) => MediaItem(
        id: id,
        url: url,
        thumbnail: thumbnail,
        name: name,
        alt: alt ?? this.alt,
        type: type,
        source: source ?? this.source,
        photographer: photographer,
        downloadUrl: downloadUrl,
        isVideo: isVideo,
        isPasted: isPasted,
        aspect: aspect,
        createdAt: createdAt,
      );
}

/// The `pagination` block of GET /gallery.
class GalleryPagination {
  const GalleryPagination({this.currentPage = 1, this.perPage = 20, this.total = 0, this.lastPage = 1});

  final int currentPage;
  final int perPage;
  final int total;
  final int lastPage;

  static GalleryPagination? fromJson(Object? raw) {
    if (raw is! Map) return null;
    int n(Object? v, int d) => v is num ? v.toInt() : int.tryParse('$v') ?? d;
    return GalleryPagination(
      currentPage: n(raw['current_page'], 1),
      perPage: n(raw['per_page'], 20),
      total: n(raw['total'], 0),
      lastPage: n(raw['last_page'], 1),
    );
  }
}

class GalleryPage {
  const GalleryPage(this.items, this.pagination);
  final List<MediaItem> items;
  final GalleryPagination pagination;
}

/// A failure with a message ready to show.
class GalleryError implements Exception {
  const GalleryError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// The library's media types (MEDIA_TYPES). No audio: the API rejects it.
class MediaTypeInfo {
  const MediaTypeInfo(this.key, this.label);
  final String key;
  final String label;
}

const mediaTypes = [
  MediaTypeInfo('image', /*tr*/ 'Image'),
  MediaTypeInfo('video', /*tr*/ 'Video'),
  MediaTypeInfo('document', /*tr*/ 'Docs'),
];

bool isMediaType(String key) => mediaTypes.any((m) => m.key == key);

const _imageExt = {
  'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'jfif': 'image/jpeg', 'png': 'image/png', 'gif': 'image/gif',
  'webp': 'image/webp', 'bmp': 'image/bmp', 'svg': 'image/svg+xml', 'avif': 'image/avif', 'ico': 'image/x-icon',
  'tif': 'image/tiff', 'tiff': 'image/tiff', 'heic': 'image/heic',
};
const _videoExt = {
  'mp4': 'video/mp4', 'webm': 'video/webm', 'mov': 'video/quicktime', 'avi': 'video/x-msvideo',
  'mkv': 'video/x-matroska', 'm4v': 'video/x-m4v', 'wmv': 'video/x-ms-wmv',
};
const _audioExt = {'mp3', 'wav', 'ogg', 'm4a', 'flac', 'aac', 'wma'};
const _docExt = {
  'pdf': 'application/pdf', 'doc': 'application/msword',
  'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'xls': 'application/vnd.ms-excel', 'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'ppt': 'application/vnd.ms-powerpoint',
  'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'txt': 'text/plain', 'csv': 'text/csv',
};

/// Extensions the picker offers on the /gallery page (every MEDIA_TYPES accept).
final libraryExtensions = [..._imageExt.keys, ..._videoExt.keys, ..._docExt.keys];
final imageExtensions = _imageExt.keys.toList();

String _ext(String name) {
  final dot = name.lastIndexOf('.');
  return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
}

/// The MIME type a browser would report for this file name ('' when unknown).
String mimeOf(String name) {
  final e = _ext(name);
  if (_audioExt.contains(e)) return 'audio/$e';
  return _imageExt[e] ?? _videoExt[e] ?? _docExt[e] ?? '';
}

bool isImageFile(String name) => mimeOf(name).startsWith('image/');

/// `typeOfFile` on the /gallery page: the shelf a file lands on, null for audio.
String? libraryTypeOf(String name) {
  final mime = mimeOf(name);
  if (mime.startsWith('image/')) return 'image';
  if (mime.startsWith('video/')) return 'video';
  if (mime.startsWith('audio/')) return null;
  return 'document';
}

String _pick(Object? raw, List<String> keys) {
  if (raw is! Map) return '';
  for (final k in keys) {
    final v = raw[k];
    if (v is String && v.trim().isNotEmpty) return v;
  }
  return '';
}

/// normalizeItem.
MediaItem? normalizeGalleryItem(Object? raw, String type) {
  if (raw is! Map) return null;
  final id = raw['id'] ?? raw['uuid'] ?? raw['_id'];
  if (id == null) return null;
  final url = _pick(raw, ['image_url', 'file_url', 'media_url', 'url', 'path']);
  final thumb = _pick(raw, ['thumbnail_url', 'thumbnail', 'poster', 'preview_url']);
  final name = _pick(raw, ['image_name', 'file_name', 'name', 'title']);
  return MediaItem(
    id: id as Object,
    url: url,
    thumbnail: thumb.isNotEmpty ? thumb : url,
    name: name.isNotEmpty ? name : 'Untitled'.tr,
    alt: name.isNotEmpty ? name : 'Untitled',
    type: _pick(raw, ['type', 'media_type']).isNotEmpty ? _pick(raw, ['type', 'media_type']) : type,
    createdAt: _pick(raw, ['created_at', 'uploaded_at', 'updated_at']),
  );
}

List<Object?> _toArray(Object? payload) {
  if (payload is List) return payload;
  if (payload is! Map) return const [];
  for (final key in ['images', 'items', 'media', 'files']) {
    if (payload[key] is List) return payload[key] as List;
  }
  final data = payload['data'];
  if (data is Map && data['data'] is List) return data['data'] as List;
  if (data is List) return data;
  return const [];
}

int _newestFirst(MediaItem a, MediaItem b) {
  final ta = DateTime.tryParse(a.createdAt)?.millisecondsSinceEpoch ?? 0;
  final tb = DateTime.tryParse(b.createdAt)?.millisecondsSinceEpoch ?? 0;
  if (ta != tb) return tb - ta;
  final ia = num.tryParse('${a.id}') ?? 0;
  final ib = num.tryParse('${b.id}') ?? 0;
  return (ib - ia).sign.toInt();
}

/// `galleryUploadUrl`.
String galleryUploadUrl(Object? payload) {
  final top = _pick(payload, ['file', 'image', 'image_url', 'url', 'file_url']);
  if (top.isNotEmpty) return top;
  return payload is Map ? _pick(payload['data'], ['file', 'image_url', 'url']) : '';
}

/// A file to upload: either on disk or in memory.
class UploadSource {
  const UploadSource.path(String this.path, this.name, {this.size})
      : bytes = null;
  const UploadSource.bytes(Uint8List this.bytes, this.name)
      : path = null,
        size = null;

  final String? path;
  final Uint8List? bytes;
  final String name;
  final int? size;
}

class GalleryApi {
  GalleryApi(this._api, {Dio? web, Dio? plain})
      : _web = web ??
            Dio(BaseOptions(
              baseUrl: AppConfig.webAppUrl,
              connectTimeout: const Duration(seconds: 20),
              receiveTimeout: const Duration(seconds: 120),
              validateStatus: (_) => true,
            )),
        _plain = plain ?? Dio(BaseOptions(receiveTimeout: const Duration(seconds: 120)));

  final ApiClient? _api;
  final Dio _web;
  final Dio _plain;

  ApiClient get _client => _api!;

  /// fetchGallery.
  Future<GalleryPage> fetchGallery({required String type, int page = 1, int perPage = 20}) async {
    final data = await _client.get('/gallery', query: {
      'type': type,
      'page': page,
      'per_page': perPage,
      'sort_by': 'created_at',
      'sort_order': 'desc',
    });
    final items = _toArray(data).map((r) => normalizeGalleryItem(r, type)).whereType<MediaItem>().toList()
      ..sort(_newestFirst);
    final pagination = (data is Map ? GalleryPagination.fromJson(data['pagination']) : null) ??
        GalleryPagination(currentPage: page, perPage: perPage, total: items.length);
    return GalleryPage(items, pagination);
  }

  /// uploadToGallery. Returns the raw response body.
  Future<Object?> upload(UploadSource file, {String? type, void Function(int percent)? onProgress}) async {
    final mime = mimeOf(file.name);
    final contentType = mime.isEmpty ? null : DioMediaType.parse(mime);
    final multipart = file.path != null
        ? await MultipartFile.fromFile(file.path!, filename: file.name, contentType: contentType)
        : MultipartFile.fromBytes(file.bytes!, filename: file.name, contentType: contentType);
    final form = FormData.fromMap({'file': multipart, 'type': ?type});
    try {
      final response = await _client.dio.post(
        '/gallery',
        data: form,
        onSendProgress: (sent, total) {
          if (onProgress == null || total <= 0) return;
          onProgress((sent / total * 100).round());
        },
      );
      return response.data;
    } on DioException catch (e) {
      throw ApiException.fromDio(e, fallback: 'Failed to upload file'.tr);
    }
  }

  Future<void> delete(Object id) async {
    await _client.delete('/gallery/$id');
  }

  /// The Pexels search the web runs through `/api/pexels`.
  Future<List<MediaItem>> searchPexels({
    required String query,
    required bool videos,
    int perPage = 100,
    String? orientation,
    String? size,
    String? color,
    bool explainUnauthorized = false,
  }) async {
    final params = <String, String>{
      'query': query,
      'per_page': '$perPage',
      'orientation': ?orientation,
      'size': ?size,
      'color': ?color,
    };
    final endpoint = Uri.parse(videos ? 'https://api.pexels.com/videos/search' : 'https://api.pexels.com/v1/search')
        .replace(queryParameters: params)
        .toString();
    final Response<dynamic> response;
    try {
      response = await _web.get('/api/pexels', queryParameters: {'endpoint': endpoint});
    } on DioException {
      throw GalleryError('Failed to fetch from Pexels'.tr);
    }
    final status = response.statusCode ?? 0;
    if (status < 200 || status >= 300) {
      if (explainUnauthorized && status == 401) throw GalleryError('Invalid Pexels API key'.tr);
      throw GalleryError('Failed to fetch from Pexels'.tr);
    }
    final data = response.data;
    if (data is! Map) throw GalleryError('Failed to fetch from Pexels'.tr);
    double? ratio(Object? w, Object? h) =>
        (w is num && h is num && w > 0 && h > 0) ? w / h : null;
    if (!videos) {
      return [
        for (final p in (data['photos'] as List? ?? const []))
          if (p is Map)
            MediaItem(
              id: p['id'] as Object? ?? '',
              url: '${(p['src'] as Map?)?['large2x'] ?? ''}',
              thumbnail: '${(p['src'] as Map?)?['large'] ?? ''}',
              downloadUrl: '${(p['src'] as Map?)?['original'] ?? ''}',
              photographer: '${p['photographer'] ?? ''}',
              alt: (p['alt'] is String && (p['alt'] as String).isNotEmpty) ? p['alt'] as String : 'Pexels photo',
              source: 'pexels',
              aspect: ratio(p['width'], p['height']),
            ),
      ];
    }
    return [
      for (final v in (data['videos'] as List? ?? const []))
        if (v is Map) _video(v, ratio(v['width'], v['height'])),
    ];
  }

  MediaItem _video(Map v, double? aspect) {
    final files = [...(v['video_files'] as List? ?? const [])].whereType<Map>().toList()
      ..sort((a, b) => ((b['width'] as num?) ?? 0).compareTo((a['width'] as num?) ?? 0));
    final best = files.isEmpty ? const {} : files.first;
    final pictures = v['video_pictures'];
    final poster = (v['image'] is String && (v['image'] as String).isNotEmpty)
        ? v['image'] as String
        : (pictures is List && pictures.isNotEmpty && pictures.first is Map ? '${pictures.first['picture'] ?? ''}' : '');
    return MediaItem(
      id: v['id'] as Object? ?? '',
      url: '${best['link'] ?? ''}',
      thumbnail: poster,
      downloadUrl: '${best['link'] ?? ''}',
      photographer: '${(v['user'] as Map?)?['name'] ?? ''}',
      alt: 'Pexels video',
      source: 'pexels',
      isVideo: true,
      aspect: aspect,
    );
  }

  /// `/api/image-processing/remove-bg` with `{ imageUrl }`. PNG bytes back.
  Future<Uint8List> removeBackground(String imageUrl, {CancelToken? cancelToken}) async {
    final Response<List<int>> response;
    try {
      response = await _web.post<List<int>>(
        '/api/image-processing/remove-bg',
        data: {'imageUrl': imageUrl},
        options: Options(contentType: Headers.jsonContentType, responseType: ResponseType.bytes),
        cancelToken: cancelToken,
      );
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) rethrow;
      throw GalleryError(e.message ?? 'Failed to remove background. Please try again.'.tr);
    }
    final status = response.statusCode ?? 0;
    final bytes = Uint8List.fromList(response.data ?? const []);
    if (status < 200 || status >= 300) {
      var message = 'Server error {status}'.trf({'status': status});
      try {
        final text = String.fromCharCodes(bytes);
        final match = RegExp(r'"error"\s*:\s*"((?:[^"\\]|\\.)*)"').firstMatch(text);
        if (match != null) message = match.group(1)!;
      } catch (_) {}
      throw GalleryError(message);
    }
    return bytes;
  }

  /// The raw bytes behind a URL (crop source, downloads).
  Future<Uint8List> fetchBytes(String url) async {
    final response = await _plain.get<List<int>>(url, options: Options(responseType: ResponseType.bytes));
    return Uint8List.fromList(response.data ?? const []);
  }
}

final galleryApiProvider = Provider<GalleryApi>((ref) => GalleryApi(ref.watch(apiClientProvider)));
