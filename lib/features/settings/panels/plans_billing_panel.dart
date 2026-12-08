import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart' show showToast;
import '../../../core/widgets/hoverable.dart';
import '../../auth/auth_controller.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, twText;
import '../../shell/data/shell_data.dart' show tokenBalanceProvider;
import '../../shell/package_flags.dart';
import '../account/license_code_box.dart';
import '../billing/billing_buttons.dart';
import '../billing/buy_tokens_dialog.dart';
import '../billing/plans_api.dart';
import '../billing/plans_config.dart';
import '../billing/subscription_header.dart';
import '../settings_shared.dart';

/// (components)/settings/PlansBillingPanel.jsx: the "Plans & Billing" tab.
///
///  1. Fetches the user's current package (/package) and renders the "Current
///     Subscription" header (SubscriptionHeader).
///  2. Renders the plan comparison table from plans_config. The "Free" column
///     is shown ONLY while the user is on the Free plan.
///  3. Lets the user redeem a license code (/apply-promotion-code). The redeem
///     box appears after "Upgrade plan".tr in the header and auto-hides after 5
///     minutes if nothing is done.
///  4. Plan payments (GET /plans, POST /plans/checkout): prices, limits, the
///     current plan and the first-payment discount come from the API. A plan's
///     button opens Lemon Squeezy's checkout, or switches a monthly/yearly plan
///     in place when the backend says `changed`.
///  5. "Manage plan".tr card for monthly/yearly subscriptions: cancel, resume and
///     the Lemon Squeezy billing portal.
///
/// If GET /plans fails, the table falls back to plans_config and the plan
/// buttons fall back to the license-code box.
///
/// Desktop: the web shows Lemon Squeezy's checkout as an in-page overlay and
/// learns about the payment from its `Checkout.Success` event. The desktop app
/// has no embedded browser, so the checkout URL (and the billing portal) open
/// in the system browser with `AppLinks.openExternal` (via
/// [openExternalUrlProvider]), and the panel polls the purchase until the
/// webhook activates it.
class PlansBillingPanel extends ConsumerStatefulWidget {
  const PlansBillingPanel({super.key});

  @override
  ConsumerState<PlansBillingPanel> createState() => _PlansBillingPanelState();
}

/// Auto-hide the license-code box after 5 minutes of inactivity.
const _codeBoxTimeout = Duration(minutes: 5);

/// How often, and for how long, an external checkout is watched.
const _paymentPollEvery = Duration(seconds: 3);
const _paymentPollLimit = Duration(minutes: 10);

/// Strip HTML tags from a package description string.
String _stripHtml(Object? html) => '${html ?? ''}'.replaceAll(RegExp(r'<[^>]*>'), '').trim();

/// Format an ISO date as e.g. "28th December 2024".
String formatPlanDate(Object? iso) {
  if (iso == null || iso == '') return '—';
  final d = DateTime.tryParse('$iso')?.toLocal();
  if (d == null) return '—';
  final day = d.day;
  // The web's "28th December 2024" is English-only: other languages get
  // their own long date ("28 décembre 2024").
  if (Translations.code != 'en') return DateFormat('d MMMM y').format(d);
  final j = day % 10, k = day % 100;
  final suffix = j == 1 && k != 11
      ? 'st'
      : j == 2 && k != 12
          ? 'nd'
          : j == 3 && k != 13
              ? 'rd'
              : 'th';
  return '$day$suffix ${DateFormat('MMMM').format(d)} ${d.year}';
}

String _formatMoney(num n) =>
    NumberFormat(n == n.truncate() ? '#,##0' : '#,##0.00', 'en_US').format(n);

typedef PlanPrice = ({String amount, String? strike, String unit, String? note});

