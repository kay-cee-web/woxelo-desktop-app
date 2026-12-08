import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/navigation/app_links.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';

/// (components)/billing/plansApi.js: every call the Plans & Billing tab makes
/// for plan payments (backend: PlanController / PlanBillingService, Lemon
/// Squeezy), plus the two AuthContext calls the tab uses (`fetchPackage`,
/// `applyPromotionCode`).
///
///   GET  /plans                        → { first_payment_eligible, current, currency, plans[] }
///   GET  /plans/current                → current subscription or null
///   POST /plans/checkout {package_id}  → { changed, checkout_url, subscription }
///   GET  /plans/purchases/{reference}  → one purchase; poll until status == 'active'
///   POST /plans/cancel                 → stops renewal; plan works until ends_at
///   POST /plans/resume                 → undoes a cancel before ends_at
///   GET  /plans/portal                 → Lemon Squeezy billing links (24 h)
///   GET  /package                      → { data: package }
///   POST /apply-promotion-code {code}  → { message, data: package }
///
/// The shape of a non-null `current` subscription has not been seen yet, so
/// readers of it are defensive. Errors carry the HTTP status and the backend's
/// own message, unchanged ("422: …").
class PlansApi {
  PlansApi(this._api);

  final ApiClient _api;

  static const _log = '📦 [Plans]';

  Future<dynamic> _request(String label, Future<dynamic> Function() call, String fallback,
      {bool keepEnvelope = false}) async {
    try {
      final payload = await call();
      debugPrint('$_log $label $payload');
      if (payload is Map && (payload['success'] == false || payload['status'] == false)) {
        final m = payload['message'] ?? payload['error'];
        throw ApiException(m is String && m.trim().isNotEmpty ? m.trim() : fallback);
      }
      if (keepEnvelope) return payload;
      return payload is Map && payload.containsKey('data') ? payload['data'] : payload;
    } on ApiException catch (e) {
      final status = e.statusCode;
      debugPrint('$_log $label failed ($status) ${e.message}');
      // plansApi prefixes HTTP failures with their status; a 200 that says
      // `success: false` is not an HTTP failure and keeps its bare message.
      if (status != null && status >= 400) {
        throw ApiException('$status: ${e.message}', statusCode: status, fieldErrors: e.fieldErrors);
      }
      rethrow;
    }
  }

  /// fetchPlans. Null when the answer carries no `plans` list.
  Future<PlanCatalog?> fetchPlans() async {
    final data = await _request('GET /plans', () => _api.get('/plans', fallback: 'Could not load plans.'.tr),
        'Could not load plans.'.tr);
    return data is Map && data['plans'] is List ? PlanCatalog(Map<String, dynamic>.from(data)) : null;
  }

  Future<Map<String, dynamic>?> fetchCurrentPlan() async {
    final data = await _request('GET /plans/current',
        () => _api.get('/plans/current', fallback: 'Could not load your plan.'.tr), 'Could not load your plan.'.tr);
    return data is Map ? Map<String, dynamic>.from(data) : null;
  }

  /// Returns the full envelope so the caller gets `message` alongside `data`.
  Future<Map<String, dynamic>> createPlanCheckout(Object packageId) async {
    final fallback = 'Could not start checkout. Try again.'.tr;
    final env = await _request('POST /plans/checkout',
        () => _api.post('/plans/checkout', body: {'package_id': packageId}, fallback: fallback), fallback,
        keepEnvelope: true);
    return env is Map ? Map<String, dynamic>.from(env) : {};
  }

  Future<Map<String, dynamic>?> fetchPlanPurchase(String reference) async {
    final fallback = 'Could not check the payment status.'.tr;
    final data = await _request('GET /plans/purchases/$reference',
        () => _api.get('/plans/purchases/${Uri.encodeComponent(reference)}', fallback: fallback), fallback);
    return data is Map ? Map<String, dynamic>.from(data) : null;
  }

  Future<Map<String, dynamic>> cancelPlan() async {
    final fallback = 'Could not cancel the plan.'.tr;
    final env = await _request('POST /plans/cancel', () => _api.post('/plans/cancel', fallback: fallback), fallback,
        keepEnvelope: true);
    return env is Map ? Map<String, dynamic>.from(env) : {};
  }

  Future<Map<String, dynamic>> resumePlan() async {
    final fallback = 'Could not resume the plan.'.tr;
    final env = await _request('POST /plans/resume', () => _api.post('/plans/resume', fallback: fallback), fallback,
        keepEnvelope: true);
    return env is Map ? Map<String, dynamic>.from(env) : {};
  }

  Future<Map<String, dynamic>?> fetchBillingPortal() async {
    final fallback = 'Could not open billing.'.tr;
    final data =
        await _request('GET /plans/portal', () => _api.get('/plans/portal', fallback: fallback), fallback);
    return data is Map ? Map<String, dynamic>.from(data) : null;
  }

  /// One poll of [waitForPlanActive]: true when active, false when still
  /// pending (or the lookup failed transiently). Throws if the purchase failed.
  Future<bool> checkPlanActive(String reference) async {
    try {
      final purchase = await fetchPlanPurchase(reference);
      final status = purchase?['status'];
      if (status == 'active') return true;
      if (status == 'failed') throw const PlanPaymentFailed();
    } on ApiException {
      // A transient lookup error shouldn't stop the wait — try again.
    }
    return false;
  }

  /// waitForPlanActive: polls a purchase until the webhook activates it.
  /// Resolves true when active, false if it is still pending after [tries].
  /// Throws [PlanPaymentFailed] if the purchase ends up failed.
  Future<bool> waitForPlanActive(String reference,
      {int tries = 20, Duration interval = const Duration(milliseconds: 1500)}) async {
    for (var i = 0; i < tries; i++) {
      if (await checkPlanActive(reference)) return true;
      await Future<void>.delayed(interval);
    }
    return false;
  }

