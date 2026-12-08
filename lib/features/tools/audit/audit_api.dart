import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';

/// The audit calls full-website-audit/page.jsx and its three modals make
/// through useAuth() (AuthContext.js): performSeoAudit,
/// performAccessibilityAudit, performPerformanceAudit and fetchFullSiteAudits.
/// Same paths, bodies and response unwrapping.

enum AuditKind { seo, accessibility, performance }

/// What a successful audit hands the modal (`auditData`).
class AuditReport {
  const AuditReport({required this.reportHtml, required this.historyTableHtml, this.message});

  final String reportHtml;

  /// Unused by the page, kept like the web.
  final String historyTableHtml;
  final String? message;
}

/// A failed audit, carrying the exact text the web modal shows.
class AuditFailure implements Exception {
  const AuditFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// One row of the history table (`formattedAudits` in fetchFullSiteAudits).
class AuditHistoryRow {
  const AuditHistoryRow({
    required this.id,
    required this.trackCode,
    required this.fullUrl,
    required this.type,
    required this.auditDate,
    required this.status,
    required this.raw,
    this.sortDate,
  });

  final String id;
  final String trackCode;
  final String fullUrl;
  final String type;
  final String auditDate;
  final String status;
  final Map<String, dynamic> raw;

  /// What `new Date(row.auditDate)` gives back on the web (minute precision).
  final DateTime? sortDate;

  /// `row[column.key]` for the table's search and sort.
  String field(String key) => switch (key) {
        'trackCode' => trackCode,
        'fullUrl' => fullUrl,
        'type' => type,
        'auditDate' => auditDate,
        _ => '',
      };

  /// `row.raw?.reportHtml || row.raw?.full_site_auditTableHtml`.
  String? get reportHtml {
    final v = _or([raw['reportHtml'], raw['full_site_auditTableHtml']]);
    return v == null ? null : '$v';
  }
}

/// JS truthiness for the `a || b` chains the web uses.
bool _truthy(Object? v) => v != null && v != false && v != 0 && v != '' && !(v is double && v.isNaN);

Object? _or(List<Object?> values) => values.firstWhere(_truthy, orElse: () => null);

String _assets(String html) => html
    .replaceAll('href="/assets', 'href="https://api.woxelo.com/assets')
    .replaceAll('src="/assets', 'src="https://api.woxelo.com/assets');

class _AuditSpec {
  const _AuditSpec({
    required this.path,
    required this.field,
    required this.validationFallback,
    required this.cleanField,
    required this.noReport,
    required this.noReportUsesMessage,
    required this.successMessage,
  });

  final String path;
  final String field;
  final String validationFallback;
  final String Function(String) cleanField;
  final String noReport;
  final bool noReportUsesMessage;
  final String? successMessage;
}

final _specs = {
  AuditKind.seo: _AuditSpec(
    path: '/audit-website-seo-audit',
    field: 'seo_audit_website_url',
    validationFallback: /*tr*/ 'Validation error. Please check your input.',
    // String.replace with a string: first occurrence, case-sensitive.
    cleanField: (m) => m.replaceFirst('seo audit website url', 'website URL'),
    noReport: /*tr*/ 'SEO audit failed. No report was returned.',
    noReportUsesMessage: true,
    successMessage: /*tr*/ 'SEO audit completed',
  ),
  AuditKind.accessibility: _AuditSpec(
    path: '/audit-website-web-accessibility-audit',
    field: 'web_accessibility_audit_website_url',
    validationFallback: /*tr*/ 'Validation failed',
    cleanField: (m) => m.replaceAll(RegExp('web accessibility audit website url', caseSensitive: false), 'website URL'),
    noReport: /*tr*/ 'Accessibility audit failed. No report was returned.',
    noReportUsesMessage: false,
    successMessage: null,
  ),
  AuditKind.performance: _AuditSpec(
    path: '/audit-website-performance-optimization-audit',
    field: 'performance_optimization_audit_website_url',
    validationFallback: /*tr*/ 'Validation error. Please check your input.',
    cleanField: (m) => m.replaceAll(
        RegExp('performance[_ ]optimization[_ ]audit[_ ]website[_ ]url', caseSensitive: false), 'website URL'),
    noReport: /*tr*/ 'Performance audit failed. No report was returned.',
    noReportUsesMessage: true,
    successMessage: /*tr*/ 'Performance audit completed',
  ),
};

/// `response.errors[Object.keys(response.errors)[0]]?.[0]`.
String? _firstError(Object errors) {
  Object? first;
  if (errors is Map) {
    if (errors.isEmpty) return null;
    first = errors.values.first;
  } else if (errors is List) {
    if (errors.isEmpty) return null;
    first = errors.first;
  } else {
    return null;
  }
  if (first is List) return first.isEmpty ? null : '${first.first}';
  // `'abc'[0]` is 'a' on the web.
  if (first is String) return first.isEmpty ? null : first[0];
  return null;
}

String _fmtDate(DateTime d) => DateFormat('MMM d, y, h:mm a').format(d);

DateTime? _parseDate(Object? v) {
  if (v is int) return DateTime.fromMillisecondsSinceEpoch(v);
  if (v is double) return v.isFinite ? DateTime.fromMillisecondsSinceEpoch(v.round()) : null;
  final parsed = DateTime.tryParse('$v');
  return parsed?.toLocal();
}

class AuditApi {
  AuditApi(this._client);

