import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/features/shell/data/shell_data.dart';
import 'package:woxelo_desktop/features/tools/email/contact_list_dialog.dart';
import 'package:woxelo_desktop/features/tools/email/contact_lists_screen.dart';
import 'package:woxelo_desktop/features/tools/email/create_automation_dialog.dart';
import 'package:woxelo_desktop/features/tools/email/email_api.dart';
import 'package:woxelo_desktop/features/tools/email/email_automation_screen.dart';
import 'package:woxelo_desktop/features/tools/email/email_campaigns_screen.dart';
import 'package:woxelo_desktop/features/tools/email/email_widgets.dart';
import 'package:woxelo_desktop/features/tools/email/mail_accounts_screen.dart';

class _FakeWorkspaces extends WorkspacesController {
  @override
  Future<WorkspacesState> build() async => const WorkspacesState(list: []);
}

/// Records every call; never touches the network (nothing is ever sent).
class _FakeEmailApi implements EmailApi {
  _FakeEmailApi({this.empty = false});

  final bool empty;
  final createdAccounts = <Map<String, Object?>>[];
  final createdLists = <Map<String, String>>[];
  final deleted = <Object?>[];
  final bulkDeleted = <List<Object>>[];
  int scratchCalls = 0;

  @override
  Future<List<EmailRow>> fetchMailAccounts({int page = 1, Map<String, String> filters = const {}}) async => empty
      ? []
      : [
          {
            'id': 1,
            'host': 'smtp.acme.com',
            'username': 'mailer',
            'port': 587,
            'encryption_type': 'tls',
            'sendername': 'Acme',
            'senderemail': 'noreply@acme.com',
            'status': 'active',
            'created_at': '2026-11-20T10:00:00Z',
          },
          {'id': 2, 'host': 'smtp.beta.io', 'username': 'beta', 'port': '465', 'encryption_type': 'ssl', 'status': 'inactive'},
        ];

  @override
  Future<String> createMailAccount(MailAccountForm form) async {
    createdAccounts.add(form.toPayload());
    return 'Mail account created successfully';
  }

  @override
  Future<String> updateMailAccount(Object? id, MailAccountForm form) async => 'Mail account updated successfully';

  @override
  Future<String> deleteMailAccount(Object? id) async {
    deleted.add(id);
    return 'Mail account deleted successfully';
  }

  @override
  Future<List<EmailRow>> fetchContactLists({int page = 1, Map<String, String> filters = const {}}) async => empty
      ? []
      : [
          {'id': 7, 'name': 'Newsletter', 'contacts': 12, 'status': 1, 'description': '<p>Monthly news</p>'},
          {'id': 8, 'name': 'Leads', 'contacts_count': 3, 'status': 'inactive', 'created_at': '2026-11-01T00:00:00Z'},
        ];

  @override
  Future<String> createContactList({required String name, required String description, required String status}) async {
    createdLists.add({'name': name, 'description': description, 'status': status});
    return ' list created successfully';
  }

  @override
  Future<String> updateContactList(Object? id,
          {required String name, required String description, required String status}) async =>
      'Subscriber list updated successfully';

  @override
  Future<String> deleteContactList(Object? id) async {
    deleted.add(id);
    return 'Subscriber list deleted successfully';
  }

  @override
  Future<CampaignsPage> fetchEmailCampaigns({int page = 1, Map<String, String> filters = const {}}) async =>
      CampaignsPage(
        campaigns: empty
            ? []
            : [
                {
                  'id': 31,
                  'subject': '"Black Friday"',
                  'slug': 'black-friday',
                  'recipients': 120,
                  'open_rate': 40,
                  'click_rate': 12,
                  'status': 'sent',
                  'updated_at': '2026-11-20T10:00:00Z',
                },
                {'id': 32, 'subject': 'Welcome', 'delivered': 30, 'open_rate': 20, 'status': 'Draft'},
              ],
        pagination: const EmailPagination(total: 2),
      );

  @override
  Future<String> deleteEmailCampaign(Object? id) async {
    deleted.add(id);
    return 'Campaign deleted successfully';
  }

  @override
  Future<String> deleteEmailCampaignsBulk(List<Object> ids) async {
    bulkDeleted.add(ids);
    return 'Campaigns deleted successfully';
  }

  @override
  Future<String> createCampaignFromScratch() async {
    scratchCalls++;
    throw const ApiException('No campaign slug returned from server.');
  }
}

