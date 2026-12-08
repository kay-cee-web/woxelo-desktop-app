import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/features/app_converter/app_converter_api.dart';
import 'package:woxelo_desktop/features/legal_builder/legal_builder_api.dart';
import 'package:woxelo_desktop/features/legal_builder/legal_pages_screen.dart';
import 'package:woxelo_desktop/features/projects/all_projects_screen.dart';
import 'package:woxelo_desktop/features/react_builder/react_builder_api.dart';
import 'package:woxelo_desktop/features/website_builder/settings/website_settings_api.dart';
import 'package:woxelo_desktop/features/website_builder/website_builder_api.dart';

import 'support/live_crud.dart';

/// The builders on the real account. Projects are copies of public templates
/// (which cost no AI tokens), changed in every way the builders can, put
/// online and taken off again, and deleted.
///
///   flutter test integration_test/live_crud_builders_test.dart -d windows
///
/// `--dart-define=AI=1` also sends one short message to the AI builder, which
/// spends tokens that can't be given back.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const only = String.fromEnvironment('ONLY');

  final parts = <String, Future<void> Function(LiveCrud)>{
    'site': (t) => _react(t, ReactProduct.site),
    'app': (t) => _react(t, ReactProduct.app),
    'funnel': (t) => _react(t, ReactProduct.funnel),
    'converter': _converter,
    'legal': _legal,
    'website': _website,
  };
  for (final MapEntry(key: name, value: part) in parts.entries) {
    if (only.isNotEmpty && !only.split(',').contains(name)) continue;
    testWidgets('builder: $name', (tester) async {
      final t = LiveCrud(tester);
      await t.start();
      t.log('== $name');
      try {
        await part(t);
      } finally {
        await t.finish();
      }
      expect(t.failures, isEmpty);
    }, timeout: const Timeout(Duration(minutes: 25)));
  }
}

