import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/core/widgets/popover.dart';
import 'package:woxelo_desktop/features/shell/data/shell_data.dart';
import 'package:woxelo_desktop/features/tools/email/contact_dialog.dart';
import 'package:woxelo_desktop/features/tools/email/contact_list_contacts_screen.dart';
import 'package:woxelo_desktop/features/tools/email/create_email_campaign_screen.dart';
import 'package:woxelo_desktop/features/tools/email/editor_send_dialog.dart';
import 'package:woxelo_desktop/features/tools/email/email_api.dart';
import 'package:woxelo_desktop/features/tools/email/email_campaign_templates_screen.dart';
import 'package:woxelo_desktop/features/tools/email/email_editor_screen.dart';
import 'package:woxelo_desktop/features/tools/email/email_html_view.dart';
import 'package:woxelo_desktop/features/tools/email/email_pages_api.dart';
import 'package:woxelo_desktop/features/tools/email/generate_email_ai_dialog.dart';
import 'package:woxelo_desktop/features/tools/email/import_contacts_dialog.dart';
import 'package:woxelo_desktop/features/tools/email/template_preview_dialog.dart';

class _FakeWorkspaces extends WorkspacesController {
  @override
  Future<WorkspacesState> build() async => const WorkspacesState(list: []);
}

/// Only what the new pages read from the list pages' API.
class _FakeEmailApi implements EmailApi {
  _FakeEmailApi({this.empty = false});

  final bool empty;

  @override
  Future<List<EmailRow>> fetchMailAccounts({int page = 1, Map<String, String> filters = const {}}) async => empty
      ? []
      : [
          {'id': 1, 'senderemail': 'noreply@acme.com', 'host': 'smtp.acme.com'},
          {'id': 2, 'host': 'smtp.beta.io'},
        ];

  @override
  Future<List<EmailRow>> fetchContactLists({int page = 1, Map<String, String> filters = const {}}) async => empty
      ? []
      : [
          {'id': 7, 'name': 'Newsletter'},
          {'id': 8, 'name': ''},
        ];

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

const _templateHtml = '<table width="100%" style="background-color:#f4f4f4"><tr><td align="center">'
    '<h1 style="color:#333333">Hello there</h1><p>Body copy</p>'
    '<a href="https://acme.com" style="background-color:#3669EC;color:#ffffff;padding:10px 20px">Shop now</a>'
    '</td></tr></table>';

String _partial(String key, int n) => [
      for (var i = 1; i <= n; i++)
        '<div class="weviy-email-marketing-template" data-template="$key-template-$i"><p>$key $i</p></div>',
    ].join('\n');

/// Records every call; never touches the network.
class _FakePagesApi implements EmailPagesApi {
  _FakePagesApi({this.emptyContacts = false, this.failTemplates = false, this.failEditor = false});

  final bool emptyContacts;
  final bool failTemplates;
  bool failEditor;

  final calls = <String>[];
  final created = <Map<String, Object?>>[];
  final updated = <Map<String, Object?>>[];
  final deleted = <Object?>[];
  final imports = <String>[];
  final uploads = <(Object?, Map<String, int>)>[];
  final campaigns = <Map<String, Object?>>[];
  final campaignUpdates = <(Object?, Map<String, Object?>)>[];
  final templateQueries = <(List<String>, String)>[];
  final fromTemplate = <String>[];
  final drafts = <(String, String)>[];
  final tests = <String>[];
  final sends = <Map<String, String>>[];
  final cityQueries = <String>[];

  @override
  Future<ContactsResult> fetchContacts({int page = 1, Map<String, String> filters = const {}, Object? listId}) async {
    calls.add('fetchContacts:$listId');
    return ContactsResult(
      contacts: emptyContacts
          ? []
          : [
              {
                'id': 11,
                'first_name': 'Ada',
                'last_name': 'Lovelace',
                'email': 'ada@acme.com',
                'phone': '555',
                'country': 'France',
                'city': 'Paris',
                'status': 'active',
                'created_at': '2026-11-20T10:00:00Z',
              },
              {'id': 12, 'first_name': '', 'last_name': 'Nobody', 'email': 'n@acme.com', 'status': 'inactive'},
            ],
      pagination: const EmailPagination(total: 2),
      list: emptyContacts ? null : {'id': 7, 'name': 'VIP Customers', 'description': '<p>Top buyers</p>', 'status': 1, 'contacts_count': 42},
    );
  }

  @override
  Future<String> createContact(ContactForm form, {Object? listId}) async {
    created.add(form.toCreatePayload(listId));
    return 'Contact created successfully';
  }

  @override
  Future<String> updateContact(Object? id, ContactForm form) async {
    updated.add({'id': id, ...form.toUpdatePayload()});
    return 'Contact updated successfully';
  }

  @override
  Future<String> deleteContact(Object? id) async {
    deleted.add(id);
    return 'Contact deleted successfully';
  }

  @override
  Future<List<String>> fetchCountries() async => ['France', 'Ghana'];

  @override
  Future<List<String>> fetchCities(String country) async {
    cityQueries.add(country);
    return country == 'Ghana' ? ['Accra', 'Kumasi'] : ['Lyon', 'Paris'];
  }

