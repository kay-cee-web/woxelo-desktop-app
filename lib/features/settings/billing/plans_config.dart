import 'package:intl/intl.dart';

import '../../../core/i18n/i18n.dart';

/// (components)/settings/plansConfig.jsx: static definition of the
/// subscription plans and the feature-comparison rows rendered by the
/// "Plans & Billing" settings tab.
///
/// Prices here are only a fallback for when GET /plans fails; the live prices,
/// package ids and checkout come from the API (see plans_api.dart).
///
/// Pricing model:
///  - [PlanColumn.priceMonthly] is the base monthly price in USD.
///  - [PlanColumn.priceYearly] is the *total* charged for a year (20% off 12
///    months), in line with the Woxelo landing page pricing.
///  - [PlanColumn.priceLifetime] is the one-time lifetime price.
class PlanColumn {
  const PlanColumn({
    required this.id,
    required this.name,
    required this.priceMonthly,
    required this.priceYearly,
    this.priceLifetime,
    this.priceFirstMonth,
  });

  /// Doubles as the per-feature value key in [featureRows] and matches the
  /// first word of the backend plan name ("Starter Monthly" → starter).
  final String id;
  final String name;
  final num priceMonthly;
  final num priceYearly;
  final num? priceLifetime;
  final num? priceFirstMonth;
}

/// PLANS: plan columns, left → right.
const plans = [
  PlanColumn(id: 'free', name: /*tr*/ 'Free', priceMonthly: 0, priceYearly: 0),
  PlanColumn(
    id: 'starter',
    name: /*tr*/ 'Starter',
    priceMonthly: 19,
    priceYearly: 182.4,
    priceLifetime: 69,
    priceFirstMonth: 9.5,
  ),
  PlanColumn(
    id: 'business',
    name: /*tr*/ 'Business',
    priceMonthly: 39,
    priceYearly: 374.4,
    priceLifetime: 189,
    priceFirstMonth: 19.5,
  ),
  PlanColumn(
    id: 'agency',
    name: /*tr*/ 'Agency',
    priceMonthly: 99,
    priceYearly: 950.4,
    priceLifetime: 287,
    priceFirstMonth: 49.5,
  ),
];

class FeatureRow {
  const FeatureRow({required this.label, required this.values, this.lifetimeValues});

  final String label;
  final Map<String, String> values;

  /// Overrides paid-plan values on Lifetime billing.
  final Map<String, String>? lifetimeValues;
}

