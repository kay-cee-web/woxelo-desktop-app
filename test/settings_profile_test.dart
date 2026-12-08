import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/features/auth/auth_controller.dart';
import 'package:woxelo_desktop/features/auth/data/app_user.dart';
import 'package:woxelo_desktop/features/settings/panels/notifications_panel.dart';
import 'package:woxelo_desktop/features/settings/panels/user_details_panel.dart';
import 'package:woxelo_desktop/features/settings/profile/notification_settings_api.dart';
import 'package:woxelo_desktop/features/settings/profile/profile_api.dart';
import 'package:woxelo_desktop/features/shell/data/shell_data.dart';

int _refreshes = 0;

class _SignedIn extends AuthController {
  @override
  Future<AppUser?> build() async => AppUser.fromJson(const {
        'id': 7,
        'name': 'Ada Lovelace',
        'email': 'ada@example.com',
        'username': 'ada',
        'phone': '555-0100',
        'city': 'London',
        'country': 'UK',
        'about_me': '',
        'skills': 'Maths',
        'account_type': 'Premium',
        'is_email_verified': 1,
        'created_at': '2026-03-04T12:00:00Z',
        'license_code': 'LIC-42',
        'package_id': 3,
        'package_duration': 30,
        'ip_address': '10.0.0.1',
      });

  @override
  Future<void> refreshUser() async => _refreshes++;
}

class _Workspaces extends WorkspacesController {
  @override
  Future<WorkspacesState> build() async {
    const w = Workspace(id: 5, name: 'Acme HQ');
    return const WorkspacesState(list: [w], active: w);
  }
}

class _FakeProfile implements ProfileApi {
  _FakeProfile({this.error});

  final String? error;
  final calls = <(Map<String, String>, PickedPhoto?)>[];

  @override
  Future<String> updateProfile(AppUser? user, Map<String, String> form, {PickedPhoto? image}) async {
    calls.add((form, image));
    if (error != null) throw ApiException(error!);
    return 'Profile saved!';
  }
}

class _FakeNotifications implements NotificationSettingsApi {
  _FakeNotifications({this.failLoad = false, this.failSave = false});

  bool failLoad;
  final bool failSave;
  final updates = <Map<String, dynamic>>[];
  final workspaceIds = <int>[];

  NotificationSettings settings = {
    'channels': {'in_app': true, 'email': true, 'chat': false},
    'email_to': null,
    'events': {
      'website_built': {'label': 'Website built', 'in_app': true, 'email': false, 'chat': false},
      'livechat_unanswered': {'label': 'Unanswered live chat', 'in_app': true, 'email': true, 'chat': false},
      'brand_new_event': {'label': 'Something new', 'in_app': false, 'email': false, 'chat': false},
    },
  };

  @override
  Future<NotificationSettings?> fetch(int workspaceId) async {
    workspaceIds.add(workspaceId);
    if (failLoad) throw const ApiException('Server is down');
    return settings;
  }

  @override
  Future<NotificationSettings?> update(int workspaceId, Map<String, dynamic> change) async {
    updates.add(change);
    if (failSave) {
      throw const ApiException('Validation failed', fieldErrors: {
        'email_to': ['The email to field must be a valid email address.'],
      });
    }
    settings = applyNotificationChange(settings, change);
    return settings;
  }
}

