import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Holds the API token.
///
/// The web app keeps it in localStorage and, when "Keep me signed in" is off,
/// drops it once the browser closes. The desktop equivalent: a remembered token
/// goes to the OS keychain (Windows Credential Manager, macOS Keychain, Linux
/// libsecret); a session-only token lives in memory and dies with the app.
class SessionStore {
  SessionStore([FlutterSecureStorage? storage])
      : _storage = storage ??
            const FlutterSecureStorage(
              // The data-protection keychain needs a signed app with a keychain
              // access group; the login keychain works for unsigned dev builds.
              mOptions: MacOsOptions(usesDataProtectionKeychain: false),
            );

  static const _tokenKey = 'woxelo_token';

  final FlutterSecureStorage _storage;
  String? _token;

  String? get token => _token;

  /// Loads a remembered token from the keychain. Call once at startup.
  Future<String?> restore() async {
    try {
      _token = await _storage.read(key: _tokenKey);
    } catch (e) {
      // A locked or unavailable keychain means signing in again, not a crash.
      debugPrint('[session] restore failed: $e');
      _token = null;
    }
    return _token;
  }

  Future<void> save(String token, {required bool remember}) async {
    _token = token;
    try {
      if (remember) {
        await _storage.write(key: _tokenKey, value: token);
      } else {
        await _storage.delete(key: _tokenKey);
      }
    } catch (e) {
      // Still signed in for this run; it just won't survive a restart.
      debugPrint('[session] save failed: $e');
    }
  }

  Future<void> clear() async {
    _token = null;
    try {
      await _storage.delete(key: _tokenKey);
    } catch (_) {}
  }
}

final sessionStoreProvider = Provider<SessionStore>((ref) => SessionStore());
