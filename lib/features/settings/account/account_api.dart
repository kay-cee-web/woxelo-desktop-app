import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';

/// updatePassword / deleteAccount as the Settings panels call them from the
/// web AuthContext.
///
///   PUT /password-update/{userId}
///       {current_password, password, password_confirmation} → { message }
class AccountApi {
  AccountApi(this._api);

  final ApiClient _api;

  /// updatePassword(currentPassword, newPassword). Returns the success message.
  Future<String> updatePassword({
    required int? userId,
    required String currentPassword,
    required String newPassword,
  }) async {
    if (userId == null) throw ApiException('User ID not found. Please log in again.'.tr);
    final result = await _api.put(
      '/password-update/$userId',
      body: {
        'current_password': currentPassword,
        'password': newPassword,
        'password_confirmation': newPassword,
      },
      fallback: 'Failed to update password'.tr,
    );
    final message = result is Map ? result['message'] : null;
    return message is String && message.isNotEmpty ? message : 'Password updated successfully'.tr;
  }

  /// deleteAccount. DangerZonePanel.jsx destructures `deleteAccount` from
  /// useAuth(), but AuthContext never defines it and the backend has no
  /// account-deletion route the web calls, so on the web the confirm button
  /// always ends in an error toast. Kept as a seam for when the endpoint
  /// exists; until then it fails the same way, with a readable message.
  Future<void> deleteAccount() async {
    throw ApiException('Account deletion is not available yet. Please contact support.'.tr);
  }
}

final accountApiProvider = Provider<AccountApi>((ref) => AccountApi(ref.watch(apiClientProvider)));
