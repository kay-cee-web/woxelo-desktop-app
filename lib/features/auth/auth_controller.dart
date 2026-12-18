import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/storage/session_store.dart';
import 'data/app_user.dart';
import 'data/auth_repository.dart';

/// Session state: `AsyncLoading` while the stored token is checked at launch,
/// then `AsyncData(user)` when signed in or `AsyncData(null)` when signed out.
class AuthController extends AsyncNotifier<AppUser?> {
  AuthRepository get _repo => ref.read(authRepositoryProvider);
  SessionStore get _session => ref.read(sessionStoreProvider);

  @override
  Future<AppUser?> build() async {
    final token = await _session.restore();
    if (token == null) return null;
    try {
      return await _repo.currentUser();
    } on ApiException catch (e) {
      debugPrint('[session] launch check failed (unauthorized: ${e.isUnauthorized}): ${e.message}');
      if (e.isUnauthorized) {
        await _session.clear();
        return null;
      }
      // Offline at launch: keep the token, ask again on the next refresh.
      rethrow;
    }
  }

  Future<void> login(String email, String password, {required bool remember}) async {
    final start = await _repo.login(email, password, remember: remember);
    await _startSession(start, remember: remember);
  }

  /// Finishes signup. Returns false when the backend verified the code but did
  /// not hand back a session, so the person must sign in themselves.
  Future<bool> verifySignupCode({required String email, required String code, int? userId}) async {
    final start = await _repo.verifySignupCode(email: email, code: code, userId: userId);
    if (start == null) return false;
    await _startSession(start, remember: true);
    return true;
  }

  Future<void> _startSession(SessionStart start, {required bool remember}) async {
    await _session.save(start.token, remember: remember);
    var user = start.user;
    // The login payload may lack package_id; /user is the serialiser known to
    // carry it, so top up from there (same rule as the web login()).
    if (user == null || !user.hasPackageId) {
      try {
        user = await _repo.currentUser();
      } on ApiException {
        // The token is good; the profile will load on the next refresh.
      }
    }
    state = AsyncData(user ?? const AppUser(id: null, name: '', email: ''));
  }

  Future<void> refreshUser() async {
    try {
      state = AsyncData(await _repo.currentUser());
    } on ApiException catch (e) {
      if (e.isUnauthorized) await sessionExpired();
    }
  }

  Future<void> logout() async {
    await _session.clear();
    state = const AsyncData(null);
  }

  /// Called by the API client when a token is rejected mid-session.
  Future<void> sessionExpired() async {
    if (state.value == null) return;
    await logout();
  }
}

final authControllerProvider = AsyncNotifierProvider<AuthController, AppUser?>(AuthController.new);
