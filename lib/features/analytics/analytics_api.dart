import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import 'analytics_shared.dart';

/// The four AuthContext.js calls the analytics module makes through useAuth():
/// fetchProjectStats, fetchProjectStatisticDetails, fetchPlatformData and
/// updateOrderDeliveryStatus. Same paths, bodies and response unwrapping.
///
/// The web functions catch everything and return `{ success: false, error }`;
/// here a failure is an [ApiException] carrying that same `error` text.
///
/// fetchProjectStats also normalises top pages, devices, countries, browsers,
/// bounce rate, session duration and orders. WebsiteAnalyticsView reads none
/// of them, so only what the screen shows is kept.

/// One channel from `traffic_sources`.
class TrafficSource {
  const TrafficSource({required this.source, required this.visitors, required this.percentage, required this.color});

  final String source;
  final num visitors;
  final num percentage;
  final String color;
}

/// `statsData` in WebsiteAnalyticsView: `overview` plus `trafficSources`.
class ProjectStats {
  const ProjectStats({
    this.visitorsToday = 0,
    this.visitorsThisWeek = 0,
    this.visitorsThisMonth = 0,
    this.pageviewsToday = 0,
    this.pageviewsThisWeek = 0,
    this.pageviewsThisMonth = 0,
    this.onlineVisitors = 0,
    this.trafficSources = const [],
  });

  final Object? visitorsToday;
  final Object? visitorsThisWeek;
  final Object? visitorsThisMonth;
  final Object? pageviewsToday;
  final Object? pageviewsThisWeek;
  final Object? pageviewsThisMonth;
  final Object? onlineVisitors;
  final List<TrafficSource> trafficSources;

  static const empty = ProjectStats();

  static const _sourceColors = ['#3266ad', '#1D9E75', '#7F77DD', '#EF9F27', '#D85A30'];

  factory ProjectStats.fromResponse(Object? result) {
    final d = _map(result is Map ? (jsTruthy(result['data']) ? result['data'] : result) : null);
    final visitors = _map(d['visitors']);
    final pageViews = _map(d['page_views']);
    final ov = _map(d['overview']);
    final rawSources = d['traffic_sources'] ?? d['trafficSources'];
    return ProjectStats(
      visitorsThisMonth: visitors['month'] ?? 0,
      visitorsThisWeek: visitors['week'] ?? 0,
      visitorsToday: visitors['today'] ?? 0,
      onlineVisitors: d['online_users'] ?? ov['online_visitors'] ?? ov['onlineVisitors'] ?? 0,
      pageviewsThisMonth: pageViews['month'] ?? 0,
      pageviewsThisWeek: pageViews['week'] ?? 0,
      pageviewsToday: pageViews['today'] ?? 0,
      trafficSources: [
        if (rawSources is List)
          for (final (i, s) in rawSources.indexed)
            if (s is Map)
              TrafficSource(
                source: jsTruthy(s['source']) || jsTruthy(s['name'])
                    ? jsString(jsOr([s['source'], s['name']]))
                    : 'Source {n}'.trf({'n': i + 1}),
                visitors: toNum(s['visitors'] ?? s['count'] ?? 0),
                percentage: toNum(s['percentage'] ?? s['percent'] ?? 0),
                color: '${jsOr([s['color']]) ?? _sourceColors[i % _sourceColors.length]}',
              ),
      ],
    );
  }
}

/// A detail row, already in the columns DetailsModal renders
/// (normaliseApiVisitors in WebsiteAnalyticsView).
class VisitorRow {
  const VisitorRow({
    required this.sessionKey,
    required this.country,
    required this.countryCode,
    required this.flag,
    required this.ipAddress,
    required this.browser,
    required this.page,
    required this.trafficSource,
  });

  final Object? sessionKey;
  final Object? country;
  final Object? countryCode;
  final Object? flag;
  final Object? ipAddress;
  final Object? browser;
  final Object? page;
  final Object? trafficSource;

