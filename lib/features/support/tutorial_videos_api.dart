import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_client.dart';

/// fetchTutorialVideos / fetchTutorialVideoById in the web AuthContext.
///
///   GET /tutorial-videos       → { data: [...] } (a lone object is wrapped)
///   GET /tutorial-videos/{id}  → { data: {...} }
class TutorialVideo {
  const TutorialVideo({
    required this.id,
    required this.title,
    this.description = '',
    this.videoLink = '',
    this.createdAt = '',
  });

  final Object id;
  final String title;
  final String description;
  final String videoLink;
  final String createdAt;

  static TutorialVideo? fromJson(Object? raw) {
    if (raw is! Map || raw['id'] == null) return null;
    String s(Object? v) => v == null ? '' : '$v';
    return TutorialVideo(
      id: raw['id'] as Object,
      title: s(raw['title']),
      description: s(raw['description']),
      videoLink: s(raw['video_link']),
      createdAt: s(raw['created_at']),
    );
  }

  /// getVideoId: the last path segment without its query string.
  String get youtubeId {
    final last = videoLink.split('/').last;
    return last.split('?').first;
  }

  String thumbnail(String quality) => 'https://img.youtube.com/vi/$youtubeId/$quality.jpg';
  String get watchUrl => 'https://www.youtube.com/watch?v=$youtubeId';
}

class TutorialVideosApi {
  TutorialVideosApi(this._api);

  final ApiClient _api;

  Future<List<TutorialVideo>> fetchAll() async {
    final result = await _api.get('/tutorial-videos', fallback: 'Failed to load tutorial videos.'.tr);
    final data = result is Map ? result['data'] : null;
    final list = data is List ? data : (data == null ? const [] : [data]);
    return list.map(TutorialVideo.fromJson).whereType<TutorialVideo>().toList();
  }

  Future<TutorialVideo> fetchById(String id) async {
    final result = await _api.get('/tutorial-videos/$id', fallback: 'Failed to load tutorial video.'.tr);
    final video = TutorialVideo.fromJson(result is Map ? result['data'] : null);
    if (video == null) throw StateError('Failed to load tutorial video.'.tr);
    return video;
  }
}

final tutorialVideosApiProvider = Provider<TutorialVideosApi>((ref) => TutorialVideosApi(ref.watch(apiClientProvider)));

/// getTimeAgo on the list page ("3d ago") and, with [long], on the video page
/// ("3 days ago"). Unparseable dates give ''.
String tutorialTimeAgo(String date, {bool long = false, DateTime? now}) {
  final d = DateTime.tryParse(date);
  if (d == null) return '';
  final days = (now ?? DateTime.now()).difference(d).inMilliseconds ~/ Duration.millisecondsPerDay;
  // Whole phrases per unit so each language can word them its own way.
  String unit(int n, String short, String one, String many) =>
      (long ? (n == 1 ? one : many) : short).trf({'n': n});
  if (days < 1) return 'Today'.tr;
  if (days < 7) return unit(days, /*tr*/ '{n}d ago', /*tr*/ '1 day ago', /*tr*/ '{n} days ago');
  final weeks = days ~/ 7;
  if (weeks < 5) return unit(weeks, /*tr*/ '{n}w ago', /*tr*/ '1 week ago', /*tr*/ '{n} weeks ago');
  final months = days ~/ 30;
  if (months < 12) return unit(months, /*tr*/ '{n}mo ago', /*tr*/ '1 month ago', /*tr*/ '{n} months ago');
  return unit(months ~/ 12, /*tr*/ '{n}y ago', /*tr*/ '1 year ago', /*tr*/ '{n} years ago');
}