  final ApiClient _client;

  /// POST the audit and unwrap it the way AuthContext does. Audits can run
  /// for minutes; the web's fetch has no timeout, so this one is generous.
  Future<AuditReport> runAudit(AuditKind kind, String websiteUrl) async {
    final spec = _specs[kind]!;
    final url = websiteUrl.trim();
    if (url.isEmpty) throw AuditFailure('Please enter a valid website URL'.tr);

    int? status;
    Object? response;
    try {
      final r = await _client.dio.post(
        spec.path,
        data: {spec.field: url},
        options: Options(receiveTimeout: const Duration(minutes: 10)),
      );
      status = r.statusCode;
      response = r.data;
    } on DioException catch (e) {
      final r = e.response;
      if (r == null) throw AuditFailure(ApiException.fromDio(e).message);
      status = r.statusCode;
      response = r.data;
    }
    final ok = status != null && status >= 200 && status < 300;

    if (response is! Map) {
      // `rawResponse.json()` rejects a non-JSON body on the web.
      throw AuditFailure('Unexpected response from the server. Please try again.'.tr);
    }

    final errors = response['errors'];
    if (_truthy(errors)) {
      final first = _firstError(errors!);
      throw AuditFailure(spec.cleanField(first ?? spec.validationFallback.tr));
    }

    if (!ok) {
      final m = _or([response['message'], response['error']]);
      throw AuditFailure(m != null ? '$m' : 'Request failed ({status})'.trf({'status': status}));
    }

    final table = response['full_site_auditTableHtml'];
    if (!_truthy(table)) {
      final m = spec.noReportUsesMessage ? _or([response['message']]) : null;
      throw AuditFailure(m != null ? '$m' : spec.noReport.tr);
    }

    final history = _or([response['fullsiteauditTableHtml']]);
    return AuditReport(
      reportHtml: _assets('$table'),
      historyTableHtml: _assets(history == null ? '' : '$history')
          .replaceAll('action="/api', 'action="https://api.woxelo.com/api'),
      message: spec.successMessage == null ? null : '${_or([response['message']]) ?? spec.successMessage!.tr}',
    );
  }