/// Price display for a plan on the selected billing period, matching the
/// Woxelo landing page: monthly leads with the discounted first month (regular
/// price struck through), yearly shows the per-month figure of the yearly
/// total. With an API plan its prices win, and the first-month discount only
/// shows while the account is still eligible for it.
PlanPrice priceFor(PlanColumn plan, String billing, ApiPlan? apiPlan, bool firstPaymentEligible) {
  if (plan.priceMonthly == 0) return (amount: r'$0', strike: null, unit: '/month'.tr, note: null);
  if (apiPlan != null) {
    final price = apiPlan.price;
    if (billing == 'lifetime') return (amount: '\$${_formatMoney(price)}', strike: null, unit: 'lifetime'.tr, note: null);
    if (billing == 'yearly') {
      return (
        amount: '\$${(price / 12).toStringAsFixed(2)}',
        strike: null,
        unit: '/mo'.tr,
        note: 'Billed annually ({price}/yr) · Save 20%'.trf({'price': '\$${_formatMoney(price)}'}),
      );
    }
    final first = apiPlan.firstPayment;
    if (firstPaymentEligible && apiPlan.firstPaymentDiscount > 0 && first < price) {
      return (
        amount: '\$${_formatMoney(first)}',
        strike: '\$${_formatMoney(price)}',
        unit: '/ 1st mo'.tr,
        note: '{percent}% off first month, then {price}/mo'
            .trf({'percent': jsNumber(apiPlan.firstPaymentDiscount), 'price': '\$${_formatMoney(price)}'}),
      );
    }
    return (amount: '\$${_formatMoney(price)}', strike: null, unit: '/month'.tr, note: null);
  }
  if (billing == 'lifetime') {
    return (amount: '\$${_formatMoney(plan.priceLifetime ?? 0)}', strike: null, unit: 'lifetime'.tr, note: null);
  }
  if (billing == 'yearly') {
    return (
      amount: '\$${(plan.priceYearly / 12).toStringAsFixed(2)}',
      strike: null,
      unit: '/mo'.tr,
      note: 'Billed annually ({price}/yr) · Save 20%'.trf({'price': '\$${_formatMoney(plan.priceYearly)}'}),
    );
  }
  if (plan.priceFirstMonth != null) {
    return (
      amount: '\$${_formatMoney(plan.priceFirstMonth!)}',
      strike: '\$${_formatMoney(plan.priceMonthly)}',
      unit: '/ 1st mo'.tr,
      note: '{percent}% off first month, then {price}/mo'.trf({'percent': 50, 'price': '\$${_formatMoney(plan.priceMonthly)}'}),
    );
  }
  return (amount: '\$${_formatMoney(plan.priceMonthly)}', strike: null, unit: '/month'.tr, note: null);
}

String? _nonEmpty(Object? v) {
  final s = v?.toString();
  return s == null || s.isEmpty ? null : s;
}

class _PlansBillingPanelState extends ConsumerState<PlansBillingPanel> {
  Map<String, dynamic>? _pkg;
  String _billing = 'monthly';

  // License-code redemption
  bool _showCodeBox = false;
  final _code = TextEditingController();
  bool _applying = false;
  Timer? _hideTimer;

  // Plan payments (GET /plans)
  PlanCatalog? _catalog;
  Object? _busyPlanId; // package id being checked out
  String? _manageBusy; // cancel | resume | portal
  bool _confirmCancel = false;
  bool _periodSynced = false;

  Timer? _paymentTimer;
  int _paymentWatch = 0;

  PlansApi get _api => ref.read(plansApiProvider);

  void _success(String msg) {
    if (mounted) showToast(context, msg);
  }

  void _error(String? msg) {
    if (mounted) showToast(context, msg == null || msg.isEmpty ? 'Something went wrong.'.tr : msg, error: true);
  }

  @override
  void initState() {
    super.initState();
    _loadPackage();
    _loadCatalog();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _paymentTimer?.cancel();
    _code.dispose();
    super.dispose();
  }

  // ── Loading ────────────────────────────────────────────────────────────────

  Future<void> _loadPackage() async {
    try {
      final data = await _api.fetchPackage();
      if (mounted) setState(() => _pkg = data);
    } on ApiException catch (e) {
      debugPrint('[fetchPackage] Error: ${e.message}');
    }
  }

