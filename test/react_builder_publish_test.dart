import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/features/react_builder/builder_chrome.dart';
import 'package:woxelo_desktop/features/react_builder/publish/publish_dialog.dart';
import 'package:woxelo_desktop/features/react_builder/publish/publish_domains.dart';
import 'package:woxelo_desktop/features/react_builder/react_builder_api.dart';
import 'package:woxelo_desktop/features/react_builder/react_site_session.dart';

import 'support/fake_react_builder_api.dart';

/// Answers the address and domain requests from memory.
class _PublishApi extends FakeReactBuilderApi {
  _PublishApi({super.product, super.site});

  Map<String, dynamic> domainState = {'cname_target': 'sites.woxelo.net', 'allocation': 2, 'used': 0, 'domains': <Object>[]};

  @override
  Future<ReactReply> saveAddress(String slug, String subdomain) async {
    calls.add('saveAddress:$subdomain');
    site = site!.copyWith({'address': '$subdomain.woxelosites.com'});
    return ReactReply({'message': 'Address updated to $subdomain.'}, site);
  }

  @override
  Future<Map<String, dynamic>> domains(String slug) async {
    calls.add('domains');
    return domainState;
  }

  @override
  Future<Map<String, dynamic>> addDomain(String slug, String domain) async {
    calls.add('addDomain:$domain');
    domainState = {
      ...domainState,
      'used': 1,
      'domains': [
        {'id': 7, 'domain': domain, 'status': 'pending', 'details': {'errors': ['No CNAME record found yet.']}},
      ],
      'message': 'Domain added.',
    };
    return domainState;
  }

  @override
  Future<Map<String, dynamic>> verifyDomain(String slug, Object id) async {
    calls.add('verifyDomain:$id');
    final rows = [for (final d in domainState['domains'] as List) {...d as Map, 'status': 'connected'}];
    domainState = {...domainState, 'domains': rows, 'message': 'Your domain is connected.'};
    return domainState;
  }

  @override
  Future<Map<String, dynamic>> removeDomain(String slug, Object id) async {
    calls.add('removeDomain:$id');
    domainState = {...domainState, 'used': 0, 'domains': <Object>[], 'message': 'Domain removed.'};
    return domainState;
  }
}

class _Harness {
  _Harness(this.api, this.session);

  final _PublishApi api;
  final ReactSiteSession session;
  final changes = <bool>[];
  var buildsOpened = 0;
}

