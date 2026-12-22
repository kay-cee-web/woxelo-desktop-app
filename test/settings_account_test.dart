import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/features/auth/auth_controller.dart';
import 'package:woxelo_desktop/features/auth/data/app_user.dart';
import 'package:woxelo_desktop/features/resell/resell_api.dart';
import 'package:woxelo_desktop/features/settings/account/account_api.dart';
import 'package:woxelo_desktop/features/settings/account/license_code_box.dart';
import 'package:woxelo_desktop/features/settings/panels/change_password_panel.dart';
import 'package:woxelo_desktop/features/settings/panels/danger_zone_panel.dart';
import 'package:woxelo_desktop/features/settings/panels/delete_account_panel.dart';
import 'package:woxelo_desktop/features/settings/panels/resell_panel.dart';

class _FakeAuth extends AuthController {
  int logouts = 0;

  @override
  Future<AppUser?> build() async => const AppUser(id: 42, name: 'Ada Lovelace', email: 'ada@example.com');

  @override
  Future<void> logout() async => logouts++;
}

class _FakeAccount implements AccountApi {
  _FakeAccount({this.fail = false});

  final bool fail;
  final passwordCalls = <(int?, String, String)>[];
  int codeRequests = 0;
  final deleteCodes = <String>[];

  @override
  Future<String> updatePassword({required int? userId, required String currentPassword, required String newPassword}) async {
    passwordCalls.add((userId, currentPassword, newPassword));
    if (fail) throw const ApiException('The current password is incorrect.');
    return 'Password changed!';
  }

  @override
  Future<void> requestAccountDeletion() async {
    codeRequests++;
    if (fail) throw const ApiException('Cannot delete right now');
  }

  @override
  Future<void> confirmAccountDeletion(String code) async {
    deleteCodes.add(code);
    if (code != '123456') throw const ApiException('That code is wrong.');
  }
}

class _FakeResell implements ResellApi {
  _FakeResell({this.inviteError});

  final String? inviteError;
  final invited = <String>[];
  final deleted = <Object>[];
  var rows = <ResellRow>[
    {'id': 1, 'email': 'ann@acme.com', 'license_code': 'LIC-1', 'status': 1, 'created_at': '2026-11-20T10:00:00Z'},
    {'id': 2, 'email': 'bob@acme.com', 'status': '0'},
    {'id': 3, 'email': 'cy@acme.com', 'status': 2},
  ];

  @override
  Future<List<ResellRow>> fetchAll({int page = 1}) async => [...rows];

  @override
  Future<String> invite(String email) async {
    if (inviteError != null) throw ApiException(inviteError!);
    invited.add(email);
    rows = [...rows, {'id': 9, 'email': email, 'status': 2}];
    return 'Invitation sent successfully';
  }

  @override
  Future<void> delete(Object id) async => deleted.add(id);
}

Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(WidgetTester tester, Widget panel,
    {required bool dark, _FakeAuth? auth, AccountApi? account, ResellApi? resell}) async {
  tester.view.physicalSize = const Size(1360, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(() => auth ?? _FakeAuth()),
      if (account != null) accountApiProvider.overrideWithValue(account),
      if (resell != null) resellApiProvider.overrideWithValue(resell),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: Scaffold(body: SingleChildScrollView(child: panel)),
    ),
  ));
  await _wait(tester);
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await _wait(tester);
}