/// FEATURE_ROWS, sourced from the Package Settings admin config. Row order is
/// deliberate: the four headline rows lead the table, then the rest.
const featureRows = [
  FeatureRow(label: /*tr*/ 'Websites', values: {'free': '0/1', 'starter': '5', 'business': '20', 'agency': 'Unlimited'}),
  FeatureRow(label: /*tr*/ 'Mobile Apps', values: {'free': '0/0', 'starter': '1', 'business': '5', 'agency': '10'}),
  FeatureRow(label: /*tr*/ 'Mobile App Conversion', values: {'free': '0', 'starter': '1', 'business': '5', 'agency': '10'}),
  FeatureRow(label: /*tr*/ 'Sales Funnels', values: {'free': '0/1', 'starter': '5', 'business': '20', 'agency': 'Unlimited'}),
  FeatureRow(label: /*tr*/ 'Workspaces', values: {'free': '1/1', 'starter': '3', 'business': '10', 'agency': 'Unlimited'}),
  FeatureRow(label: /*tr*/ 'Team Members', values: {'free': '0/1', 'starter': '3', 'business': '10', 'agency': 'Unlimited'}),
  FeatureRow(
      label: /*tr*/ 'Agents/Autopilots', values: {'free': '1/1', 'starter': '5', 'business': '20', 'agency': 'Unlimited'}),
  FeatureRow(
    label: /*tr*/ 'AI Tokens / month',
    values: {'free': '0/2,000', 'starter': '50,000', 'business': '200,000', 'agency': '1,000,000'},
    // Lifetime plans come with a smaller monthly token allowance.
    lifetimeValues: {'starter': '20,000', 'business': '75,000', 'agency': '300,000'},
  ),
  FeatureRow(label: /*tr*/ 'Ada Widgets', values: {'free': '0/1', 'starter': '5', 'business': '20', 'agency': 'Unlimited'}),
  FeatureRow(
      label: /*tr*/ 'Live Chat Widgets', values: {'free': '0/0', 'starter': '3', 'business': '10', 'agency': 'Unlimited'}),
  FeatureRow(label: /*tr*/ 'Storage', values: {'free': '0/1GB', 'starter': '2GB', 'business': '10GB', 'agency': '50GB'}),
  FeatureRow(
      label: /*tr*/ 'Email Campaigns', values: {'free': '0/1', 'starter': '10', 'business': '50', 'agency': 'Unlimited'}),
  FeatureRow(
      label: /*tr*/ 'Full Website Audit', values: {'free': '0', 'starter': '10', 'business': '50', 'agency': 'Unlimited'}),
  FeatureRow(label: /*tr*/ 'Custom Domains', values: {'free': '0/0', 'starter': '1', 'business': '5', 'agency': 'Unlimited'}),
  FeatureRow(label: /*tr*/ 'Integrations', values: {'free': '0/0', 'starter': '5', 'business': '20', 'agency': 'Unlimited'}),
  FeatureRow(label: /*tr*/ 'White Label Right', values: {'free': '0', 'starter': '0', 'business': '1', 'agency': '1'}),
  FeatureRow(label: /*tr*/ 'Resells', values: {'free': '0', 'starter': '0', 'business': '0', 'agency': '1'}),
];

/// FEATURE_ROWS label → key in the GET /plans `limits` object.
const _limitKeys = {
  'Websites': 'websites',
  'Mobile Apps': 'mobile_apps',
  'Mobile App Conversion': 'mobile_app_conversion',
  'Sales Funnels': 'sales_funnels',
  'Workspaces': 'workspaces',
  'Team Members': 'team_members',
  'Agents/Autopilots': 'agents',
  'AI Tokens / month': 'ai_tokens_per_month',
  'Ada Widgets': 'ada_widgets',
  'Live Chat Widgets': 'live_chat_widgets',
  'Storage': 'storage_mb',
  'Email Campaigns': 'email_campaigns',
  'Full Website Audit': 'website_audits',
  'Custom Domains': 'custom_domains',
  'Integrations': 'integrations',
  'White Label Right': 'white_label',
  'Resells': 'resell',
};

/// The backend stores "Unlimited" as 10000.
const _unlimited = 10000;

/// JavaScript's `String(n)`: no trailing ".0" on whole numbers.
String jsNumber(num n) => n == n.truncate() && n.isFinite ? '${n.truncate()}' : '$n';

/// `n.toLocaleString("en-US")`: grouped, up to three decimals.
String localeNumber(num n) => NumberFormat('#,##0.###', 'en_US').format(n);

/// Display text for a row from an API plan's `limits`, or null when the API
/// doesn't carry that limit (the caller then uses the static value).
String? formatLimit(FeatureRow row, Map<String, dynamic>? limits) {
  final key = _limitKeys[row.label];
  if (key == null || limits == null || limits[key] == null) return null;
  final v = limits[key];
  if (v is bool) return v ? '1' : '0';
  final n = v is num ? v : num.tryParse('$v'.trim());
  if (n == null || !n.isFinite) return '$v';
  if (key == 'storage_mb') {
    return n >= 1000 ? '${jsNumber(double.parse((n / 1000).toStringAsFixed(1)))}GB' : '${jsNumber(n)}MB';
  }
  if (key != 'ai_tokens_per_month' && n >= _unlimited) return 'Unlimited'.tr;
  return localeNumber(n);
}
