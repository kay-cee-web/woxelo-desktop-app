import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';

/// (components)/billing/tokenPurchaseApi.js: every call the buy-tokens sheet
/// makes (backend: TokenPurchaseController, Lemon Squeezy).
///
///   GET  /tokens/catalog                 → presets, discount tiers, limits, balance
///   POST /tokens/checkout   { amount }   → { reference, checkout_url, … }
///   GET  /tokens/purchases/{reference}   → { status: pending|paid|failed, tokens, balance }
///
/// The server recalculates the price on checkout — the figures the sheet shows
/// are a mirror of its tiers, never what gets charged.
///
/// The web file also loads lemon.js to show Lemon Squeezy's checkout as an
/// overlay. The desktop app has no embedded browser, so the checkout URL is
/// opened in the system browser instead (see buy_tokens_dialog.dart).
class TokenPurchaseApi {
  TokenPurchaseApi(this._api);

  final ApiClient _api;

  static const _log = '💳 [Tokens]';

  /// `data` out of the envelope, raising a 200 that says `success: false` (or
  /// `status: false`); accepts a bare body too.
  Future<Map<String, dynamic>?> _request(String label, Future<dynamic> Function() call, String fallback) async {
    try {
      final payload = await call();
      debugPrint('$_log $label $payload');
      if (payload is Map && (payload['success'] == false || payload['status'] == false)) {
        final m = payload['message'] ?? payload['error'];
        throw ApiException(m is String && m.trim().isNotEmpty ? m.trim() : fallback);
      }
      final data = payload is Map && payload['data'] is Map ? payload['data'] : payload;
      return data is Map ? Map<String, dynamic>.from(data) : null;
    } on ApiException catch (e) {
      debugPrint('$_log $label failed (${e.statusCode}) ${e.message}');
      rethrow;
    }
  }

  Future<Map<String, dynamic>?> fetchTokenCatalog() {
    final fallback = 'Could not load token prices.'.tr;
    return _request('GET /tokens/catalog', () => _api.get('/tokens/catalog', fallback: fallback), fallback);
  }

  Future<Map<String, dynamic>?> createTokenCheckout(int amount) {
    final fallback = 'Could not start checkout. Try again.'.tr;
    return _request('POST /tokens/checkout',
        () => _api.post('/tokens/checkout', body: {'amount': amount}, fallback: fallback), fallback);
  }

  Future<Map<String, dynamic>?> fetchTokenPurchase(String reference) {
    final fallback = 'Could not check the payment status.'.tr;
    return _request('GET /tokens/purchases/$reference',
        () => _api.get('/tokens/purchases/${Uri.encodeComponent(reference)}', fallback: fallback), fallback);
  }
}

final tokenPurchaseApiProvider = Provider<TokenPurchaseApi>((ref) => TokenPurchaseApi(ref.watch(apiClientProvider)));