Finder _field(String hint) => find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == hint);

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    group('ChangePasswordPanel ($mode)', () {
      testWidgets('validates live and submits the password update', (tester) async {
        final account = _FakeAccount();
        await _pump(tester, const ChangePasswordPanel(), dark: dark, account: account);
        expect(find.text('Change Password'), findsOneWidget);
        expect(find.text('Current'), findsOneWidget);
        expect(find.text('Password requirements'), findsNothing);

        await tester.enterText(_field('Enter current password'), 'old-pass');
        await tester.enterText(_field('Min. 8 characters'), 'abc');
        await _wait(tester);
        expect(find.text('Password requirements'), findsOneWidget);
        expect(find.text('Weak password'), findsOneWidget);
        expect(find.text('8+ characters (recommended)'), findsOneWidget);

        await tester.enterText(_field('Min. 8 characters'), 'Str0ng!Pass');
        await tester.enterText(_field('Repeat new password'), 'Str0ng!Pas');
        await _wait(tester);
        expect(find.text('Passwords do not match'), findsOneWidget);
        await _tap(tester, find.text('Update Password'));
        expect(account.passwordCalls, isEmpty, reason: 'disabled while mismatched');

        await tester.enterText(_field('Repeat new password'), 'Str0ng!Pass');
        await _wait(tester);
        expect(find.text('Passwords match'), findsOneWidget);
        await _tap(tester, find.text('Update Password'));
        expect(account.passwordCalls, [(42, 'old-pass', 'Str0ng!Pass')]);
        expect(find.text('Password changed!'), findsOneWidget);
        expect(tester.widget<TextField>(_field('Enter current password')).controller!.text, isEmpty);
        expect(find.text('Password requirements'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('shows the server error', (tester) async {
        final account = _FakeAccount(fail: true);
        await _pump(tester, const ChangePasswordPanel(), dark: dark, account: account);
        await tester.enterText(_field('Enter current password'), 'wrong');
        await tester.enterText(_field('Min. 8 characters'), 'Str0ng!Pass');
        await tester.enterText(_field('Repeat new password'), 'Str0ng!Pass');
        await _wait(tester);
        await _tap(tester, find.text('Update Password'));
        expect(find.text('The current password is incorrect.'), findsOneWidget);
        expect(tester.widget<TextField>(_field('Enter current password')).controller!.text, 'wrong');
        expect(tester.takeException(), isNull);
      });
    });

    group('DangerZonePanel ($mode)', () {
      testWidgets('logout signs out', (tester) async {
        final auth = _FakeAuth();
        await _pump(tester, const DangerZonePanel(), dark: dark, auth: auth, account: _FakeAccount());
        expect(find.text('Danger Zone'), findsOneWidget);
        expect(find.text('Go to Delete Account'), findsOneWidget);
        await _tap(tester, find.text('Logout'));
        expect(auth.logouts, 1);
        expect(tester.takeException(), isNull);
      });

    });

    group('DeleteAccountPanel ($mode)', () {
      const email = 'ada@example.com';

      testWidgets('emails a code, keeps the dialog on a wrong one, then signs out', (tester) async {
        final auth = _FakeAuth();
        final account = _FakeAccount();
        await _pump(tester, const DeleteAccountPanel(), dark: dark, auth: auth, account: account);
        await _tap(tester, find.text('Delete my account'));
        expect(find.text('Delete Account?'), findsOneWidget);

        await tester.enterText(_field(email), 'someone@else.com');
        await _wait(tester);
        await _tap(tester, find.text('Send code'));
        expect(account.codeRequests, 0, reason: 'disabled until the email matches');

        await tester.enterText(_field(email), ' Ada@Example.com ');
        await _wait(tester);
        await _tap(tester, find.text('Send code'));
        expect(account.codeRequests, 1);
        expect(find.text('Check your email'), findsOneWidget);

        await _tap(tester, find.text('Resend code'));
        expect(account.codeRequests, 2);
        expect(find.text('A new code has been sent.'), findsOneWidget);

        await tester.enterText(_field('Enter code'), '000000');
        await _wait(tester);
        await _tap(tester, find.text('Delete account'));
        expect(find.text('That code is wrong.'), findsOneWidget);
        expect(auth.logouts, 0);

        await tester.enterText(_field('Enter code'), ' 123456 ');
        await _wait(tester);
        await _tap(tester, find.text('Delete account'));
        expect(account.deleteCodes, ['000000', '123456']);
        expect(find.text('Check your email'), findsNothing);
        expect(find.text('Account deleted. Logging out...'), findsOneWidget);
        await _wait(tester);
        expect(auth.logouts, 1);
        expect(tester.takeException(), isNull);
      });

      testWidgets('shows why the code could not be sent', (tester) async {
        final account = _FakeAccount(fail: true);
        await _pump(tester, const DeleteAccountPanel(), dark: dark, account: account);
        await _tap(tester, find.text('Delete my account'));
        await tester.enterText(_field(email), email);
        await _wait(tester);
        await _tap(tester, find.text('Send code'));
        expect(find.text('Cannot delete right now'), findsOneWidget);
        expect(find.text('Check your email'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('cancel closes the dialog without calling the server', (tester) async {
        final account = _FakeAccount();
        await _pump(tester, const DeleteAccountPanel(), dark: dark, account: account);
        await _tap(tester, find.text('Delete my account'));
        await _tap(tester, find.text('Cancel'));
        expect(find.text('Delete Account?'), findsNothing);
        expect(account.codeRequests, 0);
        expect(tester.takeException(), isNull);
      });
    });

    group('ResellPanel ($mode)', () {
      testWidgets('shows counts and members, invites and removes', (tester) async {
        final resell = _FakeResell();
        await _pump(tester, const ResellPanel(), dark: dark, resell: resell);
        expect(find.text('TOTAL MEMBERS'), findsOneWidget);
        expect(find.text('Invite a Resell Member'), findsOneWidget);
        expect(find.text('1/5 seats used'), findsOneWidget);
        expect(find.text('Resell Members'), findsOneWidget);
        expect(find.text('ann@acme.com'), findsOneWidget);
        expect(find.text('LIC-1'), findsOneWidget);
        expect(find.text('Inactive'), findsWidgets);

        await tester.enterText(_field('partner@example.com'), ' new@acme.com ');
        await _wait(tester);
        await _tap(tester, find.text('Send Invite'));
        expect(resell.invited, ['new@acme.com']);
        expect(find.text('Invitation sent successfully'), findsOneWidget);
        expect(find.text('new@acme.com'), findsOneWidget);
        expect(find.text('4'), findsOneWidget);

        await _tap(tester, find.byTooltip('Remove').first);
        expect(find.text('Remove ann@acme.com from resell accounts?'), findsOneWidget);
        await _tap(tester, find.text('Remove'));
        expect(resell.deleted, [1]);
        expect(find.text('ann@acme.com'), findsNothing);
        expect(find.text('Resell account removed.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('shows the invite error', (tester) async {
        final resell = _FakeResell(
            inviteError: 'You have reached the maximum number of resell allowed in your package');
        await _pump(tester, const ResellPanel(), dark: dark, resell: resell);
        await tester.enterText(_field('partner@example.com'), 'x@acme.com');
        await _wait(tester);
        await _tap(tester, find.text('Send Invite'));
        expect(find.text('You have reached the maximum number of resell allowed in your package'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    });

    testWidgets('LicenseCodeBox applies and closes ($mode)', (tester) async {
      final code = TextEditingController();
      addTearDown(code.dispose);
      var applied = 0;
      var closed = 0;
      await _pump(
        tester,
        StatefulBuilder(
          builder: (_, _) => LicenseCodeBox(controller: code, onApply: () => applied++, onClose: () => closed++),
        ),
        dark: dark,
      );
      expect(find.text('Have a license code?'), findsOneWidget);
      await _tap(tester, find.text('Apply code'));
      expect(applied, 0, reason: 'disabled while empty');
      await tester.enterText(_field('e.g. WOXELO-PRO-XXXX-XXXX'), 'WOXELO-PRO-1234-5678');
      await _wait(tester);
      await _tap(tester, find.text('Apply code'));
      expect(applied, 1);
      await _tap(tester, find.byTooltip('Close license code box'));
      expect(closed, 1);
      expect(tester.takeException(), isNull);
    });
  }
}