  /// GET /website-audit, normalised, newest first.
  Future<List<AuditHistoryRow>> fetchFullSiteAudits() async {
    Object? data;
    try {
      final r = await _client.dio.get('/website-audit');
      data = r.data;
    } on DioException catch (e) {
      final r = e.response;
      String detail;
      if (r == null) {
        detail = ApiException.fromDio(e).message;
        throw AuditFailure(_friendly(detail));
      }
      final body = r.data;
      if (body is Map) {
        final m = _or([body['message'], body['error']]);
        detail = m != null ? '$m' : 'HTTP ${r.statusCode}';
      } else {
        final text = body == null ? '' : '$body';
        detail = text.isNotEmpty ? text : 'HTTP ${r.statusCode}';
      }
      throw AuditFailure(_friendly('Failed to fetch audit history: {detail}'.trf({'detail': detail})));
    }

    Object? rawAudits;
    if (data is List) {
      rawAudits = data;
    } else if (data is Map) {
      // `[]` is truthy in JS, so an empty list still wins its slot.
      rawAudits = [data['audits'], data['data'], data['results'], data['auditsList']]
              .firstWhere((v) => v is List || _truthy(v), orElse: () => null) ??
          const [];
    } else {
      rawAudits = const [];
    }
    if (rawAudits is! List) {
      throw AuditFailure(_friendly('Unexpected response format from server - expected array of audits'.tr));
    }

    final rows = <AuditHistoryRow>[];
    for (final (index, item) in rawAudits.indexed) {
      final audit = item is Map ? Map<String, dynamic>.from(item) : <String, dynamic>{};
      final idRaw = _or([audit['_id'], audit['id'], audit['auditId'], audit['uuid'], '']);
      final id = idRaw == null ? '' : '$idRaw';
      final idSuffix = id.length >= 8 ? id.substring(id.length - 8) : (id.isNotEmpty ? id : 'AUD${index + 1}'.padLeft(6, '0'));

      final dateStr = _or([audit['createdAt'], audit['created_at'], audit['timestamp'], audit['date']]);
      String auditDate;
      DateTime? sortDate;
      if (dateStr == null) {
        auditDate = 'Unknown date'.tr;
      } else {
        final d = _parseDate(dateStr);
        if (d == null) {
          auditDate = 'Invalid date'.tr;
        } else {
          auditDate = _fmtDate(d);
          sortDate = DateTime(d.year, d.month, d.day, d.hour, d.minute);
        }
      }

      rows.add(AuditHistoryRow(
        id: id.isNotEmpty ? id : 'audit-${index + 1}',
        trackCode: '${_or([audit['trackCode'], audit['code']]) ?? 'AUD-$idSuffix'}',
        fullUrl: _or([audit['websiteUrl'], audit['url'], audit['target'], audit['domain'], audit['website']])?.toString() ??
            'N/A'.tr,
        type: _or([audit['type'], audit['auditType'], audit['category'], audit['audit_category']])?.toString() ??
            'Full Site Audit'.tr,
        auditDate: auditDate,
        status: '${_or([audit['status'], audit['state']]) ?? 'completed'}',
        raw: audit,
        sortDate: sortDate,
      ));
    }

    // Array.prototype.sort is stable; an unparseable date compares equal.
    return stableSort(rows, (a, b) {
      final da = a.sortDate, db = b.sortDate;
      if (da == null || db == null) return 0;
      return db.compareTo(da);
    });
  }

  static String _friendly(String message) => message.contains('401') || message.contains('Unauthenticated')
      ? 'Session expired. Please log in again.'.tr
      : (message.isNotEmpty ? message : 'Could not load audit history. Please try again later.'.tr);
}

/// A stable merge sort (Dart's List.sort is not stable, JS's is).
List<T> stableSort<T>(List<T> list, int Function(T a, T b) compare) {
  if (list.length < 2) return List.of(list);
  final mid = list.length ~/ 2;
  final left = stableSort(list.sublist(0, mid), compare);
  final right = stableSort(list.sublist(mid), compare);
  final out = <T>[];
  var i = 0, j = 0;
  while (i < left.length && j < right.length) {
    if (compare(right[j], left[i]) < 0) {
      out.add(right[j++]);
    } else {
      out.add(left[i++]);
    }
  }
  out
    ..addAll(left.skip(i))
    ..addAll(right.skip(j));
  return out;
}

final auditApiProvider = Provider<AuditApi>((ref) => AuditApi(ref.watch(apiClientProvider)));

/// `auditHistory` / `auditHistoryLoading` / `auditHistoryError`. The page
/// refetches every time the history tab is opened (invalidate it then).
class AuditHistoryController extends AsyncNotifier<List<AuditHistoryRow>> {
  @override
  Future<List<AuditHistoryRow>> build() => ref.read(auditApiProvider).fetchFullSiteAudits();
}

/// No automatic retry: the web shows the error with a "Try Again" button.
final auditHistoryProvider = AsyncNotifierProvider<AuditHistoryController, List<AuditHistoryRow>>(
  AuditHistoryController.new,
  retry: (_, _) => null,
);