Future<_Harness> _open(
  WidgetTester tester, {
  ReactProduct product = ReactProduct.site,
  bool published = false,
  bool changes = false,
  bool dark = false,
}) async {
  tester.view.physicalSize = const Size(1360, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final api = _PublishApi(
    product: product,
    site: fakeSite(published: published, extra: {
      'address': product == ReactProduct.app ? 'acme.woxeloapps.com' : 'acme.woxelosites.com',
      'unpublished_changes': changes,
      if (published) 'live_url': 'https://acme.woxelosites.com',
    }),
  );
  final session = ReactSiteSession(api: api, slug: 'acme', pollInterval: const Duration(hours: 1));
  addTearDown(session.dispose);
  await session.load();
  final harness = _Harness(api, session);
  final panel = BuilderPanelContext(
    api: api,
    session: session,
    notify: (_) {},
    close: () {},
    sendToChat: (_) {},
    openSection: (_) {},
  );

  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(ProviderScope(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    child: MaterialApp(
      theme: dark ? AppTheme.dark() : AppTheme.light(),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => showBuilderPublishDialog(
                context,
                panel: panel,
                publishing: () => false,
                onChangePublished: (publish) async {
                  harness.changes.add(publish);
                  session.setSite(session.site!.copyWith({'published': publish, 'unpublished_changes': false}));
                },
                onOpenBuilds: product == ReactProduct.app ? () => harness.buildsOpened++ : null,
              ),
              child: const Text('OPEN'),
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('OPEN'));
  await _settle(tester);
  return harness;
}

Future<void> _settle(WidgetTester tester, [int frames = 6]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  test('domain helpers', () {
    expect(toHostname('  https://Shop.Example.com/path?x=1 '), 'shop.example.com');
    expect(recordNameOf('shop.example.com'), 'shop');
    expect(recordNameOf('shop.example.co.uk'), 'shop');
    expect(recordNameOf('a.b.example.com'), 'a.b');
    expect(recordNameOf('example.com'), 'example.com');
    expect(isDomainConnected({'status': 'Active'}), isTrue);
    expect(isDomainConnected({'status': 'pending'}), isFalse);
  });

  for (final dark in [false, true]) {
    testWidgets('unpublished: Publish calls back and the dialog follows the record (${dark ? 'dark' : 'light'})', (tester) async {
      final h = await _open(tester, dark: dark);
      expect(tester.takeException(), isNull);
      expect(find.text('Publish your website'), findsOneWidget);
      expect(find.text('Choose where it lives and put it online.'), findsOneWidget);
      expect(find.text('Not published'), findsOneWidget);
      expect(find.text('The website isn’t live until you publish it.'), findsOneWidget);
      expect(find.text('Unpublish'), findsNothing);
      expect(find.text('Website address'), findsOneWidget);
      expect(find.text('.woxelosites.com'), findsOneWidget);
      expect(find.text('Custom domains'), findsOneWidget);
      expect(find.text('0 of 2 used'), findsOneWidget);
      expect(find.text('sites.woxelo.net'), findsOneWidget, reason: 'where the CNAME will point, before any domain');
      expect(h.api.calls, contains('domains'));

      await tester.tap(find.text('Publish'));
      await _settle(tester);
      expect(h.changes, [true]);
      // The record changed under the open dialog.
      expect(find.text('Live'), findsOneWidget);
      expect(find.text('Publish changes'), findsOneWidget);
      expect(find.text('Unpublish'), findsOneWidget);
      expect(find.text('The live website matches the latest version.'), findsOneWidget);
      expect(find.text('Visit'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('published with changes: hint and Unpublish', (tester) async {
    final h = await _open(tester, published: true, changes: true, dark: true);
    expect(find.text('Live'), findsOneWidget);
    expect(find.text('You have changes that aren’t live yet.'), findsOneWidget);
    expect(find.text('Publish changes'), findsOneWidget);
    await tester.tap(find.text('Unpublish'));
    await _settle(tester);
    expect(h.changes, [false]);
    expect(find.text('Not published'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('address change', (tester) async {
    final h = await _open(tester);
    await tester.enterText(find.byType(TextField).first, 'Bakery ');
    await _settle(tester, 2);
    await tester.tap(find.text('Save'));
    await _settle(tester);
    expect(h.api.calls, contains('saveAddress:bakery'));
    expect(h.session.site!.address, 'bakery.woxelosites.com');
    expect(find.text('bakery.woxelosites.com'), findsOneWidget, reason: 'the status card reads the live record');
    expect(find.text('Address updated to bakery.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('custom domain add, check and remove', (tester) async {
    final h = await _open(tester);
    await tester.enterText(find.byType(TextField).last, 'https://Shop.Example.com/');
    await _settle(tester, 2);
    await tester.tap(find.text('Add'));
    await _settle(tester);
    expect(h.api.calls, contains('addDomain:shop.example.com'));
    expect(find.text('shop.example.com'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
    expect(find.text('1 of 2 used'), findsOneWidget);
    expect(find.text('CNAME'), findsOneWidget);
    expect(find.text('shop'), findsOneWidget);
    expect(find.text('No CNAME record found yet.'), findsOneWidget);
    expect(find.text('Domain added.'), findsOneWidget);
    final field = tester.widget<TextField>(find.byType(TextField).last);
    expect(field.controller!.text, isEmpty);

    await tester.tap(find.text('Check'));
    await _settle(tester);
    expect(h.api.calls, contains('verifyDomain:7'));
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('Check'), findsNothing);
    expect(find.text('CNAME'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Remove shop.example.com'));
    await _settle(tester);
    expect(find.text('Remove this domain?'), findsOneWidget);
    expect(find.text('The website stops answering on shop.example.com.'), findsOneWidget);
    await tester.tap(find.text('Remove'));
    await _settle(tester);
    expect(h.api.calls, contains('removeDomain:7'));
    expect(find.text('shop.example.com'), findsNothing);
    expect(find.text('Remove this domain?'), findsNothing);
    expect(find.text('Publish your website'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final dark in [false, true]) {
    testWidgets('app variant: no address, builds link (${dark ? 'dark' : 'light'})', (tester) async {
      final h = await _open(tester, product: ReactProduct.app, published: true, dark: dark);
      expect(find.text('Publish your app'), findsOneWidget);
      expect(find.text('Publishing puts it live for the native app to load.'), findsOneWidget);
      expect(find.text('App address'), findsNothing);
      expect(find.text('Custom domains'), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(h.api.calls, isNot(contains('domains')));
      expect(find.textContaining('Publishing makes this version the one your Android and iOS apps load.'), findsOneWidget);
      await tester.tap(find.text('Go to Build & Download →'));
      await _settle(tester);
      expect(h.buildsOpened, 1);
      expect(find.text('Publish your app'), findsNothing, reason: 'opening the builds closes the dialog');
      expect(tester.takeException(), isNull);
    });
  }
}