  factory VisitorRow.fromApi(Map v) => VisitorRow(
        sessionKey: v['visitor_id'] ?? '—',
        country: v['country'] ?? '—',
        countryCode: v['country_code'] ?? '—',
        flag: v['flag'] ?? '🌍',
        ipAddress: v['ip'] ?? '—',
        browser: v['browser'] ?? '—',
        page: v['page'] ?? '—',
        trafficSource: v['traffic_source'] ?? '—',
      );
}

/// A record from /platforms/platform-data: the raw row, as the web keeps it.
typedef PlatformRecord = Map<String, dynamic>;

/// `{ comments, formdata, reviews, users, orders }`.
typedef PlatformData = Map<String, List<PlatformRecord>>;

class WebsiteStatisticsApi {
  WebsiteStatisticsApi(this._api);

  final ApiClient _api;

  static const _unset = '\u0000';

  /// The web's `HTTP <status>: <what>` when the backend names no error.
  Future<dynamic> _post(String path, Map<String, dynamic> body, String what) async {
    try {
      return await _api.post(path, body: body, fallback: _unset);
    } on ApiException catch (e) {
      if (e.message != _unset) rethrow;
      throw ApiException(e.statusCode == null ? what : 'HTTP ${e.statusCode}: $what', statusCode: e.statusCode);
    }
  }

  /// POST /platforms/project-statistics.
  Future<ProjectStats> fetchProjectStats(String projectId) async {
    if (projectId.isEmpty) throw ApiException('Project ID is required'.tr);
    final result = await _post(
        '/platforms/project-statistics', {'project_id': projectId}, 'Failed to fetch website statistics'.tr);
    return ProjectStats.fromResponse(result);
  }

  /// POST /platforms/project-statistic-details.
  Future<List<VisitorRow>> fetchStatisticDetails(
      {required String projectId, required String dataType, required String timeRange}) async {
    if (projectId.isEmpty) throw ApiException('Project ID is required'.tr);
    if (dataType.isEmpty) throw ApiException('Data type is required'.tr);
    if (timeRange.isEmpty) throw ApiException('Time range is required'.tr);
    final result = await _post(
      '/platforms/project-statistic-details',
      {'project_id': projectId, 'data_type': dataType, 'time_range': timeRange},
      'Failed to fetch statistic details'.tr,
    );
    final raw = result is Map ? (result['data'] ?? result['visitors'] ?? result['records']) : null;
    return [if (raw is List) for (final v in raw) if (v is Map) VisitorRow.fromApi(v)];
  }

  /// POST /platforms/platform-data.
  Future<PlatformData> fetchPlatformData(String projectId) async {
    if (projectId.isEmpty) throw ApiException('Project ID is required'.tr);
    final result =
        await _post('/platforms/platform-data', {'project_id': projectId}, 'Failed to fetch platform data'.tr);
    final d = _map(result is Map ? (jsTruthy(result['data']) ? result['data'] : result) : null);
    List<PlatformRecord> list(String key) {
      final v = d[key];
      return [if (v is List) for (final r in v) if (r is Map) Map<String, dynamic>.from(r)];
    }

    return {
      'comments': list('comments'),
      'formdata': list('formdata'),
      'reviews': list('reviews'),
      'users': list('users'),
      'orders': list('orders'),
    };
  }

  /// POST /website-display/update-order-delivery-status.
  Future<void> updateOrderDeliveryStatus(Object? platformUserId, Object? orderId, String deliveryStatus) async {
    if (!jsTruthy(platformUserId)) throw ApiException('Platform user ID is required'.tr);
    if (!jsTruthy(orderId)) throw ApiException('Order ID is required'.tr);
    if (deliveryStatus.isEmpty) throw ApiException('Delivery status is required'.tr);
    await _post(
      '/website-display/update-order-delivery-status',
      {'platformuser_id': platformUserId, 'order_id': orderId, 'delivery_status': deliveryStatus},
      'Failed to update delivery status'.tr,
    );
  }
}

Map _map(Object? v) => v is Map ? v : const {};

final websiteStatisticsApiProvider =
    Provider<WebsiteStatisticsApi>((ref) => WebsiteStatisticsApi(ref.watch(apiClientProvider)));