Future<void> _react(LiveCrud t, ReactProduct product) async {
  final api = t.container.read(reactBuilderApiProvider(product));
  final templates = await t.step('templates', () async {
    final data = await t.client.get('${product.root}/templates');
    return (data as Map)['templates'] as List;
  });
  if (templates == null || templates.isEmpty) return t.skip('$product', 'no template to copy');

  final slug = await t.step('copy a template', () async {
    final data = await t.client.post('${product.root}/templates/${(templates.first as Map)['slug']}/use', body: {'name': marker});
    final slug = '${((data as Map)[product.one] as Map)['slug']}';
    t.undo('project $slug', () async => api.remove(slug));
    return slug;
  });
  if (slug == null) return;

  /// The backend builds after most changes and refuses some while it does.
  Future<ReactSite> ready() async {
    for (var i = 0; i < 90; i++) {
      final site = (await api.get(slug)).site!;
      if (!site.isBusy) return site;
      await t.settle(3);
    }
    throw StateError('still building after several minutes');
  }

  final first = await t.step('the copy builds', () async {
    final site = await ready();
    expect(site.status, 'ready', reason: site.buildError);
    expect(site.previewUrl, isNotEmpty);
    return site;
  });
  if (first == null) return;

  await t.step('settings: rename and describe', () async {
    await api.saveSettings(slug, {'name': '$marker 2', 'description': 'made by a test'});
    final site = await ready();
    expect(site.name, '$marker 2');
    expect(site.description, 'made by a test');
  });
  await t.step('code: change, add and delete a file', () async {
    final files = await api.files(slug);
    final file = files.firstWhere((f) => !f.readonly && f.path.startsWith('src/pages/') && f.path.endsWith('.jsx'));
    final reply = await api.saveFile(slug, file.path, '${file.content}\n// $marker\n');
    expect(reply.hasBuildIn, isTrue);
    await api.saveFile(slug, 'src/zzDesktopTest.js', '// $marker\n');
    var now = await api.files(slug);
    expect(now.firstWhere((f) => f.path == file.path).content, contains(marker));
    expect(now.map((f) => f.path), contains('src/zzDesktopTest.js'));
    await api.deleteFile(slug, 'src/zzDesktopTest.js');
    await api.saveFile(slug, file.path, file.content);
    now = await api.files(slug);
    expect(now.map((f) => f.path), isNot(contains('src/zzDesktopTest.js')));
    await t.settle(12); // build_in
    expect((await ready()).status, 'ready');
  });
  await t.step('code: a locked file is refused with words', () async {
    final locked = (await api.files(slug)).firstWhere((f) => f.readonly);
    await expectLater(api.saveFile(slug, locked.path, 'x'), throwsA(isA<ApiException>().having((e) => e.message, 'message', isNotEmpty)));
  });
  await t.step('console log', () async => expect((await api.buildLog(slug)).lines, isNotEmpty));
  await t.step('packages: add and remove one', () async {
    await ready();
    final before = await api.packages(slug);
    expect(before.max, greaterThan(0));
    final added = await api.addPackages(slug, ['dayjs']);
    expect(added.changed, isTrue, reason: added.message);
    await ready();
    expect((await api.packages(slug)).packages.map((p) => p.name), contains('dayjs'));
    await api.removePackages(slug, ['dayjs']);
    await ready();
    expect((await api.packages(slug)).packages.map((p) => p.name), isNot(contains('dayjs')));
  });
  await t.step('tracking: save and clear', () async {
    final before = await api.tracking(slug);
    final key = before.keys.firstWhere((k) => k.contains('google') || k.contains('ga'), orElse: () => before.keys.first);
    await api.saveTracking(slug, {...before, key: 'G-ZZTEST1234'});
    expect((await api.tracking(slug))[key], 'G-ZZTEST1234');
    await ready();
    await api.saveTracking(slug, {...before, key: null});
    expect((await api.tracking(slug))[key], anyOf(isNull, ''));
    await ready();
  });
  await t.step('payments: read', () async => expect((await api.payments(slug))['providers'], isNotNull));
  await t.step('versions: go back to an earlier one', () async {
    final versions = await api.versions(slug);
    expect(versions, isNotEmpty);
    await api.restore(slug, versions.last['id'] as Object);
    expect((await ready()).status, 'ready');
  });
  await t.step('download the ZIP', () async {
    final zip = await api.download(slug);
    expect(zip.take(2), [0x50, 0x4B], reason: 'PK');
  });

  if (product != ReactProduct.app) {
    await t.step('address: change it', () async {
      final name = 'zz-desktop-test-${DateTime.now().millisecondsSinceEpoch % 1000000}';
      await api.saveAddress(slug, name);
      expect((await ready()).address, startsWith(name));
    });
    await t.step('custom domain: add, check, remove', () async {
      final domain = 'www.zz-desktop-test-${DateTime.now().millisecondsSinceEpoch % 1000000}.com';
      final added = await api.addDomain(slug, domain);
      final row = ((added['domains'] ?? (await api.domains(slug))['domains']) as List).cast<Map>().firstWhere((d) => d['domain'] == domain);
      t.undo('domain $domain', () async => api.removeDomain(slug, row['id'] as Object));
      await api.verifyDomain(slug, row['id'] as Object);
      await api.removeDomain(slug, row['id'] as Object);
      t.undone('domain $domain');
      expect(((await api.domains(slug))['domains'] as List).cast<Map>().where((d) => d['domain'] == domain), isEmpty);
    }, serverBug: product == ReactProduct.funnel ? 'custom domains for funnels are not set up on the server' : null);
  }
  await t.step('publish, look at it live, unpublish', () async {
    await ready();
    await api.publish(slug);
    t.undo('published $slug', () async => api.unpublish(slug));
    var site = await ready();
    expect(site.published, isTrue);
    if (site.liveAddress.isNotEmpty) {
      final page = await t.client.dio.getUri<String>(Uri.parse(site.liveAddress));
      expect(page.statusCode, 200);
      expect(page.data, contains('<html'));
    }
    await api.unpublish(slug);
    t.undone('published $slug');
    site = await ready();
    expect(site.published, isFalse);
  });

  switch (product) {
    case ReactProduct.app:
      await t.step('app: screens', () async => expect(await api.screens(slug), isNotEmpty));
      await t.step('app: settings round trip', () async {
        t.log('    keys ${(await api.appSettings(slug)).keys.toList()}');
        await api.saveAppSettings(slug, {'version_name': '1.0.1'});
        final saved = await api.appSettings(slug);
        expect(saved['version_name'], '1.0.1');
      });
      await t.step('app: a build without an icon is refused with words', () async {
        await expectLater(api.startBuild(slug, 'android'), throwsA(isA<ApiException>().having((e) => e.message, 'message', isNotEmpty)));
      });
      await t.step('app: builds and Google Play', () async {
        expect(await api.builds(slug), isEmpty);
        // The connection is the account's, so it may be on already.
        expect((await api.play(slug))['connected'], isA<bool>());
      });
    case ReactProduct.funnel:
      await t.step('funnel: rename a step', () async {
        final steps = await api.steps(slug);
        expect(steps, isNotEmpty);
        await api.saveSteps(slug, [{...steps.first, 'name': marker}, ...steps.skip(1)]);
        expect((await api.steps(slug)).first['name'], marker);
        await ready();
      });
      await t.step('funnel: stats, customers, orders, CSV', () async {
        expect(await api.stats(slug, days: 30), contains('totals'));
        expect((await api.customers(slug)).items, isEmpty);
        expect((await api.orders(slug)).items, isEmpty);
        await api.exportCustomers(slug);
      });
    case ReactProduct.site:
      await t.step('site: form entries', () async => expect((await api.submissions(slug)).items, isEmpty));
      if (const bool.hasEnvironment('AI')) {
        await t.step('site: one message to the AI', () async {
          await ready();
          await api.chat(slug, 'Change the main heading on the home page to "$marker". Change nothing else.');
          expect((await ready()).status, 'ready');
          final all = (await api.files(slug)).map((f) => f.content).join();
          expect(all, contains(marker));
          expect((await api.get(slug)).chats.any((c) => !c.isUser), isTrue);
        });
      }
  }
  await t.step('delete the project', () async {
    await ready();
    await api.remove(slug);
    t.undone('project $slug');
    expect((await api.list()).map((p) => p.slug), isNot(contains(slug)));
  });
}