  Future<void> _loadCatalog() async {
    try {
      final data = await _api.fetchPlans();
      if (!mounted) return;
      setState(() {
        _catalog = data;
        // Open the pill on the period the account is billed on, once.
        final period = data?.currentPlan?.billingPeriod;
        if (!_periodSynced && period != null) {
          _periodSynced = true;
          _billing = period;
        }
      });
    } on ApiException catch (e) {
      _error(e.message);
    }
  }

  /// announcePlanChanged: /user's package_name is read again (the header's
  /// plan name and everything else that shows the plan follow).
  void _announcePlanChanged() {
    ref.read(authControllerProvider.notifier).refreshUser();
    ref.invalidate(packageFlagsProvider);
  }

  /// Reload everything that shows the plan or token balance.
  Future<void> _refreshAfterPlanChange() async {
    await _loadCatalog();
    await _loadPackage();
    if (!mounted) return;
    _announcePlanChanged();
    // announceTokensChanged
    ref.invalidate(tokenBalanceProvider);
  }

  // ── Choose a plan ──────────────────────────────────────────────────────────

  /// Watches a purchase opened in the browser until the webhook activates it.
  /// Stands in for the overlay's `Checkout.Success` event + waitForPlanActive.
  void _watchPayment(String reference) {
    _paymentTimer?.cancel();
    final watch = ++_paymentWatch;
    final started = DateTime.now();
    Future<void> tick() async {
      try {
        final active = await _api.checkPlanActive(reference);
        if (!mounted || watch != _paymentWatch) return;
        if (active) {
          _success('You’re on the new plan.'.tr);
          await _refreshAfterPlanChange();
          return;
        }
      } on PlanPaymentFailed catch (e) {
        if (mounted && watch == _paymentWatch) _error(e.message);
        return;
      }
      if (DateTime.now().difference(started) > _paymentPollLimit) return;
      _paymentTimer = Timer(_paymentPollEvery, tick);
    }

    _paymentTimer = Timer(_paymentPollEvery, tick);
  }

  Future<void> _choosePlan(ApiPlan apiPlan) async {
    if (_busyPlanId != null) return;
    setState(() => _busyPlanId = apiPlan.id ?? '');
    try {
      final envelope = await _api.createPlanCheckout(apiPlan.id ?? '');
      final data = envelope['data'] is Map ? envelope['data'] as Map : const {};
      final message = _nonEmpty(envelope['message']);
      final changed = data['changed'];
      if (changed != null && changed != false) {
        _success(message ?? 'Your plan has been changed.'.tr);
        await _refreshAfterPlanChange();
        return;
      }
      final checkoutUrl = _nonEmpty(data['checkout_url']);
      if (checkoutUrl == null) {
        _error(message ?? 'The checkout link is missing from the response.'.tr);
        return;
      }
      await ref.read(openExternalUrlProvider)(checkoutUrl);
      _success('Complete payment in your browser. Your plan updates here as soon as it goes through.'.tr);
      final sub = data['subscription'];
      final reference = sub is Map ? _nonEmpty(sub['reference']) : null;
      if (reference != null) _watchPayment(reference);
    } on ApiException catch (e) {
      _error(e.message);
    } finally {
      if (mounted) setState(() => _busyPlanId = null);
    }
  }

  // ── Manage plan ────────────────────────────────────────────────────────────

  Future<void> _cancel() async {
    setState(() => _manageBusy = 'cancel');
    try {
      final envelope = await _api.cancelPlan();
      _success(_nonEmpty(envelope['message']) ?? 'Your plan won’t renew.'.tr);
      if (mounted) setState(() => _confirmCancel = false);
      await _loadCatalog();
    } on ApiException catch (e) {
      _error(e.message);
    } finally {
      if (mounted) setState(() => _manageBusy = null);
    }
  }

