import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/features/auth/auth_controller.dart';
import 'package:woxelo_desktop/features/auth/data/app_user.dart';
import 'package:woxelo_desktop/features/settings/billing/plans_api.dart';
import 'package:woxelo_desktop/features/settings/billing/plans_config.dart';
import 'package:woxelo_desktop/features/settings/billing/token_purchase_api.dart';
import 'package:woxelo_desktop/features/settings/panels/plans_billing_panel.dart';

class _FakeAuth extends AuthController {
  _FakeAuth(this.user);

  final AppUser user;
  int refreshes = 0;

  @override
  Future<AppUser?> build() async => user;

  @override
  Future<void> refreshUser() async => refreshes++;
}

class _FakePlans implements PlansApi {
  _FakePlans({this.catalog, this.failPlans = false});

  final Map<String, dynamic>? catalog;
  final bool failPlans;
  final calls = <String>[];

  @override
  Future<PlanCatalog?> fetchPlans() async {
    calls.add('plans');
    if (failPlans) throw const ApiException('500: Could not load plans.');
    return catalog == null ? null : PlanCatalog(catalog!);
  }

  @override
  Future<Map<String, dynamic>?> fetchPackage() async =>
      {'name': 'Free', 'description': '<p>Great <b>plan</b></p>', 'created_at': '2024-12-28T10:00:00Z'};

  @override
  Future<({Map<String, dynamic>? data, String message})> applyPromotionCode(String code) async {
    calls.add('code:$code');
    if (code == 'BAD') throw const ApiException('Invalid code');
    return (data: {'name': 'Agency Lifetime'}, message: 'Code applied!');
  }

  @override
  Future<Map<String, dynamic>> createPlanCheckout(Object packageId) async {
    calls.add('checkout:$packageId');
    return {
      'message': 'ok',
      'data': {
        'changed': false,
        'checkout_url': 'https://pay.example/checkout/$packageId',
        'subscription': {'reference': 'ref-1'},
      },
    };
  }

  @override
  Future<bool> checkPlanActive(String reference) async {
    calls.add('poll:$reference');
    return true;
  }

  @override
  Future<Map<String, dynamic>> cancelPlan() async {
    calls.add('cancel');
    return {'message': 'Renewal stopped.'};
  }

  @override
  Future<Map<String, dynamic>> resumePlan() async {
    calls.add('resume');
    return {'message': 'Resumed.'};
  }