  @override
  Future<String> importContacts(CsvFile file) async {
    imports.add(file.name);
    return 'File uploaded successfully';
  }

  @override
  Future<String> uploadImportedContact(Object? listId, Map<String, int> mapping, CsvFile file) async {
    uploads.add((listId, mapping));
    return 'Contacts imported successfully';
  }

  @override
  Future<EmailRow> fetchEmailCampaignById(Object? id) async => {
        'id': id,
        'subject': '"Spring Sale"',
        'body': '<p>Hello <strong>friends</strong></p>',
        'mail_account_id': 1,
        'list_id': 7,
        'schedule_datetime': '2026-04-15 02:04:00.000000',
      };

  @override
  Future<String> createEmailCampaignScratch(CampaignPayload payload) async {
    campaigns.add(payload.toJson());
    return 'Campaign created successfully';
  }

  @override
  Future<String> updateEmailCampaign(Object? id, CampaignPayload payload) async {
    campaignUpdates.add((id, payload.toJson()));
    return 'Campaign updated successfully';
  }

  @override
  Future<({String subject, String body})> generateEmailWithAI(
      {required String emailType, required String title, required String description}) async {
    calls.add('ai:$emailType:$title');
    return (subject: 'Big Summer Sale', body: '<html><head><style>p{}</style></head><body><p>Summer is here</p></body></html>');
  }

  @override
  Future<List<EmailTemplate>> fetchEmailCampaignTemplates({List<String> types = const [], String search = ''}) async {
    templateQueries.add((types, search));
    if (failTemplates) throw const ApiException('Templates are down');
    final all = [
      ...parseEmailTemplatesHtml(_partial('basic', 5), 'basic-templates', 'Basic'),
      ...parseEmailTemplatesHtml(_partial('welcome', 2), 'welcome-templates', 'Welcome'),
    ];
    return [
      for (final t in all)
        if ((types.isEmpty || types.contains(t.type)) && (search.isEmpty || t.name.toLowerCase().contains(search))) t,
    ];
  }

  @override
  Future<String> fetchEmailTemplateSingle(String partial, String section) async {
    calls.add('single:$partial/$section');
    return _templateHtml;
  }

  @override
  Future<String> createEmailCampaignFromTemplate(String html) async {
    fromTemplate.add(html);
    return 'new-slug';
  }

  @override
  Future<EditorCampaign> loadEditorCampaign(String slug) async {
    calls.add('load:$slug');
    if (failEditor) throw const ApiException('Campaign not found');
    return EditorCampaign(
      campaign: {'slug': slug, 'subject': 'Launch', 'body': _templateHtml},
      mailAccounts: [
        {'id': 3, 'senderemail': 'team@acme.com'},
      ],
      lists: [
        {'id': 7, 'name': 'Newsletter'},
      ],
    );
  }

  @override
  Future<String> saveTemplateDraft(String slug, String body) async {
    drafts.add((slug, body));
    return 'Draft saved successfully';
  }

  @override
  Future<String> sendTestEmail(String body) async {
    tests.add(body);
    return 'Test email sent successfully';
  }

  @override
  Future<String> sendCampaign(SendCampaignForm form) async {
    sends.add(form.toFields());
    return 'Email sent successfully';
  }

  @override
  Future<String> generateSubject(String content) async {
    calls.add('subject:$content');
    return 'AI Subject';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

class _FakeBrowser implements EmailBrowser {
  final editors = <(String, String)>[];
  final htmls = <String>[];

  @override
  Uri visualEditorUri(String slug, {String type = ''}) => Uri.parse('https://app.test/email-editor/index.html?slug=$slug');

  @override
  Future<bool> openVisualEditor(String slug, {String type = ''}) async {
    editors.add((slug, type));
    return true;
  }

  @override
  Future<bool> openHtml(String html, {String name = 'email-preview'}) async {
    htmls.add(html);
    return true;
  }
}

class _Env {
  _Env({bool emptyLists = false, _FakePagesApi? pages})
      : email = _FakeEmailApi(empty: emptyLists),
        pages = pages ?? _FakePagesApi();

  final _FakeEmailApi email;
  final _FakePagesApi pages;
  final browser = _FakeBrowser();
  final links = <String>[];
  CsvFile? nextCsv;
}

Future<void> _pump(WidgetTester tester, Widget screen, {required bool dark, required _Env env}) async {
  tester.view.physicalSize = const Size(1360, 860);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      workspacesProvider.overrideWith(_FakeWorkspaces.new),
      emailApiProvider.overrideWithValue(env.email),
      emailPagesApiProvider.overrideWithValue(env.pages),
      emailBrowserProvider.overrideWithValue(env.browser),
      emailLinkProvider.overrideWithValue((_, path) async => env.links.add(path)),
      csvPickerProvider.overrideWithValue(() async => env.nextCsv),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: Scaffold(body: screen),
    ),
  ));
  await _wait(tester);
}

/// 10 × 100ms — the pages run endless spinner/pulse animations, so no settle.
Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await _wait(tester);
}

Finder _fieldIn(Type dialog, int index) =>
    find.descendant(of: find.byType(dialog), matching: find.byType(TextField)).at(index);

/// An entry of the open dropdown (the overlay sits under its anchor in the
/// element tree, so `.last` can land on page text instead).
Finder _inPopover(String text) => find.descendant(of: find.byType(PopoverCard), matching: find.text(text));