  Future<void> _resume() async {
    setState(() => _manageBusy = 'resume');
    try {
      final envelope = await _api.resumePlan();
      _success(_nonEmpty(envelope['message']) ?? 'Your plan will renew again.'.tr);
      await _loadCatalog();
    } on ApiException catch (e) {
      _error(e.message);
    } finally {
      if (mounted) setState(() => _manageBusy = null);
    }
  }

  Future<void> _openBillingPortal() async {
    setState(() => _manageBusy = 'portal');
    try {
      final data = await _api.fetchBillingPortal();
      final url = _nonEmpty(data?['portal_url']) ?? _nonEmpty(data?['customer_portal']) ?? _nonEmpty(data?['url']);
      if (url == null) throw ApiException('The billing link is missing from the response.'.tr);
      await ref.read(openExternalUrlProvider)(url);
    } on ApiException catch (e) {
      _error(e.message);
    } finally {
      if (mounted) setState(() => _manageBusy = null);
    }
  }

  // ── License-code box show / hide ───────────────────────────────────────────

  void _hideCodeBox() {
    _hideTimer?.cancel();
    setState(() => _showCodeBox = false);
  }

  void _revealCodeBox() {
    setState(() => _showCodeBox = true);
    _hideTimer?.cancel();
    _hideTimer = Timer(_codeBoxTimeout, () {
      debugPrint('⌛ [Plans] License code box auto-hidden after 5 min');
      if (mounted) setState(() => _showCodeBox = false);
    });
  }

  Future<void> _applyCode() async {
    final code = _code.text.trim();
    if (code.isEmpty) return _error('Please enter a license code.'.tr);
    setState(() => _applying = true);
    try {
      final result = await _api.applyPromotionCode(code);
      _success(result.message);
      // Reflect the new plan in the header: the returned package, or /package.
      if (result.data != null) {
        if (mounted) setState(() => _pkg = result.data);
      } else {
        await _loadPackage();
      }
      if (!mounted) return;
      // A license code changes the plan too, so /user's package_name is read again.
      _announcePlanChanged();
      _code.clear();
      _hideCodeBox();
    } on ApiException catch (e) {
      _error(e.message);
    } finally {
      if (mounted) setState(() => _applying = false);
    }
  }

  void _openBuyTokens() => showBuyTokensDialog(
        context,
        tone: 'blue',
        onPurchased: (_, _) => _success('Tokens added to your workspace.'.tr),
      );

  // ── UI ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authControllerProvider).value;
    final catalog = _catalog;
    final apiCurrent = catalog?.currentPlan;
    final currentSub = catalog?.current;
    final firstPaymentEligible = catalog?.firstPaymentEligible ?? false;

    // The plan is `package_name` from GET /user; the others only cover an
    // account without one (useUserPlanName).
    final planName = _nonEmpty(user?.packageName) ?? _nonEmpty(apiCurrent?.name) ?? _nonEmpty(_pkg?['name']) ?? 'Free';
    final registered = formatPlanDate(_pkg?['created_at'] ?? user?.raw['created_at']);
    final detail = _stripHtml(_pkg?['description']);

    // Is the user currently on the Free plan? (controls the Free column)
    final isFreePlan = apiCurrent == null && planName.toLowerCase().contains('free');

    // Renews: from the subscription when there is one. Accounts without one
    // (license codes) keep the "Lifetime" label.
    final String renews;
    if (apiCurrent?.billingPeriod == 'lifetime') {
      renews = 'Lifetime'.tr;
    } else if (currentSub != null) {
      final date = formatPlanDate(subscriptionDate(currentSub));
      renews = isCancelled(currentSub) ? 'Ends {date}'.trf({'date': date}) : date;
    } else {
      renews = isFreePlan ? '—' : 'Lifetime'.tr;
    }

    // Which comparison column, if any, matches the current plan (highlighted).
    // With a paid plan, only on the billing period it's on.
    String? currentPlanId;
    if (apiCurrent != null) {
      currentPlanId = apiCurrent.billingPeriod == _billing ? apiCurrent.tier : null;
    } else {
      for (final p in plans) {
        if (p.name.toLowerCase() == planName.toLowerCase()) currentPlanId = p.id;
      }
    }

