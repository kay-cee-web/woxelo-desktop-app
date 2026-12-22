import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';

/// updatePassword and account deletion as the Settings panels call them from the
/// web AuthContext.
///
///   PUT /password-update/{userId}
///       {current_password, password, password_confirmation} → { message }
///   POST /account/deletion-code → { message }
///   DELETE /account {code, confirm: 'DELETE'} → { message }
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

  /// requestAccountDeletion: emails a code to the account's address.
  Future<void> requestAccountDeletion() async {
    await _api.post('/account/deletion-code', body: const <String, dynamic>{}, fallback: 'Could not send the code.'.tr);
  }

  /// confirmAccountDeletion: the code is what deletes the account. The caller
  /// is responsible for logging out afterwards.
  Future<void> confirmAccountDeletion(String code) async {
    await _api.delete('/account', body: {'code': code, 'confirm': 'DELETE'}, fallback: 'Could not delete account.'.tr);
  }
}

final accountApiProvider = Provider<AccountApi>((ref) => AccountApi(ref.watch(apiClientProvider)));