/// Toasts sit over the bottom of the page; clear them before tapping there.
Future<void> _clearToasts(WidgetTester tester) async {
  for (final s in tester.stateList<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))) {
    s.clearSnackBars();
  }
  await _wait(tester);
}

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  group('helpers', () {
    test('CSV parsing, auto-mapping and the backend mapping', () {
      final csv = parseCsv('First Name,Last Name,"Email, work",Phone\r\nAda,Lovelace,"ada@x.com",555\r\n,,,\r\nBob,,b@x.com,\r\n');
      expect(csv.headers, ['First Name', 'Last Name', 'Email, work', 'Phone']);
      expect(csv.rows.length, 2);
      expect(csv.rows.first, ['Ada', 'Lovelace', 'ada@x.com', '555']);
      expect(parseCsv('only,a,header').headers, isEmpty);
      final map = autoMapColumns(csv.headers);
      expect(map, {'first_name': 0, 'last_name': 1, 'email': 2, 'phone': 3});
      expect(backendMapping(map),
          {'import_firstname': 1, 'import_lastname': 2, 'import_email': 3, 'import_phone': 4});
    });

    test('template parsing, HTML unwrapping, brand colours', () {
      final ts = parseEmailTemplatesHtml(_partial('basic', 3), 'basic-templates', 'Basic');
      expect(ts.map((t) => t.name), ['Basic Template 1', 'Basic Template 2', 'Basic Template 3']);
      expect(ts.first.id, 'basic-templates__basic-template-1');
      expect(ts.first.section, 'basic-template-1');
      expect(ts.first.htmlContent, contains('basic 1'));
      expect(unwrapHtml(jsonEncode({'html': '<b>x</b>'})), '<b>x</b>');
      expect(unwrapHtml('<b>raw</b>'), '<b>raw</b>');
      expect(unwrapHtml({'data': '<i>y</i>'}), '<i>y</i>');
      const html = '<td style="background-color: #f4f4f4"><a style="background-color:#fff">x</a></td>';
      final branded = applyBrandColor(html, '#e74c3c');
      expect(branded, contains('background-color: #e74c3c'));
      expect(branded, contains('background-color:#fff'));
      expect(applyBrandColor(html, null), html);
    });

    test('payloads and text helpers', () {
      const form = ContactForm(firstName: ' Ada ', email: 'a@x.com ', city: 'Paris');
      expect(form.toCreatePayload('7'), {
        'first_name': 'Ada',
        'last_name': '',
        'email': 'a@x.com',
        'phone': '',
        'country': '',
        'city': 'Paris',
        'address': '',
        'status': 'active',
        'list_id': '7',
      });
      const payload = CampaignPayload(
          deliveryType: 'free', mailAccountId: '3', listId: '7', subject: ' Hi ', body: 'Text ', scheduleDatetime: '');
      expect(payload.toJson(), {
        'delivery_type': 'free',
        'mail_account_id': 3,
        'list_id': 7,
        'subject': 'Hi',
        'body': 'Text',
        'schedule_datetime': null,
      });
      expect(parseRecipientEmails('a@x.com\n\n nope \n b@y.com '), ['a@x.com', 'b@y.com']);
      expect(editorTextToPlain('Hello **world**\n\nSecond'), 'Hello world\n\nSecond');
      expect(htmlToEditorText('<html><head><style>x{}</style></head><body><table><tr><td><p>Hi <b>you</b></p></td></tr></table></body></html>'),
          'Hi **you**');
      expect(emailHtmlPlainText(_templateHtml), 'Hello there Body copy Shop now');
      expect(parseCssColor('#fff'), const Color(0xFFFFFFFF));
      expect(parseCssColor('rgba(255, 0, 0, 0.5)'), const Color.fromARGB(128, 255, 0, 0));
      expect(parseCssLength('12pt'), 16);
      expect(isQuotaMessage('You have run out of tokens'), isTrue);
      expect(editorErrorText('Bad Request', 'fallback'), 'fallback');
      expect(isEditorQuotaMessage('Please upgrade your plan'), isTrue);
    });
  });

  testWidgets('email HTML renders natively without layout errors', (tester) async {
    tester.view.physicalSize = const Size(1360, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const html = '<!DOCTYPE html><html><head><style>.x{color:red}</style></head><body>'
        '<table width="660" align="center" cellpadding="8" style="background-color:#ffffff;border:1px solid #ddd">'
        '<tr><td width="50%" style="background:#eee"><img src="https://img.test/a.png" width="300" height="100"></td>'
        '<td width="50%"><h2>Two columns</h2><ul><li>One</li><li>Two</li></ul></td></tr>'
        '<tr><td colspan="2"><p style="font-size:18px;text-align:center">Centered &amp; <span style="color:#c00">red</span>'
        '<br>Line two</p><hr><a href="https://acme.com" style="display:inline-block;padding:12px;background-color:#3669EC;'
        'border-radius:6px;color:#fff">Click me</a><p style="display:none">hidden</p></td></tr></table></body></html>';
    for (final width in [660.0, 375.0]) {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: SizedBox(width: width, child: const EmailHtmlView(html: html))),
        ),
      ));
      await tester.pump();
      expect(find.text('Two columns'), findsOneWidget);
      expect(find.textContaining('Centered & red', findRichText: true), findsOneWidget);
      expect(find.text('Click me', findRichText: true), findsOneWidget);
      expect(find.textContaining('hidden', findRichText: true), findsNothing);
      expect(find.text('•'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const MaterialApp(home: SizedBox(width: 200, height: 200, child: EmailHtmlThumbnail(html: html))));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    // ── contacts/[listId] ────────────────────────────────────────────────────

    testWidgets('contacts page: header, table, filter, edit and delete ($mode)', (tester) async {
      final env = _Env();
      await _pump(tester, const ContactListContactsScreen(listId: '7'), dark: dark, env: env);

      expect(env.pages.calls, ['fetchContacts:7']);
      expect(find.text('VIP Customers'), findsOneWidget);
      expect(find.text('Top buyers'), findsOneWidget);
      expect(find.text('42 contacts'), findsOneWidget);
      expect(find.text('Import contact'), findsOneWidget);
      expect(find.text('Add contact'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _tap(tester, find.byTooltip('List view'));
      expect(find.text('FIRST NAME'), findsOneWidget);
      expect(find.text('Ada'), findsOneWidget);
      expect(find.text('—'), findsWidgets); // blank first name / phone
      expect(find.text('Inactive'), findsOneWidget);
      expect(find.text('11/20/2026'), findsOneWidget);

      // Status filter: Inactive leaves one row.
      await _tap(tester, find.text('Contact status'));
      await _tap(tester, _inPopover('Inactive'));
      expect(find.text('Ada'), findsNothing);
      expect(find.text('Nobody'), findsOneWidget);
      await _tap(tester, find.text('Contact status'));
      await _tap(tester, _inPopover('Active'));
      expect(find.text('Ada'), findsOneWidget);
      expect(find.text('Nobody'), findsNothing);
      await _tap(tester, find.text('Contact status'));
      await _tap(tester, _inPopover('All'));
      expect(find.text('Nobody'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Edit: the modal opens filled in, keeps the saved city, saves through the API.
      await _tap(tester, find.byTooltip('Actions').first);
      await _tap(tester, find.text('Edit'));
      expect(find.text('Edit Contact'), findsOneWidget);
      expect(find.text('ada@acme.com'), findsWidgets);
      expect(env.pages.cityQueries, ['France']);
      expect(find.text('Paris'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _tap(tester, find.text('Save Changes'));
      expect(env.pages.updated.single['id'], 11);
      expect(env.pages.updated.single['city'], 'Paris');
      expect(env.pages.updated.single['email'], 'ada@acme.com');
      await _wait(tester);
      await _wait(tester);
      expect(find.text('Edit Contact'), findsNothing);
      expect(env.pages.calls.where((c) => c.startsWith('fetchContacts')).length, 2); // reloaded

      // Delete: no confirmation, the row goes.
      await _tap(tester, find.byTooltip('Actions').first);
      await _tap(tester, find.text('Delete'));
      expect(env.pages.deleted, [11]);
      expect(find.text('Ada'), findsNothing);
      expect(find.text('Contact deleted successfully'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('contacts page: empty state and add-contact validation ($mode)', (tester) async {
      final env = _Env(pages: _FakePagesApi(emptyContacts: true));
      await _pump(tester, const ContactListContactsScreen(listId: '9'), dark: dark, env: env);
      expect(find.text('Contacts Management'), findsOneWidget);
      expect(find.text('No contacts yet'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _tap(tester, find.text('Add contact'));
      expect(find.text('Input and Save New Contact Information Seamlessly'), findsOneWidget);
      expect(find.text('Select a country first'), findsOneWidget);
      final addButton = find.text('Add Contact').last; // the title says it too
      await _tap(tester, addButton);
      expect(find.text('First name is required'), findsOneWidget);
      expect(find.text('Email is required'), findsOneWidget);
      expect(env.pages.created, isEmpty);

      await tester.enterText(_fieldIn(ContactDialog, 0), 'Grace');
      await tester.enterText(_fieldIn(ContactDialog, 2), 'not-an-email');
      await _tap(tester, addButton);
      expect(find.text('First name is required'), findsNothing);
      expect(find.text('Enter a valid email address'), findsOneWidget);
      await tester.enterText(_fieldIn(ContactDialog, 2), 'grace@navy.mil');
      await _wait(tester);

      // Country → its cities load; pick one.
      await _tap(tester, find.text('Select Country'));
      await _tap(tester, _inPopover('Ghana'));
      expect(env.pages.cityQueries, ['Ghana']);
      await _tap(tester, find.text('Select City'));
      await _tap(tester, _inPopover('Accra'));
      expect(tester.takeException(), isNull);

      await _tap(tester, addButton);
      expect(env.pages.created.single, {
        'first_name': 'Grace',
        'last_name': '',
        'email': 'grace@navy.mil',
        'phone': '',
        'country': 'Ghana',
        'city': 'Accra',
        'address': '',
        'status': 'active',
        'list_id': '9',
      });
      expect(find.text('Contact created successfully'), findsOneWidget);
      await _wait(tester);
      await _wait(tester);
      expect(find.text('Input and Save New Contact Information Seamlessly'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('contacts page: CSV import, mapping and upload ($mode)', (tester) async {
      final env = _Env();
      await _pump(tester, const ContactListContactsScreen(listId: '7'), dark: dark, env: env);

      await _tap(tester, find.text('Import contact'));
      expect(find.text('Import Contacts'), findsOneWidget);
      expect(find.text('No file chosen'), findsOneWidget);
      expect(find.textContaining('Drop your CSV here', findRichText: true), findsOneWidget);

      // A non-CSV is refused.
      env.nextCsv = CsvFile(name: 'people.txt', bytes: utf8.encode('a,b\n1,2'));
      await _tap(tester, find.text('Browse…'));
      expect(find.text('Please select a valid CSV file.'), findsOneWidget);
      expect(find.text('No file chosen'), findsOneWidget);

      env.nextCsv = CsvFile(
          name: 'people.csv',
          bytes: utf8.encode('First Name,Surname,E-mail address,Email\nAda,Lovelace,x,ada@x.com\nBob,Smith,y,bob@x.com\n'));
      await _tap(tester, find.text('Browse…'));
      expect(find.text('people.csv'), findsOneWidget);
      expect(find.text('PREVIEW (2 ROWS DETECTED)'), findsOneWidget);
      expect(find.text('Column 4'), findsOneWidget);
      expect(find.text('ada@x.com'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _tap(tester, find.text('Import Contact'));
      expect(env.pages.imports, ['people.csv']);
      expect(find.textContaining('Map CSV columns to contact fields', findRichText: true), findsOneWidget);
      // Auto-mapped by header name (exact "Email" beats "E-mail address").
      expect(find.textContaining('→ First Name', findRichText: true), findsOneWidget);
      expect(find.textContaining('→ Email', findRichText: true), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Map Last Name by hand: column 2.
      await _tap(tester, find.text('— Skip —').first);
      await _tap(tester, _inPopover('Column 2'));
      expect(find.textContaining('→ Surname', findRichText: true), findsOneWidget);

      // Back and forward keep the file.
      await _tap(tester, find.text('← Back'));
      expect(find.text('people.csv'), findsOneWidget);
      await _tap(tester, find.text('Import Contact'));

      await _tap(tester, find.text('Upload Contacts'));
      expect(env.pages.uploads.single.$1, '7');
      // "E-mail address" contains "address": the web's contains-match maps it too.
      expect(env.pages.uploads.single.$2,
          {'import_firstname': 1, 'import_lastname': 2, 'import_email': 4, 'import_address': 3});
      expect(find.text('Contacts imported successfully'), findsOneWidget);
      await _wait(tester);
      await _wait(tester);
      expect(find.text('Import Contacts'), findsNothing);
      expect(env.pages.calls.where((c) => c.startsWith('fetchContacts')).length, 2);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('CSV import refuses an unmapped required field ($mode)', (tester) async {
      final env = _Env();
      await _pump(tester, const ContactListContactsScreen(listId: '7'), dark: dark, env: env);
      await _tap(tester, find.text('Import contact'));
      env.nextCsv = CsvFile(name: 'x.csv', bytes: utf8.encode('name,mail\nAda,a@x.com\n'));
      await _tap(tester, find.text('Browse…'));
      await _tap(tester, find.text('Import Contact'));
      await _tap(tester, find.text('Upload Contacts'));
      expect(find.text('Please map required fields: First Name, Email'), findsOneWidget);
      expect(env.pages.uploads, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _wait(tester);
      expect(find.text('Import Contacts'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    // ── create-email-campaign ────────────────────────────────────────────────

    testWidgets('create campaign: validation, create and reset ($mode)', (tester) async {
      final env = _Env();
      await _pump(tester, const CreateEmailCampaignScreen(), dark: dark, env: env);

      expect(find.text('Create New Campaign'), findsOneWidget);
      expect(find.text('Create Email With AI'), findsOneWidget);
      expect(find.text('Mail Account'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Validation, in the web's order.
      Future<void> submit() async {
        await _clearToasts(tester);
        await _tap(tester, find.text('Create Campaign'));
      }

      await submit();
      expect(find.text('Please select a contact list.'), findsOneWidget);
      await _tap(tester, find.text('Select List'));
      expect(_inPopover('List #8'), findsOneWidget);
      await _tap(tester, _inPopover('Newsletter'));
      await submit();
      expect(find.text('Please enter an email subject.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(0), 'Black Friday');
      await submit();
      expect(find.text('Please write the email body.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(1), 'Hello **all**\n\nSee you');
      await submit();
      expect(find.text('Please select a mail account for free IP delivery.'), findsOneWidget);
      await _tap(tester, find.text('Select Mail Account'));
      expect(_inPopover('smtp.beta.io'), findsOneWidget);
      await _tap(tester, _inPopover('noreply@acme.com'));
      expect(env.pages.campaigns, isEmpty);
      expect(tester.takeException(), isNull);

      await submit();
      expect(env.pages.campaigns.single, {
        'delivery_type': 'free',
        'mail_account_id': 1,
        'list_id': 7,
        'subject': 'Black Friday',
        'body': 'Hello all\n\nSee you',
        'schedule_datetime': null,
      });
      expect(find.text('Campaign created successfully'), findsOneWidget);
      // The form resets for the next campaign.
      expect(find.text('Select List'), findsOneWidget);
      expect(find.text('Black Friday'), findsNothing);
      expect(env.links, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('create campaign: empty dropdown notes ($mode)', (tester) async {
      final env = _Env(emptyLists: true);
      await _pump(tester, const CreateEmailCampaignScreen(), dark: dark, env: env);
      expect(find.text('No mail accounts found. Please add one first.'), findsOneWidget);
      expect(find.text('No lists found. Please create a contact list first.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('create campaign: generate with AI and use it ($mode)', (tester) async {
      final env = _Env();
      String? clipboard;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') clipboard = (call.arguments as Map)['text'] as String?;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await _pump(tester, const CreateEmailCampaignScreen(), dark: dark, env: env);

      await _tap(tester, find.text('Create Email With AI'));
      expect(find.text('Generate Email With AI'), findsOneWidget);
      // Generate is disabled until there is a title.
      await _tap(tester, find.text('Generate'));
      expect(env.pages.calls.where((c) => c.startsWith('ai:')), isEmpty);

      await _tap(tester, find.text('Welcome Email'));
      await _tap(tester, _inPopover('Newsletter'));
      await tester.enterText(_fieldIn(GenerateEmailAiDialog, 0), 'Summer Sale 2026');
      await _wait(tester);
      await _tap(tester, find.text('Generate'));
      expect(env.pages.calls, contains('ai:Newsletter:Summer Sale 2026'));
      expect(find.text('GENERATED EMAIL'), findsOneWidget);
      expect(find.text('Big Summer Sale'), findsOneWidget);
      expect(find.text('Summer is here'), findsOneWidget); // native preview
      expect(find.text('660px template'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _tap(tester, find.byTooltip('Open in browser'));
      expect(env.browser.htmls.single, contains('Summer is here'));
      await _tap(tester, find.text('Copy'));
      expect(find.text('Copied'), findsOneWidget);
      expect(clipboard, 'Big Summer Sale');
      await _tap(tester, find.text('Copy HTML'));
      expect(clipboard, contains('Summer is here'));

      await _tap(tester, find.text('Use This Email'));
      expect(find.text('Generate Email With AI'), findsNothing);
      expect(find.text('Big Summer Sale'), findsOneWidget); // subject field
      expect(find.text('Summer is here'), findsOneWidget); // body field
      expect(tester.takeException(), isNull);
      await _wait(tester);
      await _wait(tester);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('create campaign: edit mode prefill and save ($mode)', (tester) async {
      final env = _Env();
      await _pump(tester, const CreateEmailCampaignScreen(editId: '31'), dark: dark, env: env);

      expect(find.text('Edit Campaign'), findsOneWidget);
      expect(find.text('Regenerate With AI'), findsOneWidget);
      expect(find.text('Spring Sale'), findsOneWidget); // quotes stripped
      expect(find.text('Hello **friends**'), findsOneWidget);
      expect(find.text('Newsletter'), findsOneWidget);
      expect(find.text('noreply@acme.com'), findsOneWidget);
      expect(find.text('04/15/2026, 02:04 AM'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _tap(tester, find.text('Save Changes'));
      final (id, body) = env.pages.campaignUpdates.single;
      expect(id, '31');
      expect(body['subject'], 'Spring Sale');
      expect(body['body'], 'Hello friends');
      expect(body['schedule_datetime'], '2026-04-15T02:04');
      expect(find.text('Campaign updated successfully'), findsOneWidget);
      await _wait(tester);
      await _wait(tester);
      expect(env.links, ['/email-campaigns']);

      await _tap(tester, find.text('Cancel'));
      expect(env.links, ['/email-campaigns', '/email-campaigns']);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    // ── email-campaign-templates ─────────────────────────────────────────────

    testWidgets('templates: groups, filter, search and use ($mode)', (tester) async {
      final env = _Env();
      await _pump(tester, const EmailCampaignTemplatesScreen(), dark: dark, env: env);

      expect(env.pages.templateQueries.single, (const <String>[], ''));
      expect(find.text('Basic'), findsOneWidget);
      expect(find.text('Welcome'), findsOneWidget);
      expect(find.text('7 templates'), findsOneWidget);
      expect(find.text('FREE'), findsNWidgets(6)); // 4 basic + 2 welcome
      expect(find.text('See all (5)'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _tap(tester, find.text('See all (5)'));
      expect(find.text('Basic Template 5'), findsOneWidget);
      expect(find.text('Show less'), findsOneWidget);
      await _tap(tester, find.text('Show less'));
      expect(find.text('Basic Template 5'), findsNothing);

      // Type filter (multi-select, stays open).
      await _tap(tester, find.text('All types'));
      await _tap(tester, _inPopover('Welcome'));
      expect(env.pages.templateQueries.last.$1, ['Welcome']);
      await _tap(tester, _inPopover('Basic'));
      expect(env.pages.templateQueries.last.$1, ['Welcome', 'Basic']);
      expect(find.text('2 selected'), findsOneWidget);
      await tester.tapAt(const Offset(1300, 800));
      await _wait(tester);
      await _tap(tester, find.text('Clear'));
      expect(find.text('All types'), findsOneWidget);
      expect(env.pages.templateQueries.last.$1, isEmpty);

      // Search (debounced): nothing matches.
      await tester.enterText(find.byType(TextField).first, 'zzz');
      await tester.pump(const Duration(milliseconds: 450));
      await _wait(tester);
      expect(env.pages.templateQueries.last.$2, 'zzz');
      expect(find.text('No templates found'), findsOneWidget);
      expect(find.text('Try adjusting your filters or search term.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '');
      await tester.pump(const Duration(milliseconds: 450));
      await _wait(tester);

      // Use on a card: full HTML → campaign → editor.
      await _tap(tester, find.byTooltip('Use Welcome Template 2'));
      expect(env.pages.calls, contains('single:welcome-templates/welcome-template-2'));
      expect(env.pages.fromTemplate.single, _templateHtml);
      expect(env.links, ['/email-editor/new-slug']);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('templates: preview modal, views, brand colours, use ($mode)', (tester) async {
      final env = _Env();
      await _pump(tester, const EmailCampaignTemplatesScreen(), dark: dark, env: env);

      await _tap(tester, find.text('Preview').first);
      expect(find.text('Email Template Preview'), findsOneWidget);
      expect(find.text('Basic Template 1'), findsWidgets);
      expect(env.pages.calls, contains('single:basic-templates/basic-template-1'));
      expect(find.text('Hello there'), findsOneWidget);
      expect(find.text('Apply your brand colors'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _tap(tester, find.text('Mobile'));
      expect(tester.takeException(), isNull);
      await _tap(tester, find.text('Desktop'));

      await _tap(tester, find.byTooltip('Apply Red background'));
      expect(find.text('Reset to original'), findsOneWidget);
      await _tap(tester, find.byTooltip('Open in browser'));
      expect(env.browser.htmls.single, contains('background-color: #e74c3c'));
      await _tap(tester, find.text('Reset to original'));
      expect(find.text('Reset to original'), findsNothing);

      await _tap(tester, find.text('Edit colors'));
      expect(find.text('Open the template in the email editor to edit its colors.'), findsOneWidget);

      await _tap(tester, find.text('Use this template'));
      expect(env.pages.fromTemplate.single, _templateHtml);
      expect(env.links, ['/email-editor/new-slug']);
      expect(find.text('Email Template Preview'), findsNothing);
      expect(tester.takeException(), isNull);

      // Esc closes the preview.
      await _tap(tester, find.text('Preview').first);
      expect(find.text('Email Template Preview'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _wait(tester);
      expect(find.text('Email Template Preview'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('templates: load error and retry ($mode)', (tester) async {
      final env = _Env(pages: _FakePagesApi(failTemplates: true));
      await _pump(tester, const EmailCampaignTemplatesScreen(), dark: dark, env: env);
      expect(find.text('Templates are down'), findsOneWidget);
      await _tap(tester, find.text('Retry'));
      expect(env.pages.templateQueries.length, 2);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    // ── email-editor/[slug] ──────────────────────────────────────────────────

    testWidgets('editor: load, design/HTML, browser hand-offs, draft, test ($mode)', (tester) async {
      final env = _Env();
      await _pump(tester, const EmailEditorScreen(slug: 'abc', type: 'funnel'), dark: dark, env: env);

      expect(env.pages.calls, ['load:abc']);
      expect(find.text('Email Editor'), findsOneWidget);
      expect(find.text('Launch'), findsOneWidget);
      expect(find.text('Hello there'), findsOneWidget); // native rendering
      expect(tester.takeException(), isNull);

      await _tap(tester, find.byTooltip('Toggle mobile screen view'));
      expect(find.text('Hello there'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _tap(tester, find.text('Open visual editor'));
      expect(env.browser.editors.single, ('abc', 'funnel'));
      await _tap(tester, find.text('Preview'));
      expect(env.browser.htmls.single, _templateHtml);

      // HTML tab: edit the source → unsaved; the visual editor waits for a save.
      await _tap(tester, find.text('HTML'));
      await tester.enterText(find.byType(TextField).first, '<p>Edited body</p>');
      await _wait(tester);
      expect(find.text('Unsaved'), findsOneWidget);
      await _tap(tester, find.text('Open visual editor'));
      expect(find.text('Save as Draft first — the visual editor opens the saved design.'), findsOneWidget);
      expect(env.browser.editors.length, 1);
      await _tap(tester, find.text('Design'));
      expect(find.text('Edited body'), findsOneWidget);

      // Send menu → Save as Draft.
      await _tap(tester, find.text('Send'));
      expect(find.text('Schedule Send'), findsOneWidget);
      await _tap(tester, find.text('Save as Draft'));
      expect(env.pages.drafts.single, ('abc', '<p>Edited body</p>'));
      expect(find.text('Draft saved successfully'), findsOneWidget);
      expect(find.text('Unsaved'), findsNothing);

      // Send Test Email.
      await _tap(tester, find.text('Send'));
      await _tap(tester, find.text('Send Test Email'));
      expect(env.pages.tests.single, '<p>Edited body</p>');
      expect(find.text('Test email sent successfully'), findsOneWidget);

      // Empty Page (confirmed) blanks the design.
      await _tap(tester, find.text('Empty Page'));
      expect(find.text('Are you sure you want to empty everything in this page?'), findsOneWidget);
      await _tap(tester, find.text('Empty Page').last);
      expect(find.text('This email is empty'), findsOneWidget);
      expect(find.text('Unsaved'), findsOneWidget);

      // Reload with unsaved changes asks first, then reloads.
      await _tap(tester, find.byTooltip('Reload design'));
      expect(find.text('Discard unsaved changes?'), findsOneWidget);
      await _tap(tester, find.text('Reload'));
      expect(env.pages.calls, ['load:abc', 'load:abc']);
      expect(find.text('Hello there'), findsOneWidget);

      await _tap(tester, find.byTooltip('Back to campaigns'));
      expect(env.links, ['/email-campaigns']);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('editor: send now and schedule send ($mode)', (tester) async {
      final env = _Env();
      await _pump(tester, const EmailEditorScreen(slug: 'abc'), dark: dark, env: env);

      await _tap(tester, find.text('Send'));
      await _tap(tester, find.text('Send Now'));
      expect(find.text('Send Email Campaign'), findsOneWidget);
      expect(find.text('Email List (0 emails):'), findsOneWidget);
      // The subject starts from the campaign's.
      expect(find.text('Launch'), findsWidgets);
      await tester.enterText(_fieldIn(EditorSendDialog, 1), '');
      await _tap(tester, find.text('Send Campaign'));
      expect(find.text('Please select an SMTP account.'), findsOneWidget);
      expect(find.text('Subject is required.'), findsOneWidget);
      expect(find.text('Please enter at least one valid email address.'), findsOneWidget);
      expect(env.pages.sends, isEmpty);
      expect(tester.takeException(), isNull);

      await _tap(tester, find.text('Select Mail Account'));
      await _tap(tester, _inPopover('team@acme.com'));
      expect(find.text('Please select an SMTP account.'), findsNothing);
      await tester.enterText(_fieldIn(EditorSendDialog, 0), 'a@x.com\nnot an email\nb@y.com');
      await _wait(tester);
      expect(find.text('Email List (2 emails):'), findsOneWidget);
      expect(find.text('2. b@y.com'), findsOneWidget);

      await _tap(tester, find.text('Generate Subject'));
      expect(env.pages.calls.last, 'subject:Hello there Body copy Shop now');
      expect(find.text('AI Subject'), findsOneWidget);

      // Unchecking the only recipient mode is refused; the other switches.
      await _tap(tester, find.text('Enter emails manually'));
      expect(find.text('Email Addresses (one per line)'), findsOneWidget);
      await _tap(tester, find.text('Use existing list'));
      expect(find.text('Select Email List'), findsOneWidget);
      await _tap(tester, find.text('Send Campaign'));
      expect(find.text('Please select an email list.'), findsOneWidget);
      await _tap(tester, find.text('Enter emails manually'));
      expect(find.text('Email List (2 emails):'), findsOneWidget);

      await _tap(tester, find.text('Send Campaign'));
      final sent = env.pages.sends.single;
      expect(sent['mailaccount_id'], '3');
      expect(sent['list'], 'a@x.com, b@y.com');
      expect(sent['recipientDetails'], 'manually');
      expect(sent['subject'], 'AI Subject');
      expect(sent['status'], '4');
      expect(sent['slug'], 'abc');
      expect(sent['body'], _templateHtml);
      expect(sent['schedule_datetime'], matches(RegExp(r'^\d{4}-\d\d-\d\dT\d\d:\d\d$')));
      expect(find.text('Send Email Campaign'), findsNothing);
      expect(find.text('Email sent successfully'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Schedule Send: its own title and button, a date field, an existing list.
      await _tap(tester, find.text('Send'));
      await _tap(tester, find.text('Schedule Send'));
      expect(find.text('Schedule Email Campaign'), findsOneWidget);
      expect(find.text('Schedule DateTime'), findsOneWidget);
      expect(find.text('Schedule Campaign'), findsOneWidget);
      await _tap(tester, find.text('Select Mail Account'));
      await _tap(tester, _inPopover('team@acme.com'));
      await _tap(tester, find.text('Use existing list'));
      await _tap(tester, find.text('Select a list'));
      await _tap(tester, _inPopover('Newsletter'));
      await _tap(tester, find.text('Schedule Campaign'));
      expect(env.pages.sends.last['list'], '7');
      expect(env.pages.sends.last['recipientDetails'], 'existing');
      expect(env.pages.sends.last['subject'], 'Launch');
      expect(find.text('Schedule Email Campaign'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('editor: load failure and retry ($mode)', (tester) async {
      final pages = _FakePagesApi(failEditor: true);
      final env = _Env(pages: pages);
      await _pump(tester, const EmailEditorScreen(slug: 'gone'), dark: dark, env: env);
      expect(find.text('Campaign not found'), findsOneWidget);
      pages.failEditor = false;
      await _tap(tester, find.text('Retry'));
      expect(find.text('Email Editor'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  test('preview helpers exported for the lead', () {
    expect(brandColors.length, 6);
    expect(templateEmailTypes.length, 10);
    expect(aiEmailTypes.length, 20);
    expect(emptyEmailDesign, contains('woxelo-email-marketing-template'));
    expect(contactImportFields.where((f) => f.$3).map((f) => f.$1), ['first_name', 'email']);
  });
}