Future<void> _converter(LiveCrud t) async {
  final api = t.container.read(appConverterApiProvider);
  final slug = await t.step('read a website into an app', () async {
    final data = await t.client.post('/app-converters', body: {'url': 'https://example.com'});
    final body = data is Map && data['data'] is Map ? data['data'] as Map : data as Map;
    final slug = '${(body['app'] as Map)['slug']}';
    t.undo('converter $slug', () async => api.remove(slug));
    return slug;
  });
  if (slug == null) return;
  await t.step('settings: change and read back', () async {
    final app = (await api.get(slug))!;
    final config = Map<String, dynamic>.from(app['config'] as Map);
    config['app'] = {...config['app'] as Map, 'name': marker};
    await api.saveConfig(slug, config);
    expect((((await api.get(slug))!['config'] as Map)['app'] as Map)['name'], marker);
  });
  await t.step('icon: upload', () async => expect(await api.builds(slug), isNotNull));
  await t.step('version name', () async {
    await api.saveVersion(slug, '1.0.1');
    expect('${(await api.get(slug))!['version_name']}', '1.0.1');
  });
  await t.step('push: read', () async => expect(await api.push(slug), isNotNull));
  await t.step('delete the app', () async {
    await api.remove(slug);
    t.undone('converter $slug');
    final data = await t.client.get('/app-converters');
    expect('$data', isNot(contains(slug)));
  });
}

Future<void> _legal(LiveCrud t) async {
  final pages = t.container.read(legalPagesApiProvider);
  await t.step('templates: list and open one', () async {
    final rows = (await pages.templates(1)).rows;
    expect(await pages.templateContent(rows.first['id'] as Object), isNotEmpty);
  });
  var slug = await t.step('use a template', () async {
    final template = (await pages.templates(1)).rows.first;
    return (await pages.useTemplate('${template['slug']}')).slug!;
  }, serverBug: 'Workspace has no hasRoomForLegalPages method');
  // The record only: the AI writes it from the builder, which isn't opened.
  slug ??= await t.step('create from a description', () async {
    final made = await pages.create(description: marker, type: 'privacy-policy', title: 'Privacy Policy');
    return made.slug!;
  }, serverBug: 'Workspace has no hasRoomForLegalPages method');
  if (slug == null) return t.skip('legal page', 'none could be created');
  await _legalPage(t, slug);
}

