import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';

/// fetchResells / createResell / deleteResell in the web AuthContext.
///
///   GET    /resells?page=&per_page=15  → resells | data.data | data | resell_accounts
///   POST   /resells {email}            → { message }; may answer 200 with { error }
///   DELETE /resells/{id}               → { message }
typedef ResellRow = Map<String, dynamic>;

class ResellApi {
  ResellApi(this._api);

  final ApiClient _api;

  Future<List<ResellRow>> fetchAll({int page = 1}) async {
    final result = await _api.get('/resells',
        query: {'page': '$page', 'per_page': '15'}, fallback: 'Could not load resell accounts'.tr);
    Object? list;
    if (result is Map) {
      final data = result['data'];
      list = result['resells'] ?? (data is Map ? data['data'] : null) ?? data ?? result['resell_accounts'];
    }
    return list is List ? [for (final r in list) if (r is Map) Map<String, dynamic>.from(r)] : [];
  }

  /// Returns the success message.
  Future<String> invite(String email) async {
    final result = await _api.post('/resells', body: {'email': email.trim()}, fallback: 'Could not send invitation'.tr);
    // "You have reached the maximum number of resell allowed in your package"
    // arrives as a 200 with `error`.
    if (result is Map) {
      final error = result['error'];
      if (error != null && error != false && '$error'.isNotEmpty) throw ApiException('$error');
      final message = result['message'];
      if (message is String && message.isNotEmpty) return message;
    }
    return 'Invitation sent successfully'.tr;
  }

  Future<void> delete(Object id) async {
    await _api.delete('/resells/$id', fallback: 'Failed to remove resell account'.tr);
  }
}

final resellApiProvider = Provider<ResellApi>((ref) => ResellApi(ref.watch(apiClientProvider)));

/// status 1 → Active, 0 → Inactive, anything else → Pending.
bool resellIsActive(Object? status) => status == 1 || status == '1';
bool resellIsInactive(Object? status) => status == 0 || status == '0';