  // ── AuthContext ────────────────────────────────────────────────────────────

  /// AuthContext.fetchPackage: GET /package → `data`.
  Future<Map<String, dynamic>?> fetchPackage() async {
    final result = await _api.get('/package', fallback: 'Failed to fetch package'.tr);
    final data = result is Map ? result['data'] : null;
    return data is Map ? Map<String, dynamic>.from(data) : null;
  }

  /// AuthContext.applyPromotionCode: POST /apply-promotion-code {code}. On
  /// success the backend returns the new package (same shape as /package).
  Future<({Map<String, dynamic>? data, String message})> applyPromotionCode(String code) async {
    if (code.trim().isEmpty) throw ApiException('Please enter a license code.'.tr);
    final fallback = 'Failed to apply code'.tr;
    dynamic result;
    try {
      result = await _api.post('/apply-promotion-code', body: {'code': code.trim()}, fallback: fallback);
    } on ApiException catch (e) {
      throw ApiException(
        e.message == fallback && e.statusCode != null ? '$fallback (${e.statusCode})' : e.message,
        statusCode: e.statusCode,
      );
    }
    if (result is Map) {
      final error = result['error'];
      if (result['success'] == false || (error != null && error != false && error != '')) {
        final m = error is String && error.isNotEmpty ? error : result['message'];
        throw ApiException(m is String && m.isNotEmpty ? m : 'Could not apply license code.'.tr);
      }
    }
    final data = result is Map ? result['data'] : null;
    final message = result is Map ? result['message'] : null;
    return (
      data: data is Map && data.isNotEmpty ? Map<String, dynamic>.from(data) : null,
      message: message is String && message.isNotEmpty ? message : 'License code applied successfully.'.tr,
    );
  }
}

final plansApiProvider = Provider<PlansApi>((ref) => PlansApi(ref.watch(apiClientProvider)));

class PlanPaymentFailed implements Exception {
  const PlanPaymentFailed();

  String get message => 'The payment did not go through.'.tr;

  @override
  String toString() => message;
}

/// GET /plans `data`.
class PlanCatalog {
  PlanCatalog(this.raw)
      : plans = [
          for (final p in raw['plans'] as List)
            if (p is Map) ApiPlan(Map<String, dynamic>.from(p)),
        ];

  final Map<String, dynamic> raw;
  final List<ApiPlan> plans;

  bool get firstPaymentEligible => _truthy(raw['first_payment_eligible']);

  /// The current subscription, if any.
  Map<String, dynamic>? get current {
    final c = raw['current'];
    return c is Map ? Map<String, dynamic>.from(c) : null;
  }

  ApiPlan? get currentPlan {
    for (final p in plans) {
      if (p.isCurrent) return p;
    }
    return null;
  }

  /// apiPlanFor: the backend plan for a column on a billing period.
  ApiPlan? planFor(String tierId, String period) {
    for (final p in plans) {
      if (p.tier == tierId && p.billingPeriod == period) return p;
    }
    return null;
  }
}

/// One entry of GET /plans `plans`.
class ApiPlan {
  const ApiPlan(this.raw);

  final Map<String, dynamic> raw;

  Object? get id => raw['id'];
  String get name => '${raw['name'] ?? ''}';

  /// monthly | yearly | lifetime
  String? get billingPeriod => raw['billing_period'] is String ? raw['billing_period'] as String : null;
  bool get isCurrent => _truthy(raw['is_current']);
  num get price => num.tryParse('${raw['price']}') ?? double.nan;
  num get firstPayment => num.tryParse('${raw['first_payment']}') ?? double.nan;
  num get firstPaymentDiscount => num.tryParse('${raw['first_payment_discount']}') ?? 0;

  Map<String, dynamic>? get limits {
    final l = raw['limits'];
    return l is Map ? Map<String, dynamic>.from(l) : null;
  }

  /// tierOf: the column id for a backend plan, "Starter Monthly" → "starter".
  String get tier {
    final words = name.trim().split(RegExp(r'\s+'));
    return words.first.toLowerCase();
  }
}

bool _truthy(Object? v) => v != null && v != false && v != 0 && v != '' && v != '0';

// ── Reading a subscription defensively ───────────────────────────────────────

/// True when renewal has been stopped but the plan still runs to ends_at.
bool isCancelled(Map<String, dynamic>? sub) =>
    sub != null && (sub['cancelled'] == true || sub['status'] == 'cancelled');

/// The date the plan next renews, or ends if cancelled.
String? subscriptionDate(Map<String, dynamic>? sub) {
  String? s(Object? v) => v is String && v.isNotEmpty ? v : null;
  if (isCancelled(sub)) return s(sub?['ends_at']);
  return s(sub?['renews_at']) ?? s(sub?['ends_at']);
}

/// Billing period of the current subscription, from it or its package.
String? subscriptionPeriod(Map<String, dynamic>? sub) {
  final p = sub?['billing_period'];
  if (p is String && p.isNotEmpty) return p;
  final pkg = sub?['package'];
  final pp = pkg is Map ? pkg['billing_period'] : null;
  return pp is String && pp.isNotEmpty ? pp : null;
}

/// Opens a payment page (checkout, billing portal) in the system browser: the
/// desktop app has no embedded browser for Lemon Squeezy's overlay. A provider
/// so tests can record the URL instead of launching anything.
final openExternalUrlProvider = Provider<Future<bool> Function(String url)>((ref) => AppLinks.openExternal);