    final showManage = currentSub != null && apiCurrent != null && apiCurrent.billingPeriod != 'lifetime';
    final visiblePlans = [for (final p in plans) if (p.id != 'free' || isFreePlan) p];

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SubscriptionHeader(
        planName: planName,
        registered: registered,
        renews: renews,
        detail: detail,
        email: user?.email,
        onUpgrade: _revealCodeBox,
        onBuyTokens: _openBuyTokens,
      ),
      if (_showCodeBox) ...[
        const SizedBox(height: 32),
        LicenseCodeBox(controller: _code, onApply: _applyCode, onClose: _hideCodeBox, applying: _applying),
      ],
      if (showManage) ...[
        const SizedBox(height: 32),
        _manageCard(apiCurrent, currentSub),
      ],
      const SizedBox(height: 32),
      Center(child: _billingPill(catalog == null || firstPaymentEligible)),
      // -mb-4 on the pill: 16px to the table instead of 32.
      const SizedBox(height: 16),
      _table(visiblePlans, currentPlanId, isFreePlan, catalog, apiCurrent, firstPaymentEligible),
      const SizedBox(height: 16),
      _footnote(),
    ]);
  }

  Widget _manageCard(ApiPlan apiCurrent, Map<String, dynamic> currentSub) {
    final dark = context.isDark;
    final sm = MediaQuery.sizeOf(context).width >= 640;
    final cancelled = isCancelled(currentSub);
    final busy = _manageBusy != null;
    final date = formatPlanDate(subscriptionDate(currentSub));

    final text = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Manage plan'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
      Text(
        cancelled
            ? 'Your {plan} plan won’t renew. It keeps working until {date}.'.trf({'plan': apiCurrent.name, 'date': date})
            : currentSub['status'] == 'past_due'
                ? 'Your last payment failed. Lemon Squeezy will retry — update your card in Billing & invoices.'.tr
                : '{plan} renews on {date}.'.trf({'plan': apiCurrent.name, 'date': date}),
        style: twText(12, color: dark ? Tw.gray400 : Tw.gray500),
      ),
      if (_confirmCancel && !cancelled) ...[
        const SizedBox(height: 8),
        Text(
          'Stop renewal? Your plan keeps working until the end of the paid period, then moves to Free. '
          'Sites and apps stay live.'.tr,
          style: twText(12, weight: FontWeight.w500, color: dark ? Tw.gray200 : Tw.gray700),
        ),
      ],
    ]);

    final buttons = <Widget>[
      if (cancelled)
        BillingButton(label: 'Resume plan'.tr, busy: _manageBusy == 'resume', onTap: busy ? null : _resume)
      else if (_confirmCancel) ...[
        BillingButton(
            label: 'Keep plan'.tr, outline: true, onTap: busy ? null : () => setState(() => _confirmCancel = false)),
        BillingButton(
          label: 'Yes, cancel renewal'.tr,
          busy: _manageBusy == 'cancel',
          color: Tw.red600,
          hoverColor: Tw.red700,
          onTap: busy ? null : _cancel,
        ),
      ] else
        BillingButton(label: 'Cancel plan'.tr, outline: true, onTap: busy ? null : () => setState(() => _confirmCancel = true)),
      BillingButton(
        label: 'Billing & invoices'.tr,
        outline: true,
        icon: LucideIcons.creditCard,
        busy: _manageBusy == 'portal',
        onTap: busy ? null : _openBillingPortal,
      ),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      decoration: settingsCardDecoration(context),
      child: sm
          ? Row(children: [
              Expanded(child: text),
              const SizedBox(width: 16),
              for (final (i, b) in buttons.indexed) ...[if (i > 0) const SizedBox(width: 8), b],
            ])
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              text,
              const SizedBox(height: 16),
              for (final (i, b) in buttons.indexed) ...[if (i > 0) const SizedBox(height: 8), b],
            ]),
    );
  }

  Widget _billingPill(bool showFirstMonthNote) {
    final dark = context.isDark;
    final options = [
      // The first-month note hides once the API says the account has used it.
      ('monthly', 'Monthly'.tr, showFirstMonthNote ? '50% off 1st mo'.tr : null),
      ('yearly', 'Yearly'.tr, 'save 20%'.tr),
      ('lifetime', 'Lifetime'.tr, null),
    ];
    return Semantics(
      label: 'Billing period'.tr,
      container: true,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: dark ? Tw.gray800 : Tw.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
          boxShadow: Tw.shadowSm,
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (i, (id, label, note)) in options.indexed) ...[
            if (i > 0) const SizedBox(width: 4),
            Flexible(
              child: Semantics(
                button: true,
                selected: _billing == id,
                child: Hoverable(
                  onTap: () => setState(() => _billing = id),
                  builder: (hover) {
                    final active = _billing == id;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      decoration: BoxDecoration(
                        color: active ? Tw.primary600 : null,
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: active ? Tw.shadowSm : null,
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Flexible(
                          child: Text(label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: twText(14,
                                  weight: FontWeight.w600,
                                  color: active
                                      ? Tw.white
                                      : hover
                                          ? (dark ? Tw.white : Tw.gray900)
                                          : (dark ? Tw.gray300 : Tw.gray600))),
                        ),
                        if (note != null) ...[
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(note,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: twText(12,
                                    weight: FontWeight.w600,
                                    color: active
                                        ? Tw.white.withValues(alpha: .9)
                                        : (dark ? const Color(0xFF4ADE80) : const Color(0xFF16A34A)))),
                          ),
                        ],
                      ]),
                    );
                  },
                ),
              ),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _table(List<PlanColumn> visiblePlans, String? currentPlanId, bool isFreePlan, PlanCatalog? catalog,
      ApiPlan? apiCurrent, bool firstPaymentEligible) {
    final dark = context.isDark;
    final highlightBg = dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50.withValues(alpha: .6);
    final highlightBorder = BorderSide(color: dark ? const Color(0xFF1D1D67) : const Color(0xFFB8CCF5));
    final divider = BorderSide(color: dark ? Tw.gray700 : Tw.gray200);

    /// colHighlight + firstPlanDivider (+ the top / bottom edge of the
    /// current column) for one plan cell.
    BoxDecoration cellDecoration(String planId, int index, {bool top = false, bool bottom = false}) {
      final current = planId == currentPlanId;
      // When the Free column is hidden there's no highlighted box to mark
      // where the plan columns begin, so draw a divider on the first one.
      final firstDivider = !isFreePlan && index == 0 && !current;
      return BoxDecoration(
        color: current ? highlightBg : null,
        border: Border(
          left: current ? highlightBorder : (firstDivider ? divider : BorderSide.none),
          right: current ? highlightBorder : BorderSide.none,
          top: current && top ? highlightBorder : BorderSide.none,
          bottom: current && bottom ? highlightBorder : BorderSide.none,
        ),
      );
    }

    Widget row({Color? color, required Widget label, required List<Widget> cells, bool top = false}) => Container(
          color: color,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [SizedBox(width: 240, child: label), for (final c in cells) Expanded(child: c)],
            ),
          ),
        );

    final header = row(
      label: const SizedBox.shrink(),
      cells: [
        for (final (idx, plan) in visiblePlans.indexed)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: cellDecoration(plan.id, idx, top: true),
            child: _planHeader(plan, plan.id == currentPlanId, catalog?.planFor(plan.id, _billing), apiCurrent,
                firstPaymentEligible),
          ),
      ],
    );

    final body = [
      for (final (i, r) in featureRows.indexed)
        row(
          color: i.isEven ? (dark ? Tw.gray800 : Tw.white) : (dark ? Tw.gray700.withValues(alpha: .3) : Tw.gray50.withValues(alpha: .7)),
          label: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            child: Text(r.label.tr,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray600)),
          ),
          cells: [
            for (final (idx, plan) in visiblePlans.indexed)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: cellDecoration(plan.id, idx, bottom: i == featureRows.length - 1),
                alignment: Alignment.center,
                child: Text(
                  formatLimit(r, catalog?.planFor(plan.id, _billing)?.limits) ??
                      // Static values: numbers, or 'Unlimited' (translated).
                      ((_billing == 'lifetime' ? (r.lifetimeValues?[plan.id]) : null) ??
                              r.values[plan.id] ??
                              '')
                          .tr,
                  textAlign: TextAlign.center,
                  style: twText(14, color: dark ? Tw.gray200 : Tw.gray700),
                ),
              ),
          ],
        ),
    ];

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: settingsCardDecoration(context),
      child: LayoutBuilder(builder: (context, c) {
        // min-w-[720px]; the wide table scrolls horizontally when narrower.
        final width = math.max(c.maxWidth, 720.0);
        final table = SizedBox(width: width, child: Column(children: [header, ...body]));
        return c.maxWidth < 720 ? SingleChildScrollView(scrollDirection: Axis.horizontal, child: table) : table;
      }),
    );
  }

  Widget _planHeader(PlanColumn plan, bool isCurrent, ApiPlan? apiPlan, ApiPlan? apiCurrent, bool firstPaymentEligible) {
    final dark = context.isDark;
    final price = priceFor(plan, _billing, apiPlan, firstPaymentEligible);
    final isBusy = apiPlan != null && _busyPlanId != null && _busyPlanId == (apiPlan.id ?? '');
    final muted = dark ? Tw.gray500 : Tw.gray400;

    Widget? button;
    if (isCurrent) {
      button = Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(color: dark ? Tw.gray700 : Tw.gray100, borderRadius: BorderRadius.circular(8)),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(LucideIcons.check, size: 14, color: dark ? Tw.gray400 : Tw.gray500),
          const SizedBox(width: 6),
          Flexible(
            child: Text('Current plan'.tr,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: twText(14, weight: FontWeight.w600, color: dark ? Tw.gray400 : Tw.gray500)),
          ),
        ]),
      );
    } else if (apiPlan != null) {
      button = BillingButton(
        expand: true,
        busy: isBusy,
        label: isBusy ? 'Opening…'.tr : (apiCurrent != null ? 'Switch plan'.tr : 'Upgrade plan'.tr),
        onTap: _busyPlanId != null ? null : () => _choosePlan(apiPlan),
      );
    } else if (plan.id != 'free') {
      button = BillingButton(expand: true, label: 'Upgrade plan'.tr, onTap: _revealCodeBox);
    }

    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(plan.name.tr,
          textAlign: TextAlign.center,
          style: twText(18, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
      const SizedBox(height: 12),
      Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.end,
        spacing: 6,
        children: [
          Text(price.amount, style: twText(24, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
          if (price.strike != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(price.strike!,
                  style: twText(14, color: muted, decoration: TextDecoration.lineThrough)),
            ),
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(price.unit, style: twText(12, weight: FontWeight.w500, color: muted)),
          ),
        ],
      ),
      if (price.note != null) ...[
        // -mt-2 under a gap-3.
        const SizedBox(height: 4),
        Text(price.note!,
            textAlign: TextAlign.center,
            style: twText(12, weight: FontWeight.w500, color: dark ? Tw.primary400 : Tw.primary600)),
      ],
      if (button != null) ...[const SizedBox(height: 12), button],
    ]);
  }

  Widget _footnote() {
    final style = twText(12, color: context.isDark ? Tw.gray500 : Tw.gray400);
    return Column(children: [
      Text('Credit card required on paid plans · Cancel anytime for a full refund within 30 days'.tr,
          textAlign: TextAlign.center, style: style),
      const SizedBox(height: 4),
      Text(
        'AI tokens refresh every month on all plans, including Yearly and Lifetime. Unused tokens '
        'don\'t roll over · Top up anytime with Buy tokens'.tr,
        textAlign: TextAlign.center,
        style: style,
      ),
    ]);
  }
}
