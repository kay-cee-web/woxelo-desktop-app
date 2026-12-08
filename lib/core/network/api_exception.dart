import 'package:dio/dio.dart';

import '../i18n/i18n.dart';

/// A failed API call, carrying the backend's own words where it sent any.
class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode, this.fieldErrors = const {}, this.body});

  final String message;
  final int? statusCode;

  /// The response body as it came (a 409 that hands back the record, say).
  final Object? body;

  /// Laravel 422 bodies: field name -> messages.
  final Map<String, List<String>> fieldErrors;

  bool get isUnauthorized => statusCode == 401;

  /// The web app treats 403/429 from AI endpoints as "out of tokens".
  bool get isQuota => statusCode == 429 || statusCode == 403;

  /// Builds a readable message from any Dio failure.
  ///
  /// Mirrors `formatValidationErrors` in the web AuthContext: a 422 names only
  /// its first failing field in `message`, so every field error is flattened
  /// into one line instead.
  factory ApiException.fromDio(DioException error, {String? fallback}) {
    fallback ??= 'Something went wrong. Please try again.'.tr;
    final response = error.response;
    if (response == null) {
      return ApiException(switch (error.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.receiveTimeout ||
        DioExceptionType.sendTimeout => 'The server took too long to respond. Check your connection and try again.'.tr,
        DioExceptionType.connectionError => 'Could not reach Woxelo. Check your internet connection.'.tr,
        _ => error.message ?? fallback,
      });
    }

    final body = response.data;
    final fieldErrors = <String, List<String>>{};
    String? message;

    if (body is Map) {
      final errors = body['errors'];
      if (errors is Map) {
        errors.forEach((key, value) {
          fieldErrors['$key'] = value is List ? value.map((e) => '$e').toList() : ['$value'];
        });
      }
      final raw = body['message'] ?? body['error'];
      if (raw is String && raw.trim().isNotEmpty) message = raw.trim();
    } else if (body is String && body.trim().isNotEmpty && !body.trimLeft().startsWith('<')) {
      message = body.trim();
    }

    // The server's own code or database talking (a missing class, an SQL error)
    // is no use to the person, and none of their business.
    if (message != null && _internal.hasMatch(message)) message = null;

    if (fieldErrors.isNotEmpty) {
      message = fieldErrors.values.expand((m) => m).join(' ');
    }

    return ApiException(
      message ?? (response.statusCode == 401 ? 'Your session has expired. Please sign in again.'.tr : fallback),
      statusCode: response.statusCode,
      fieldErrors: fieldErrors,
      body: body,
    );
  }

  static final _internal = RegExp(r'SQLSTATE|App\\|Illuminate\\|Undefined (variable|array key|property|index)|Call to (a member|undefined)|\bvendor/|\.php\b|Stack trace');

  @override
  String toString() => message;
}