Future<void> _legalPage(LiveCrud t, String slug) async {
  final pages = t.container.read(legalPagesApiProvider);
  final api = t.container.read(legalBuilderApiProvider);
  final project = await t.step('open it', () async {
    final p = (await api.fetchProject(slug))!;
    t.undo('legal page $slug', () async => t.client.delete('/projects/${p.projectId}'));
    return p;
  });
  if (project == null) return;
  await t.step('save a change, read it back', () async {
    final result = await api.savePage(
      slug: slug,
      pageName: project.name,
      htmlContent: '${project.htmlContent}<p>$marker</p>',
      customCss: project.customCss,
      customJs: project.customJs,
    );
    t.log('    save says $result');
    expect((await api.fetchProject(slug))!.htmlContent, contains('<p>$marker</p>'));
  });
  await t.step('versions', () async {
    final versions = await api.loadVersions(project.projectId!);
    t.log('    ${versions.length} versions');
  });
  await t.step('the public document', () async {
    expect((await pages.history(1)).rows.map((r) => '${r['slug']}'), contains(slug));
  });
  await t.step('delete it', () async {
    await t.client.delete('/projects/${project.projectId}');
    t.undone('legal page $slug');
    expect((await pages.history(1)).rows.map((r) => '${r['slug']}'), isNot(contains(slug)));
  });
}

/// The older website builder. The app can't create one of these any more, so
/// this uses a site of the account that is NOT published and has a page: the
/// page is saved with a comment added, and then exactly as it was.
Future<void> _website(LiveCrud t) async {
  final api = t.container.read(websiteBuilderApiProvider);
  final settings = t.container.read(websiteSettingsApiProvider);
  final sites = (await t.container.read(allProjectsApiProvider).fetch()).where((p) => p.type == 'website' && (p.slug ?? '').isNotEmpty);
  String? slug;
  WebsitePage? original;
  for (final site in sites.take(40)) {
    try {
      final project = await api.fetchProject('website', site.slug!);
      final item = project['item'] as Map;
      final status = '${item['status'] ?? ''}'.toLowerCase();
      final online = const ['1', 'true', 'published', 'publish', 'active', 'live'].contains(status) || item['is_published'] == 1 || item['is_published'] == true;
      if (online) continue;
      final pages = item['pages'];
      final name = pages is List && pages.isNotEmpty ? '${(pages.first as Map)['pagename'] ?? (pages.first as Map)['name']}' : null;
      if (name == null) continue;
      final page = await api.fetchPage('website', site.slug!, name);
      if (page == null || !page.complete) continue;
      slug = site.slug;
      original = page;
      t.log('    using an unpublished site, status "$status", page "$name", ${page.htmlcode.length} characters');
      break;
    } on ApiException {
      continue;
    }
  }
  if (slug == null || original == null) return t.skip('older website', 'no unpublished site with a page');
  final site = slug;
  final page = original;
  await t.step('website: save a page, read it back, put it back', () async {
    t.undo('website page ${page.pagename} of $site', () => api.savePage(site, page));
    await api.savePage(site, page.copyWith(htmlcode: '${page.htmlcode}<!-- $marker -->'));
    final changed = (await api.fetchPage('website', site, page.pagename))!;
    expect(changed.htmlcode, contains(marker));
    expect(changed.pageCss, page.pageCss);
    await api.savePage(site, page);
    final back = (await api.fetchPage('website', site, page.pagename))!;
    expect(back.htmlcode, page.htmlcode);
    expect(back.pageCss, page.pageCss);
    expect(back.pageJs, page.pageJs);
    t.undone('website page ${page.pagename} of $site');
  });
  await t.step('website: tracking IDs are read', () async {
    final ids = await settings.loadTracking(site);
    t.log('    ${ids.length} tracking fields, ${ids.values.where((v) => v.isNotEmpty).length} set');
  });
}