  @override
  Future<Map<String, dynamic>?> fetchBillingPortal() async => {'portal_url': 'https://pay.example/portal'};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeTokens implements TokenPurchaseApi {
  final calls = <String>[];

  @override
  Future<Map<String, dynamic>?> fetchTokenCatalog() async => {
        'presets': [
          {'amount': 50, 'discount_percent': 10},
          {'amount': 250, 'discount_percent': 20},
          {'amount': 1000, 'discount_percent': 30},
        ],
        'balance': {'remaining': 9400},
      };

  @override
  Future<Map<String, dynamic>?> createTokenCheckout(int amount) async {
    calls.add('checkout:$amount');
    return {'reference': 'tok-1', 'checkout_url': 'https://pay.example/tokens'};
  }

  @override
  Future<Map<String, dynamic>?> fetchTokenPurchase(String reference) async =>
      {'status': 'paid', 'tokens': 100000, 'balance': {'remaining': 109400}};
}

Map<String, dynamic> _plan(int id, String name, String period, num price,
        {bool current = false, Map<String, dynamic>? limits}) =>
    {
      'id': id,
      'name': name,
      'billing_period': period,
      'price': price,
      'first_payment': price / 2,
      'first_payment_discount': 50,
      'is_current': current,
      'limits': ?limits,
    };

final _paidCatalog = {
  'first_payment_eligible': false,
  'current': {'status': 'active', 'renews_at': '2026-12-28T10:00:00Z'},
  'plans': [
    _plan(1, 'Starter Monthly', 'monthly', 19, current: true, limits: {'websites': 5, 'storage_mb': 2500}),
    _plan(2, 'Business Monthly', 'monthly', 39, limits: {'websites': 10000, 'white_label': true}),
    _plan(3, 'Agency Monthly', 'monthly', 99),
    _plan(4, 'Starter Yearly', 'yearly', 182.4),
  ],
};

Future<({_FakePlans plans, _FakeTokens tokens, _FakeAuth auth, List<String> opened})> _pump(
  WidgetTester tester, {
  required bool dark,
  Map<String, dynamic>? catalog,
  bool failPlans = false,
  String? packageName,
}) async {
  tester.view.physicalSize = const Size(1360, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final plans = _FakePlans(catalog: catalog, failPlans: failPlans);
  final tokens = _FakeTokens();
  final auth = _FakeAuth(AppUser(
    id: 1,
    name: 'Ada',
    email: 'ada@example.com',
    packageName: packageName,
    raw: const {'created_at': '2023-01-01T00:00:00Z'},
  ));
  final opened = <String>[];
  await tester.pumpWidget(ProviderScope(
    overrides: [
      plansApiProvider.overrideWithValue(plans),
      tokenPurchaseApiProvider.overrideWithValue(tokens),
      authControllerProvider.overrideWith(() => auth),
      openExternalUrlProvider.overrideWithValue((url) async {
        opened.add(url);
        return true;
      }),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: const Scaffold(body: SingleChildScrollView(child: PlansBillingPanel())),
    ),
  ));
  await _wait(tester);
  return (plans: plans, tokens: tokens, auth: auth, opened: opened);
}

Future<void> _wait(WidgetTester tester, [int steps = 10]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await _wait(tester);
}

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  group('plans config helpers', () {
    test('formatLimit reads the API limits', () {
      final websites = featureRows.firstWhere((r) => r.label == 'Websites');
      final storage = featureRows.firstWhere((r) => r.label == 'Storage');
      final tokens = featureRows.firstWhere((r) => r.label == 'AI Tokens / month');
      final white = featureRows.firstWhere((r) => r.label == 'White Label Right');
      expect(formatLimit(websites, {'websites': 10000}), 'Unlimited');
      expect(formatLimit(websites, {'websites': 1234}), '1,234');
      expect(formatLimit(websites, null), isNull);
      expect(formatLimit(storage, {'storage_mb': 2500}), '2.5GB');
      expect(formatLimit(storage, {'storage_mb': 2000}), '2GB');
      expect(formatLimit(storage, {'storage_mb': 500}), '500MB');
      expect(formatLimit(tokens, {'ai_tokens_per_month': 1000000}), '1,000,000');
      expect(formatLimit(white, {'white_label': true}), '1');
    });

    test('formatPlanDate and priceFor', () {
      expect(formatPlanDate('2024-12-28T12:00:00'), '28th December 2024');
      expect(formatPlanDate('2024-03-01T12:00:00'), '1st March 2024');
      expect(formatPlanDate('2024-03-12T12:00:00'), '12th March 2024');
      expect(formatPlanDate(null), '—');
      final starter = plans[1];
      expect(priceFor(starter, 'monthly', null, false).amount, r'$9.50');
      expect(priceFor(starter, 'yearly', null, false).amount, r'$15.20');
      expect(priceFor(starter, 'lifetime', null, false).amount, r'$69');
      final api = ApiPlan(_plan(1, 'Starter Monthly', 'monthly', 19));
      expect(priceFor(starter, 'monthly', api, false).amount, r'$19');
      expect(priceFor(starter, 'monthly', api, true).strike, r'$19');
    });
  });

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    testWidgets('free account, plans API down: fallback table ($mode)', (tester) async {
      await _pump(tester, dark: dark, failPlans: true);
      expect(find.text('Current Subscription'), findsOneWidget);
      expect(find.text("You're on the Free plan"), findsOneWidget);
      expect(find.text('Great plan · billed to ada@example.com'), findsOneWidget);
      expect(find.text('28th December 2024'), findsOneWidget);
      expect(find.text('500: Could not load plans.'), findsOneWidget);
      // The Free column shows for a Free account, and is the current plan.
      expect(find.text('Current plan'), findsOneWidget);
      expect(find.text('50% off 1st mo'), findsOneWidget);
      expect(find.text(r'$9.50'), findsOneWidget);
      expect(find.text('Mobile App Conversion'), findsOneWidget);
      expect(find.text('Manage plan'), findsNothing);

      await _tap(tester, find.text('Yearly'));
      expect(find.text(r'$15.20'), findsOneWidget);
      await _tap(tester, find.text('Lifetime').first);
      expect(find.text('20,000'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('license code from the Upgrade button ($mode)', (tester) async {
      final r = await _pump(tester, dark: dark, catalog: const {'first_payment_eligible': true, 'plans': []});
      expect(find.text('Have a license code?'), findsNothing);
      await _tap(tester, find.text('Upgrade plan').first);
      expect(find.text('Have a license code?'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'BAD');
      await _wait(tester);
      await tester.tap(find.text('Apply code'));
      await _wait(tester);
      expect(find.text('Invalid code'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'GOOD');
      await _submit(tester);
      expect(r.plans.calls, containsAll(['code:BAD', 'code:GOOD']));
      expect(find.text('Code applied!'), findsOneWidget);
      expect(find.text('Have a license code?'), findsNothing);
      expect(r.auth.refreshes, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('paid monthly plan: manage, switch and portal ($mode)', (tester) async {
      final r = await _pump(tester, dark: dark, catalog: _paidCatalog, packageName: 'Starter Monthly');
      expect(find.text("You're on the Starter Monthly plan"), findsOneWidget);
      expect(find.text('Free'), findsNothing);
      expect(find.text('Manage plan'), findsOneWidget);
      expect(find.text('Starter Monthly renews on 28th December 2026.'), findsOneWidget);
      // Not eligible for the first-month discount any more.
      expect(find.text('50% off 1st mo'), findsNothing);
      expect(find.text(r'$19'), findsOneWidget);
      expect(find.text('Current plan'), findsOneWidget);
      expect(find.text('Switch plan'), findsNWidgets(2));
      expect(find.text('2.5GB'), findsOneWidget);

      await _tap(tester, find.text('Cancel plan'));
      expect(find.textContaining('Stop renewal?'), findsOneWidget);
      await _tap(tester, find.text('Yes, cancel renewal'));
      expect(r.plans.calls, contains('cancel'));
      expect(find.text('Renewal stopped.'), findsOneWidget);

      await _tap(tester, find.text('Billing & invoices'));
      expect(r.opened, ['https://pay.example/portal']);

      await _tap(tester, find.text('Switch plan').first);
      expect(r.plans.calls, contains('checkout:2'));
      expect(r.opened.last, 'https://pay.example/checkout/2');
      await _wait(tester, 40);
      expect(r.plans.calls, contains('poll:ref-1'));
      expect(find.text('You’re on the new plan.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('buy tokens sheet ($mode)', (tester) async {
      final r = await _pump(tester, dark: dark, failPlans: true);
      await _tap(tester, find.text('Buy tokens'));
      expect(find.text('Need more tokens?'), findsOneWidget);
      expect(find.textContaining('9,400', findRichText: true), findsOneWidget);
      expect(find.text(r'Pay $700.00 now'), findsOneWidget);

      await _tap(tester, find.text('Other'));
      await tester.enterText(find.byType(TextField), '2');
      await _wait(tester);
      expect(find.text(r'Enter an amount between $5 and $10,000.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '100');
      await _wait(tester);
      expect(find.text(r'Add $150 more to save 20%'), findsOneWidget);
      expect(find.text(r'Pay $90.00 now'), findsOneWidget);

      await _tap(tester, find.text(r'Pay $90.00 now'));
      expect(r.tokens.calls, ['checkout:100']);
      expect(r.opened, ['https://pay.example/tokens']);
      expect(find.text('Reopen checkout'), findsOneWidget);
      await _wait(tester, 40);
      expect(find.text('Tokens added'), findsOneWidget);
      await _tap(tester, find.text('Done'));
      expect(find.text('Need more tokens?'), findsNothing);
      expect(find.text('Tokens added to your workspace.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

/// Enter in the license-code field applies the code.
Future<void> _submit(WidgetTester tester) async {
  await tester.showKeyboard(find.byType(TextField));
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await _wait(tester);
}
