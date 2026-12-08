import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import 'app_user.dart';

/// Result of a call that starts a session.
typedef SessionStart = ({String token, AppUser? user});

/// The auth endpoints, as the web AuthContext calls them.
class AuthRepository {
  AuthRepository(this._api);

  final ApiClient _api;

  Future<AppUser> currentUser() async {
    final data = await _api.get('/user', fallback: 'Could not load your account.'.tr);
    if (data is! Map) throw const ApiException('Unexpected response from /user.');
    return AppUser.fromJson(Map<String, dynamic>.from(data));
  }

  /// POST /login → { token, user }.
  Future<SessionStart> login(String email, String password, {required bool remember}) async {
    final data = await _api.post(
      '/login',
      body: {'email': email, 'password': password, 'remember': remember},
      fallback: 'Login failed. Please check your credentials.'.tr,
    );
    final token = data is Map ? data['token']?.toString() : null;
    if (token == null || token.isEmpty) throw ApiException('Login failed: no session token was returned.'.tr);
    final user = data['user'] is Map ? AppUser.fromJson(Map<String, dynamic>.from(data['user'])) : null;
    return (token: token, user: user);
  }

  /// POST /register. Returns the new user's id, needed by the verify step.
  /// The backend puts the record under `last_created_user`, not `user`.
  Future<int?> register({
    required String name,
    required String email,
    required String password,
    required String licenseCode,
  }) async {
    final data = await _api.post(
      '/register',
      body: {'name': name, 'email': email, 'password': password, 'licensecode': licenseCode},
      fallback: 'Registration failed. Please try again.'.tr,
    );
    final created = data is Map ? data['last_created_user'] : null;
    return created is Map ? int.tryParse('${created['id']}') : null;
  }

  /// POST /update-verification-code → { user, token } on success.
  Future<SessionStart?> verifySignupCode({required String email, required String code, int? userId}) async {
    final data = await _api.post(
      '/update-verification-code',
      body: {'email': email, 'code': code, 'user_id': userId},
      fallback: 'Invalid verification code. Please try again.'.tr,
    );
    if (data is Map && data['token'] != null) {
      final user = data['user'] is Map ? AppUser.fromJson(Map<String, dynamic>.from(data['user'])) : null;
      return (token: data['token'].toString(), user: user);
    }
    return null;
  }

  Future<String?> resendVerificationEmail(String email) async {
    final data = await _api.post('/resend-verification-email',
        body: {'email': email}, fallback: 'Failed to resend the verification email.'.tr);
    return data is Map ? data['message']?.toString() : null;
  }

  Future<String?> forgotPassword(String email) async {
    final data = await _api.post('/forgot-password', body: {'email': email}, fallback: 'Failed to send the reset email.'.tr);
    return data is Map ? data['message']?.toString() : null;
  }

  Future<void> verifyResetCode(String email, String code) =>
      _api.post('/verify-reset-code', body: {'email': email, 'code': code}, fallback: 'Invalid verification code.'.tr);

  Future<void> resetPasswordWithCode({required String email, required String code, required String password}) =>
      _api.post(
        '/reset-password-with-code',
        body: {'email': email, 'code': code, 'password': password, 'password_confirmation': password},
        fallback: 'Password reset failed.'.tr,
      );
}

final authRepositoryProvider = Provider<AuthRepository>((ref) => AuthRepository(ref.watch(apiClientProvider)));