Future<void> _pump(
  WidgetTester tester,
  Widget panel, {
  required bool dark,
  ProfileApi? profile,
  NotificationSettingsApi? notifications,
  PickedPhoto? photo,
  Size size = const Size(1360, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(_SignedIn.new),
      workspacesProvider.overrideWith(_Workspaces.new),
      profileApiProvider.overrideWithValue(profile ?? _FakeProfile()),
      notificationSettingsApiProvider.overrideWithValue(notifications ?? _FakeNotifications()),
      profilePhotoPickerProvider.overrideWithValue(() async => photo),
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

Finder _field(String hint) => find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == hint);

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);
  setUp(() => _refreshes = 0);

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    group('UserDetailsPanel ($mode)', () {
      testWidgets('shows the banner, fields and account meta', (tester) async {
        await _pump(tester, const UserDetailsPanel(), dark: dark, profile: _FakeProfile());
        expect(find.text('Profile'), findsOneWidget);
        expect(find.text('Ada Lovelace'), findsWidgets);
        expect(find.text('@ada'), findsOneWidget);
        expect(find.text('Premium'), findsOneWidget);
        expect(find.text('Email verified'), findsOneWidget);
        expect(find.text('No bio added'), findsOneWidget);
        expect(find.text('ada@example.com'), findsOneWidget);
        expect(find.textContaining('LIC-42'), findsOneWidget);
        expect(find.textContaining('#3 · 30d'), findsOneWidget);
        expect(find.text('Edit Profile'), findsOneWidget);
        expect(tester.widget<TextField>(_field('Your city')).enabled, isFalse);
        expect(tester.takeException(), isNull);
      });

      testWidgets('edits, validates, saves and cancels', (tester) async {
        final api = _FakeProfile();
        await _pump(tester, const UserDetailsPanel(), dark: dark, profile: api);

        await _tap(tester, find.text('Edit Profile'));
        expect(tester.widget<TextField>(_field('Your city')).enabled, isTrue);
        expect(_field('Brief bio...'), findsOneWidget);

        await tester.enterText(_field('Your full name'), '   ');
        await _tap(tester, find.text('Save changes'));
        expect(find.text('Full name is required.'), findsOneWidget);
        expect(api.calls, isEmpty);

        await tester.enterText(_field('Your full name'), 'Ada King');
        await tester.enterText(_field('Your city'), 'Paris');
        await _tap(tester, find.text('Save changes'));
        expect(api.calls.single.$1['name'], 'Ada King');
        expect(api.calls.single.$1['city'], 'Paris');
        expect(api.calls.single.$1['username'], 'ada');
        expect(api.calls.single.$2, isNull);
        expect(find.text('Profile saved!'), findsOneWidget);
        expect(_refreshes, 1);
        expect(find.text('Edit Profile'), findsOneWidget);

        await _tap(tester, find.text('Edit Profile'));
        await tester.enterText(_field('Your country'), 'France');
        await _tap(tester, find.text('Cancel'));
        expect(tester.widget<TextField>(_field('Your country')).controller!.text, 'UK');
        expect(tester.takeException(), isNull);
      });

      testWidgets('shows the save error', (tester) async {
        await _pump(tester, const UserDetailsPanel(), dark: dark, profile: _FakeProfile(error: 'Username taken'));
        await _tap(tester, find.text('Edit Profile'));
        await _tap(tester, find.text('Save changes'));
        expect(find.text('Username taken'), findsOneWidget);
        expect(find.text('Save changes'), findsOneWidget, reason: 'stays in edit mode');
        expect(tester.takeException(), isNull);
      });

      testWidgets('uploads a picked photo with the form', (tester) async {
        final api = _FakeProfile();
        await _pump(tester, const UserDetailsPanel(),
            dark: dark, profile: api, photo: const PickedPhoto(path: 'C:/me.png', name: 'me.png', size: 1000));
        await _tap(tester, find.byTooltip('Change photo'));
        expect(api.calls.single.$2?.name, 'me.png');
        expect(api.calls.single.$1['name'], 'Ada Lovelace');
        expect(find.text('Profile photo updated.'), findsOneWidget);
        expect(_refreshes, 1);
        expect(tester.takeException(), isNull);
      });

      testWidgets('ignores non-images and files over 5 MB', (tester) async {
        final api = _FakeProfile();
        await _pump(tester, const UserDetailsPanel(),
            dark: dark, profile: api, photo: const PickedPhoto(path: 'C:/a.pdf', name: 'a.pdf', size: 10));
        await _tap(tester, find.byTooltip('Change photo'));
        expect(api.calls, isEmpty);

        await _pump(tester, const UserDetailsPanel(),
            dark: dark, profile: api, photo: const PickedPhoto(path: 'C:/b.jpg', name: 'b.jpg', size: 6 * 1024 * 1024));
        await _tap(tester, find.byTooltip('Change photo'));
        expect(api.calls, isEmpty);
        expect(tester.takeException(), isNull);
      });
    });

    group('NotificationsPanel ($mode)', () {
      Finder switchFor(String label) => find.bySemanticsLabel(label);

      testWidgets('loads the workspace settings and groups events', (tester) async {
        final api = _FakeNotifications();
        await _pump(tester, const NotificationsPanel(), dark: dark, notifications: api);
        expect(api.workspaceIds, [5]);
        expect(find.text('Channels'), findsOneWidget);
        expect(find.textContaining('Where Acme HQ tells you'), findsOneWidget);
        expect(find.text('In-app'), findsWidgets);
        expect(find.text('Send emails to'), findsOneWidget);
        expect(_field('ada@example.com'), findsOneWidget);
        expect(find.text('Off'), findsOneWidget, reason: 'chat is off');
        expect(find.text('BUILDS'), findsOneWidget);
        expect(find.text('CUSTOMERS'), findsOneWidget);
        expect(find.text('OTHER'), findsOneWidget);
        expect(find.text('PUBLISHING'), findsNothing);
        expect(find.text('Something new'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('saves one changed value at a time', (tester) async {
        final api = _FakeNotifications();
        await _pump(tester, const NotificationsPanel(), dark: dark, notifications: api);

        await _tap(tester, switchFor('Email notifications'));
        expect(api.updates.last, {
          'channels': {'email': false},
        });
        expect(find.text('Send emails to'), findsNothing);
        expect(find.text('Off'), findsNWidgets(2));

        await _tap(tester, switchFor('In-app: Website built'));
        expect(api.updates.last, {
          'events': {
            'website_built': {'in_app': false},
          },
        });

        // Disabled while its channel is off.
        await _tap(tester, switchFor('Chat: Website built'));
        expect(api.updates, hasLength(2));
        expect(tester.takeException(), isNull);
      });

      testWidgets('saves the email address on Enter', (tester) async {
        final api = _FakeNotifications();
        await _pump(tester, const NotificationsPanel(), dark: dark, notifications: api);
        await tester.tap(_field('ada@example.com'));
        await tester.enterText(_field('ada@example.com'), ' alerts@acme.com ');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await _wait(tester);
        expect(api.updates.last, {'email_to': 'alerts@acme.com'});
        expect(find.text('Emails will go to alerts@acme.com'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('rolls back and toasts the field error', (tester) async {
        final api = _FakeNotifications(failSave: true);
        await _pump(tester, const NotificationsPanel(), dark: dark, notifications: api);
        await _tap(tester, switchFor('Email notifications'));
        expect(find.text('The email to field must be a valid email address.'), findsOneWidget);
        expect(find.text('Send emails to'), findsOneWidget, reason: 'email channel back on');
        expect(tester.takeException(), isNull);
      });

      testWidgets('shows the load error and retries', (tester) async {
        final api = _FakeNotifications(failLoad: true);
        await _pump(tester, const NotificationsPanel(), dark: dark, notifications: api);
        expect(find.text('Notifications'), findsOneWidget);
        expect(find.text('Server is down'), findsOneWidget);
        api.failLoad = false;
        await _tap(tester, find.text('Try again'));
        expect(find.text('Channels'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    });

    testWidgets('both panels lay out in a narrow window ($mode)', (tester) async {
      await _pump(tester, const UserDetailsPanel(),
          dark: dark, profile: _FakeProfile(), size: const Size(480, 900));
      expect(find.textContaining('LIC-42'), findsOneWidget, reason: 'mobile meta below the buttons');
      expect(find.textContaining('30d'), findsNothing, reason: 'mobile meta has no duration');
      expect(tester.takeException(), isNull);

      await _pump(tester, const NotificationsPanel(),
          dark: dark, notifications: _FakeNotifications(), size: const Size(480, 900));
      expect(find.text('Website built'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
