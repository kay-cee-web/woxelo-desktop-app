import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/network/api_client.dart';

/// The ADA Compliance calls the web pages make straight through `api`
/// (src/lib/axios.js) — same Laravel endpoints, bodies and unwrapping:
///
/// * page.jsx                         GET    /ada-compliances
///                                    DELETE /ada-compliances/{id}
/// * CreateAccessibilityWidgetModal   POST   /ada-compliances
///                                    PUT    /ada-compliances/{id}
/// * code/[id]/page.jsx               GET    /ada-compliances/{id}
///                                    POST   /ada-compliances/send-instructions
/// * settings/[id]/page.jsx           GET    /ada-compliances/{id}
///                                    PUT    /ada-compliances/{id}

/// JS `x == 1` for the `ada_status` column (1, '1', true all count).
bool adaLooseOne(Object? v) {
  if (v == true) return true;
  if (v is num) return v == 1;
  if (v is String) return num.tryParse(v.trim()) == 1;
  return false;
}

/// `new Date(created_at).toLocaleDateString('en-US', { year, month: 'short', day })`.
/// A missing date is `new Date(null)` — the epoch — and junk is "Invalid Date".
String adaDateCreated(Object? createdAt) {
  final DateTime? parsed;
  if (createdAt == null) {
    parsed = DateTime.fromMillisecondsSinceEpoch(0);
  } else if (createdAt is num) {
    parsed = DateTime.fromMillisecondsSinceEpoch(createdAt.toInt());
  } else {
    parsed = DateTime.tryParse('$createdAt');
  }
  if (parsed == null) return 'Invalid Date';
  return DateFormat('MMM d, y').format(parsed.toLocal());
}

/// One row of the widgets table, as `fetchAllAdaCompliance` maps it.
class AdaWidget {
  const AdaWidget({
    required this.id,
    required this.name,
    required this.url,
    required this.email,
    required this.status,
    required this.dateCreated,
  });

  final Object? id;
  final String? name;
  final String? url;
  final String? email;

  /// 'Active' | 'Inactive'.
  final String status;
  final String dateCreated;

  bool get active => status == 'Active';

  static String? _s(Object? v) => v == null ? null : '$v';

  factory AdaWidget.fromJson(Map<String, dynamic> item) => AdaWidget(
        id: item['id'],
        name: _s(item['ada_name']),
        url: _s(item['ada_website']),
        email: _s(item['ada_email']),
        // Shown translated (`status.tr`); compared in English.
        status: adaLooseOne(item['ada_status']) ? /*tr*/ 'Active' : /*tr*/ 'Inactive',
        dateCreated: adaDateCreated(item['created_at']),
      );

  /// `row[key]` for the table's sort and search.
  String? field(String key) => switch (key) {
        'name' => name,
        'url' => url,
        'status' => status,
        'dateCreated' => dateCreated,
        _ => null,
      };
}

class AdaListResult {
  const AdaListResult({required this.widgets, required this.projects});

  final List<AdaWidget> widgets;

  /// `response.data.projects` — handed to the modal, which never uses it.
  final Object? projects;
}

class AdaApi {
  AdaApi(this._api);

  final ApiClient _api;

  Future<AdaListResult> fetchAll() async {
    final data = await _api.get('/ada-compliances');
    // `response.data.adacompliances.map(...)` throws when it is missing.
    final list = data is Map ? data['adacompliances'] : null;
    if (list is! List) throw StateError('adacompliances missing');
    return AdaListResult(
      widgets: [for (final item in list) AdaWidget.fromJson(Map<String, dynamic>.from(item as Map))],
      projects: data['projects'],
    );
  }

  /// `response.data.adacompliance ?? response.data.data`.
  Future<Map<String, dynamic>?> fetchOne(Object id) async {
    final data = await _api.get('/ada-compliances/$id');
    if (data is! Map) return null;
    final w = data['adacompliance'] ?? data['data'];
    return w is Map ? Map<String, dynamic>.from(w) : null;
  }

  Future<void> create(Map<String, Object?> payload) => _api.post('/ada-compliances', body: payload);

  Future<void> update(Object id, Map<String, Object?> payload) => _api.put('/ada-compliances/$id', body: payload);

  Future<void> delete(Object id) => _api.delete('/ada-compliances/$id');

  Future<void> sendInstructions({required String email, required String installationCode}) =>
      _api.post('/ada-compliances/send-instructions', body: {'email': email, 'installation_code': installationCode});
}

final adaApiProvider = Provider<AdaApi>((ref) => AdaApi(ref.watch(apiClientProvider)));

/// The snippet code/[id]/page.jsx builds. A record without `ada_api_key`
/// prints `undefined`, as the template literal does.
String adaEmbedCode(Map<String, dynamic>? widget) {
  if (widget == null) return '';
  final key = widget.containsKey('ada_api_key') ? '${widget['ada_api_key']}' : 'undefined';
  return '<!-- Pixel Code for https://app.woxelo.com/ -->\n'
      '<script defer src="https://app.woxelo.com/ada-compliance/settings.js" data-widget="$key"></script>\n'
      '<!-- END Pixel Code -->';
}
