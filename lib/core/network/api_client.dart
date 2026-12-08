import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../storage/session_store.dart';
import 'api_exception.dart';

/// The one HTTP client for the Woxelo API — the desktop counterpart of
/// `src/lib/axios.js`: JSON in and out, Bearer token attached when present.
class ApiClient {
  ApiClient(this._session, {this.onUnauthorized})
      : dio = Dio(
          BaseOptions(
            baseUrl: AppConfig.apiBaseUrl,
            connectTimeout: const Duration(seconds: 20),
            receiveTimeout: const Duration(seconds: 60),
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
          ),
        ) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final token = _session.token;
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (error, handler) {
          // A rejected token on an authenticated call ends the session. The
          // auth endpoints themselves answer 401 for a wrong password, which
          // must not sign anyone out.
          final hadToken = error.requestOptions.headers.containsKey('Authorization');
          if (error.response?.statusCode == 401 && hadToken) onUnauthorized?.call();
          handler.next(error);
        },
      ),
    );
  }

  final SessionStore _session;

  /// Called when an authenticated request comes back 401.
  final void Function()? onUnauthorized;
  final Dio dio;

  Future<dynamic> get(String path, {Map<String, dynamic>? query, String? fallback}) =>
      _send(() => dio.get(path, queryParameters: query), fallback);

  Future<dynamic> post(String path, {Object? body, String? fallback}) =>
      _send(() => dio.post(path, data: body), fallback);

  Future<dynamic> put(String path, {Object? body, String? fallback}) =>
      _send(() => dio.put(path, data: body), fallback);

  Future<dynamic> delete(String path, {Object? body, String? fallback}) =>
      _send(() => dio.delete(path, data: body), fallback);

  Future<dynamic> _send(Future<Response<dynamic>> Function() call, String? fallback) async {
    try {
      final response = await call();
      final data = response.data;
      // Some endpoints answer 200 with { status: false, message }.
      if (data is Map && data['status'] == false && data['message'] is String) {
        throw ApiException(data['message'] as String, statusCode: response.statusCode);
      }
      return data;
    } on DioException catch (error) {
      throw ApiException.fromDio(error, fallback: fallback);
    }
  }
}

/// Set by the auth layer so a dead token anywhere signs the user out.
final unauthorizedHandlerProvider = Provider<void Function()>((ref) => () {});

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(
    ref.watch(sessionStoreProvider),
    onUnauthorized: () => ref.read(unauthorizedHandlerProvider)(),
  );
});