Future<void> _pump(WidgetTester tester, Widget screen, {required bool dark, required _FakeEmailApi api}) async {
  tester.view.physicalSize = const Size(1360, 860);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      workspacesProvider.overrideWith(_FakeWorkspaces.new),
      emailApiProvider.overrideWithValue(api),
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

/// 10 × 100ms — the pages run endless bounce/pulse animations, so no settle.
Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Finder _dialogField(Type dialog, int index) =>
    find.descendant(of: find.byType(dialog), matching: find.byType(TextField)).at(index);

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await _wait(tester);
}

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  test('statusPill colours and JS text helpers', () {
    expect(statusPillColors('Sent', false), statusPillColors('active', false));
    expect(statusPillColors('nope', false).$2, isNot(statusPillColors('draft', false).$2));
    expect(jsText(587.0), '587');
    expect(jsText(null), '');
    expect(cleanSubject('"Hi"'), 'Hi');
    expect(localeDate('garbage'), 'Invalid Date');
  });

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    testWidgets('mail accounts page + modal ($mode)', (tester) async {
      final api = _FakeEmailApi();
      await _pump(tester, const MailAccountsScreen(), dark: dark, api: api);

      expect(find.text('Mailing Accounts Management'), findsOneWidget);
      expect(find.text('Total Accounts'), findsOneWidget);
      // Grid view by default: the host is the card title and a key/value row.
      expect(find.text('smtp.acme.com'), findsWidgets);
      expect(tester.takeException(), isNull);

      // List view.
      await _tap(tester, find.byTooltip('List view'));
      expect(find.text('HOST'), findsOneWidget);
      expect(find.text('Pending'), findsNothing);
      expect(find.text('11/20/2026'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Create modal: validation, password obscured with a toggle, Esc closes.
      await _tap(tester, find.text('Add Mailing Account'));
      expect(find.text('Create Mail Account'), findsOneWidget);
      await _tap(tester, find.text('Create Account'));
      expect(find.text('Host is required'), findsOneWidget);
      expect(find.text('Password is required'), findsOneWidget);
      expect(api.createdAccounts, isEmpty);
      final password = find.byWidgetPredicate((w) => w is TextField && w.obscureText);
      expect(password, findsOneWidget);
      await _tap(tester, find.byTooltip('Show password'));
      expect(find.byWidgetPredicate((w) => w is TextField && w.obscureText), findsNothing);
      expect(find.byTooltip('Hide password'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _wait(tester);
      expect(find.text('Create Mail Account'), findsNothing);

      // Row action → Edit opens the modal filled in.
      await _tap(tester, find.byTooltip('Actions').first);
      await _tap(tester, find.text('Edit'));
      expect(find.text('Edit Mail Account'), findsOneWidget);
      expect(find.textContaining('(leave blank to keep current)', findRichText: true), findsOneWidget);
      expect(find.text('587'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _wait(tester);
      expect(find.text('Edit Mail Account'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('mail account create submits through the API fake ($mode)', (tester) async {
      final api = _FakeEmailApi(empty: true);
      await _pump(tester, const MailAccountsScreen(), dark: dark, api: api);
      expect(find.text('No mail accounts yet'), findsOneWidget);

      await _tap(tester, find.text('Add Mailing Account'));
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'smtp.test.dev');
      await tester.enterText(fields.at(1), '2525');
      await tester.enterText(fields.at(2), 'user');
      await tester.enterText(fields.at(3), 'secret');
      await tester.enterText(fields.at(4), 'a@test.dev');
      await tester.enterText(fields.at(5), 'Tester');
      // Enter in a single-line field submits.
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(api.createdAccounts.single['host'], 'smtp.test.dev');
      expect(api.createdAccounts.single['senderemail'], 'a@test.dev');
      expect(api.createdAccounts.single['encryption_type'], 'tls');
      expect(find.text('Mail account created successfully'), findsOneWidget);
      await _wait(tester);
      await _wait(tester);
      expect(find.text('Create Mail Account'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('contact lists page + modal ($mode)', (tester) async {
      final api = _FakeEmailApi();
      await _pump(tester, const ContactListsScreen(), dark: dark, api: api);

      expect(find.text('List Management'), findsOneWidget);
      expect(find.text('Newsletter'), findsOneWidget);
      expect(find.text('Monthly news'), findsOneWidget);
      expect(find.text('15'), findsOneWidget); // Total Subscribers
      expect(tester.takeException(), isNull);

      await _tap(tester, find.byTooltip('List view'));
      expect(find.text('LIST ID'), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('Draft'), findsOneWidget);

      await _tap(tester, find.text('Create List'));
      expect(find.text('Build and organize your subscriber list'), findsOneWidget);
      await _tap(tester, find.text('Create'));
      expect(find.text('List name is required'), findsOneWidget);

      // Status select opens from the keyboard and moves with the arrows.
      await _tap(tester, find.text('Active').last);
      expect(find.text('Inactive'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _wait(tester);
      expect(find.text('Inactive'), findsOneWidget);

      await tester.enterText(_dialogField(ContactListDialog, 0), 'VIPs');
      await _tap(tester, find.text('Create'));
      expect(api.createdLists.single, {'name': 'VIPs', 'description': '', 'status': 'inactive'});
      await _wait(tester);
      await _wait(tester);
      expect(find.text('Build and organize your subscriber list'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('email campaigns page + create modal ($mode)', (tester) async {
      final api = _FakeEmailApi();
      await _pump(tester, const EmailCampaignsScreen(), dark: dark, api: api);

      expect(find.text('Email Campaign Management'), findsOneWidget);
      expect(find.text('150'), findsOneWidget); // Emails Delivered
      expect(find.text('30%'), findsOneWidget); // Avg. Open Rate
      expect(find.text('"Black Friday"'), findsOneWidget); // grid card title keeps the quotes
      expect(tester.takeException(), isNull);

      await _tap(tester, find.text('Create Email Campaign'));
      expect(find.text('How do you want to design your email?'), findsOneWidget);
      expect(find.text('FREE'), findsOneWidget);
      expect(tester.takeException(), isNull);
      // "From scratch" against a fake that refuses: the error shows in the modal.
      await _tap(tester, find.text('From scratch'));
      expect(api.scratchCalls, 1);
      expect(find.text('No campaign slug returned from server.'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _wait(tester);
      expect(find.text('How do you want to design your email?'), findsNothing);

      // List view: select both rows, bulk delete through the confirm.
      await _tap(tester, find.byTooltip('List view'));
      expect(find.text('Black Friday'), findsOneWidget);
      expect(find.text('Sent'), findsOneWidget);
      await _tap(tester, find.byTooltip('Select all'));
      expect(find.text('Delete Selected (2)'), findsOneWidget);
      await _tap(tester, find.text('Delete Selected (2)'));
      expect(find.text('Delete 2 Campaigns'), findsOneWidget);
      await _tap(tester, find.text('Delete All'));
      expect(api.bulkDeleted.single, [31, 32]);
      expect(find.text('Campaigns deleted successfully'), findsOneWidget);
      expect(find.text('Delete Selected (2)'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('email campaign single delete confirm ($mode)', (tester) async {
      final api = _FakeEmailApi();
      await _pump(tester, const EmailCampaignsScreen(), dark: dark, api: api);
      await _tap(tester, find.byTooltip('Delete campaign').first);
      expect(find.text('Delete Campaign'), findsOneWidget);
      expect(find.textContaining('“Black Friday”', findRichText: true), findsOneWidget);
      await _tap(tester, find.text('Delete'));
      expect(api.deleted, [31]);
      expect(find.text('"Black Friday"'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('email automation page + create modal ($mode)', (tester) async {
      final api = _FakeEmailApi();
      await _pump(tester, const EmailAutomationScreen(), dark: dark, api: api);

      expect(find.text('Email Automation'), findsWidgets);
      expect(find.text('Total Automations'), findsOneWidget);
      expect(find.text('Showing 1 to 0 of 0 entries'), findsOneWidget);

      await _tap(tester, find.text('Create Automation').first);
      expect(find.text('Create Email Automation'), findsOneWidget);
      await _tap(tester, find.text('Create Automation').last);
      expect(find.text('Sequence name is required'), findsOneWidget);
      expect(find.text('Trigger is required'), findsOneWidget);
      expect(find.text('Email subject required'), findsOneWidget);

      await _tap(tester, find.text('Add Step'));
      expect(find.text('Email Steps (2)'), findsOneWidget);
      expect(find.text('Delay (days)'), findsOneWidget);
      await _tap(tester, find.byTooltip('Remove step').last);
      expect(find.text('Email Steps (1)'), findsOneWidget);

      await tester.enterText(_dialogField(CreateAutomationDialog, 0), 'Welcome Series');
      await _tap(tester, find.text('Select a trigger...'));
      await _tap(tester, find.text('Abandoned Cart'));
      await tester.enterText(_dialogField(CreateAutomationDialog, 2), 'Hello!');
      expect(tester.takeException(), isNull);
      await _tap(tester, find.text('Create Automation').last);
      expect(find.text('Create Email Automation'), findsNothing);
      expect(find.text('Welcome Series'), findsOneWidget);
      expect(find.text('abandoned'), findsOneWidget);

      // Row action: Activate.
      await _tap(tester, find.byTooltip('Actions').first);
      await _tap(tester, find.text('Activate'));
      expect(find.text('active'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
