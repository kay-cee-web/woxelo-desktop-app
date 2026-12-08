import 'dart:async';
import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:woxelo_desktop/core/network/api_client.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/features/auth/auth_controller.dart';
import 'package:woxelo_desktop/features/auth/data/app_user.dart';
import 'package:woxelo_desktop/features/autopilot/autopilot_api.dart';
import 'package:woxelo_desktop/features/autopilot/autopilot_chat_screen.dart';
import 'package:woxelo_desktop/features/autopilot/settings/guidance/automation_catalog.dart';
import 'package:woxelo_desktop/features/autopilot/settings/hover_flyout.dart';
import 'package:woxelo_desktop/features/autopilot/settings/panels/guidance_hub_panel.dart';
import 'package:woxelo_desktop/features/autopilot/settings/panels/team_space_panel.dart';
import 'package:woxelo_desktop/features/autopilot/settings/panels/workflow_automation_panel.dart';
import 'package:woxelo_desktop/features/autopilot/settings/settings_panel.dart';
import 'package:woxelo_desktop/features/autopilot/settings/team/collaborators_api.dart';
import 'package:woxelo_desktop/features/autopilot/settings/team/collaborators_controller.dart';
import 'package:woxelo_desktop/features/autopilot/settings/workflow/ai_model_settings.dart';
import 'package:woxelo_desktop/features/autopilot/sidebar_autopilot.dart';
import 'package:woxelo_desktop/features/home/composer/builder_models.dart';
import 'package:woxelo_desktop/features/projects/widgets/react_project_card.dart' show SpinIcon;
import 'package:woxelo_desktop/features/shell/data/shell_data.dart';

// ── Fakes ────────────────────────────────────────────────────────────────────

class _SignedIn extends AuthController {
  @override
  Future<AppUser?> build() async => const AppUser(id: 1, name: 'Ada Lovelace', email: 'ada@example.com');
}

class _Workspaces extends WorkspacesController {
  _Workspaces(this.active);

  final Workspace? active;

  @override
  Future<WorkspacesState> build() async => WorkspacesState(list: [?active], active: active);
}

const _acme = Workspace(id: 42, name: 'Acme');

class _FakeCollaborators implements CollaboratorsApi {
  _FakeCollaborators({this.members = const [], this.invites = const []});

  List<Collaborator> members;
  List<PendingInvite> invites;
  final calls = <String>[];
  ApiException? inviteError;
  ApiException? loadError;
  Completer<void>? inviteGate;

  @override
  Future<List<Collaborator>> loadMembers(Object workspaceId) async {
    calls.add('members $workspaceId');
    if (loadError != null) throw loadError!;
    return members;
  }

  @override
  Future<List<PendingInvite>> loadInvites(Object workspaceId) async {
    calls.add('invites $workspaceId');
    return invites;
  }

  @override
  Future<void> invite(Object workspaceId, {required String email, required String role}) async {
    calls.add('invite $workspaceId $email ${role.toLowerCase()}');
    if (inviteGate != null) await inviteGate!.future;
    if (inviteError != null) throw inviteError!;
    invites = [...invites, PendingInvite(id: 'i${invites.length}', email: email)];
  }

  @override
  Future<void> removeMember(Object workspaceId, Object memberId) async {
    calls.add('remove $workspaceId $memberId');
  }

  @override
  Future<void> cancelInvite(Object workspaceId, Object inviteId) async {
    calls.add('cancel $workspaceId $inviteId');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

class _FakeAutopilotApi implements AutopilotApi {
  final saves = <String>[];
  ApiException? error;

  @override
  Future<List<Autopilot>> fetchAll() async => [Autopilot.fromJson({'id': 7, 'name': 'Superly'})!];

  @override
  Future<List<AutopilotMessage>> fetchMessages(Object id) async => const [];

  @override
  Future<bool> updateModel(Object id, String model) async {
    saves.add('$id $model');
    if (error != null) throw error!;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

/// Records the exact requests CollaboratorsApi makes.
class _FakeClient implements ApiClient {
  _FakeClient(this.responses);

  final Map<String, Object?> responses;
  final log = <String>[];

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query, String? fallback}) async {
    log.add('GET $path');
    return responses[path];
  }

  @override
  Future<dynamic> post(String path, {Object? body, String? fallback}) async {
    log.add('POST $path ${jsonEncode(body)}');
    return {'status': true};
  }

  @override
  Future<dynamic> delete(String path, {Object? body, String? fallback}) async {
    log.add('DELETE $path');
    return {'status': true};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

// ── Harness ──────────────────────────────────────────────────────────────────

class _Harness {
  final sent = <String>[];
  int closes = 0;
  late ProviderContainer container;
  late SharedPreferences prefs;
}

Future<_Harness> _pumpPanel(
  WidgetTester tester,
  Widget Function(SettingsPanelArgs args) panel, {
  required bool dark,
  Size window = const Size(1400, 900),
  double? width,
  bool sendLands = true,
  Object? autopilotId = 7,
  Workspace? workspace = _acme,
  _FakeCollaborators? collaborators,
  _FakeAutopilotApi? autopilotApi,
  Map<String, Object> prefs = const {},
}) async {
  tester.view.physicalSize = window;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(prefs);
  final h = _Harness()..prefs = await SharedPreferences.getInstance();
  final args = SettingsPanelArgs(
    onClose: () => h.closes++,
    onPin: () {},
    chatSlug: 'superly-7',
    autopilotId: autopilotId,
    sendToChat: (text) {
      h.sent.add(text);
      return sendLands;
    },
  );
  h.container = ProviderContainer(overrides: [
    sharedPreferencesProvider.overrideWithValue(h.prefs),
    authControllerProvider.overrideWith(_SignedIn.new),
    workspacesProvider.overrideWith(() => _Workspaces(workspace)),
    collaboratorsApiProvider.overrideWithValue(collaborators ?? _FakeCollaborators()),
    autopilotApiProvider.overrideWithValue(autopilotApi ?? _FakeAutopilotApi()),
  ]);
  addTearDown(h.container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: h.container,
    child: MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width ?? (window.width - 300).clamp(0, 980).toDouble(),
            height: 800,
            child: Material(child: panel(args)),
          ),
        ),
      ),
    ),
  ));
  await _wait(tester);
  return h;
}

Future<void> _wait(WidgetTester tester, [int n = 6]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Lets any toast/snackbar timers run out before the test ends.
Future<void> _drain(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 10));
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await _wait(tester, 8);
}

/// Opens a ComposerPillDropdown field and picks [label] (expanding [group]).
Future<void> _pick(WidgetTester tester, Finder trigger, String label, {String? group}) async {
  await tester.tap(trigger);
  await _wait(tester, 3);
  // The open menu (it sits in an overlay, inside an IntrinsicWidth).
  Finder inMenu(String text) => find.descendant(of: find.byType(IntrinsicWidth).last, matching: find.text(text));
  if (group != null) {
    await tester.tap(inMenu(group));
    await _wait(tester, 3);
  }
  // The menu scrolls past 280px.
  await tester.ensureVisible(inMenu(label));
  await tester.pump();
  await tester.tap(inMenu(label));
  await _wait(tester, 3);
}

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  // ── Pure ports ─────────────────────────────────────────────────────────────

  test('automation catalog and promptFor', () {
    expect(automationCategories.map((c) => c.label), [
      'Work productivity',
      'Business growth',
      'Money handling',
      'Home organizer',
      'Education',
      'Wellness',
    ]);
    expect(defaultAutomationCategory, 'work-productivity');
    for (final c in automationCategories) {
      expect(automations[c.value], isNotEmpty, reason: c.value);
    }
    expect(automations['work-productivity']!.length, 6);
    expect(automations['money-handling']!.length, 5);
    final ids = automations.values.expand((l) => l).map((a) => a.id).toList();
    expect(ids.toSet().length, ids.length, reason: 'ids are unique');
    final briefing = automations['work-productivity']!.first;
    expect(promptFor(briefing),
        "Set up this automation for me — Every morning, summarize your unread emails, today's meetings, and Slack threads into a digest.");
    expect(promptFor(const Automation(id: 'x', title: 'X', detail: 'd', prompt: 'Custom')), 'Custom');
    expect(promptFor(const Automation(id: 'x', title: 'X', detail: 'd', prompt: '')), 'Set up this automation for me — d.');
  });

  test('ai model settings', () {
    expect(aiModelOptions.first.id, automaticModel);
    expect(aiModelOptions.first.label, 'Automatic');
    expect(aiModelOptions.first.group, isNull);
    expect(aiModelOptions.length, builderModels.length + 1);
    expect(aiModelRoles.map((r) => r.label), ['Chat', 'Automations']);
    expect(chatModeKey, 'weviy:autopilot:chatModelMode');
    expect(automationsModeKey, 'weviy:autopilot:automationsModel');
    expect(readModelSetting(() => throw StateError('no storage'), chatModeKey, 'fallback'), 'fallback');
    writeModelSetting(() => throw StateError('no storage'), chatModeKey, 'x'); // swallowed
  });

  test('collaborator email validation and normalizing', () {
    expect(validateCollaboratorEmail(''), 'Enter the email address of the person you want to invite.');
    expect(validateCollaboratorEmail('   '), 'Enter the email address of the person you want to invite.');
    expect(validateCollaboratorEmail('nope'), 'That does not look like a valid email address.');
    expect(validateCollaboratorEmail('a@b'), 'That does not look like a valid email address.');
    expect(validateCollaboratorEmail(' a@b.co '), '');
    expect(collaboratorRoles, ['Member', 'Admin']);
    expect(defaultCollaboratorRole, 'Member');

    final nested = Collaborator.fromJson({
      'id': 9,
      'role': 'admin',
      'user': {'id': 3, 'name': 'Bo', 'email': 'bo@x.io', 'profile_pic': 'p.png'},
    }, 0);
    expect([nested.id, nested.name, nested.email, nested.role, nested.avatar], [9, 'Bo', 'bo@x.io', 'admin', 'p.png']);
    final flat = Collaborator.fromJson({'name': '', 'email': 'c@x.io'}, 4);
    expect([flat.id, flat.name, flat.role, flat.avatar, flat.count], ['member-4', 'Unknown', 'member', '', 0]);
    final invite = PendingInvite.fromJson({'email': 'd@x.io', 'created_at': '2026-01-01'}, 2);
    expect([invite.id, invite.role, invite.createdAt], ['invite-2', 'member', '2026-01-01']);
  });

  test('collaborators API: routes, bodies and unwrapping', () async {
    final client = _FakeClient({
      '/workspaces/42/members': {
        'data': [
          {'id': 1, 'name': 'A', 'email': 'a@x.io'},
          'junk',
        ],
      },
      '/workspaces/42/invites': {
        'invites': [
          {'id': 5, 'email': 'p@x.io', 'role': 'admin'},
          {'id': 6, 'type': 'link', 'email': 'l@x.io'},
          {'id': 7, 'email': ''},
        ],
      },
      '/workspaces/43/members': [
        {'id': 2, 'name': 'B'},
      ],
      '/workspaces/44/members': {'unexpected': true},
    });
    final api = CollaboratorsApi(client);
    final members = await api.loadMembers(42);
    expect(members.map((m) => m.name), ['A']);
    final invites = await api.loadInvites(42);
    expect(invites.map((i) => '${i.id} ${i.email} ${i.role}'), ['5 p@x.io admin']);
    expect((await api.loadMembers(43)).single.name, 'B');
    expect(() => api.loadMembers(44), throwsA(isA<ApiException>()));
    await api.invite(42, email: 'new@x.io', role: 'Admin');
    await api.removeMember(42, 9);
    await api.cancelInvite(42, 5);
    expect(client.log, [
      'GET /workspaces/42/members',
      'GET /workspaces/42/invites',
      'GET /workspaces/43/members',
      'GET /workspaces/44/members',
      'POST /workspaces/42/invite/email {"email":"new@x.io","role":"admin"}',
      'DELETE /workspaces/42/members/9',
      'DELETE /workspaces/42/invites/5',
    ]);
  });

  Future<(ProviderContainer, _FakeCollaborators)> controller({Workspace? workspace = _acme}) async {
    final fake = _FakeCollaborators(
      members: const [
        Collaborator(id: 1, name: 'Ada Lovelace', email: 'ada@example.com', role: 'owner'),
        Collaborator(id: 2, name: 'Bo', email: 'bo@x.io'),
      ],
      invites: const [PendingInvite(id: 'p1', email: 'p@x.io')],
    );
    final c = ProviderContainer(overrides: [
      authControllerProvider.overrideWith(_SignedIn.new),
      workspacesProvider.overrideWith(() => _Workspaces(workspace)),
      collaboratorsApiProvider.overrideWithValue(fake),
    ]);
    addTearDown(c.dispose);
    c.listen(collaboratorsProvider, (_, _) {});
    await c.read(authControllerProvider.future);
    await c.read(workspacesProvider.future);
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    return (c, fake);
  }

  test('collaborators controller: load, invite, remove, cancel', () async {
    final (c, fake) = await controller();
    final notifier = c.read(collaboratorsProvider.notifier);
    var s = c.read(collaboratorsProvider);
    expect(s.workspaceId, 42);
    expect(s.workspaceName, 'Acme');
    expect(s.contributors.length, 2);
    expect(s.invites.length, 1);
    expect(s.isLoading, isFalse);

    // Invalid address: nothing sent.
    var r = await notifier.invite(email: 'nope');
    expect(r.success, isFalse);
    expect(r.error, 'That does not look like a valid email address.');
    expect(fake.calls.where((x) => x.startsWith('invite ')), isEmpty);

    // Sent, lists re-read.
    fake.calls.clear();
    r = await notifier.invite(email: ' new@x.io ', role: 'Admin');
    expect(r.success, isTrue);
    expect(r.message, 'Invite sent to new@x.io');
    expect(fake.calls, ['invite 42 new@x.io admin', 'members 42', 'invites 42']);
    expect(c.read(collaboratorsProvider).invites.length, 2);
    expect(c.read(collaboratorsProvider).isInviting, isFalse);

    // Server refusal.
    fake.inviteError = const ApiException('Already a member.');
    r = await notifier.invite(email: 'bo@x.io');
    expect(r.error, 'Already a member.');

    // An owner cannot remove themselves.
    r = await notifier.remove(c.read(collaboratorsProvider).contributors.first);
    expect(r.error, "Owner can't remove themselves.");
    r = await notifier.remove(null);
    expect(r.error, 'No member selected.');
    r = await notifier.remove(c.read(collaboratorsProvider).contributors[1]);
    expect(r.message, 'Removed from workspace');
    expect(fake.calls.last, 'remove 42 2');
    expect(c.read(collaboratorsProvider).contributors.map((m) => m.id), [1]);

    r = await notifier.cancelInvite(c.read(collaboratorsProvider).invites.first);
    expect(r.message, 'Invite canceled');
    expect(fake.calls.last, 'cancel 42 p1');
    expect(c.read(collaboratorsProvider).invites.length, 1);
    expect((await notifier.cancelInvite(null)).error, 'No invite selected.');
    s = c.read(collaboratorsProvider);
    expect(s.removingId, '');

    // People: members, else the signed-in user.
    final user = c.read(authControllerProvider).value;
    expect(collaboratorPeople(s, user).length, 1);
    final alone = collaboratorPeople(const CollaboratorsState(), user).single;
    expect([alone.id, alone.name, alone.role], [1, 'Ada Lovelace', 'owner']);
    expect(collaboratorPeople(const CollaboratorsState(), null), isEmpty);
  });

  test('collaborators controller: no workspace, failed reads', () async {
    final (c, fake) = await controller(workspace: null);
    final notifier = c.read(collaboratorsProvider.notifier);
    expect(c.read(collaboratorsProvider).workspaceId, isNull);
    expect(fake.calls, isEmpty, reason: 'nothing to read without a workspace');
    expect((await notifier.invite(email: 'a@b.co')).error, 'No active workspace to invite into.');
    expect((await notifier.remove(const Collaborator(id: 2, name: 'B', email: 'b@x.io'))).error, 'No active workspace.');

    final (c2, fake2) = await controller();
    fake2.loadError = const ApiException('boom');
    await c2.read(collaboratorsProvider.notifier).refresh();
    expect(c2.read(collaboratorsProvider).contributors, isEmpty, reason: 'a failed read shows the user alone');
    expect(c2.read(collaboratorsProvider).invites.length, 1, reason: 'the other list still loads');
  });

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    // ── Guidance Hub ───────────────────────────────────────────────────────────

    testWidgets('guidance hub: two columns on a wide window, tabs switch ($mode)', (tester) async {
      await _pumpPanel(tester, (a) => GuidanceHubPanel(args: a), dark: dark);
      expect(find.text('Suggested Automations'), findsOneWidget);
      expect(find.text('Discover automations your agent can do for you'), findsOneWidget);
      for (final c in automationCategories) {
        expect(find.text(c.label), findsOneWidget);
      }
      expect(find.text('Morning briefing'), findsOneWidget);
      expect(find.text('Send to chat'), findsNWidgets(6));
      // Side by side at lg.
      expect(tester.getTopLeft(find.text('Morning briefing')).dy, tester.getTopLeft(find.text('PR review reminder')).dy);
      expect(tester.getTopLeft(find.text('PR review reminder')).dx,
          greaterThan(tester.getTopLeft(find.text('Morning briefing')).dx));
      // A row's cards share a height.
      final cards = find.ancestor(of: find.text('Send to chat'), matching: find.byType(AnimatedContainer));
      expect(cards, findsWidgets);

      await _tap(tester, find.text('Business growth'));
      expect(find.text('Morning briefing'), findsNothing);
      expect(find.text('Lead follow-up'), findsOneWidget);
      expect(find.text('Send to chat'), findsNWidgets(6));
      await _tap(tester, find.text('Wellness'));
      expect(find.text('Focus blocks'), findsOneWidget);
      expect(find.text('Send to chat'), findsNWidgets(5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('guidance hub: one column on a narrow window ($mode)', (tester) async {
      await _pumpPanel(tester, (a) => GuidanceHubPanel(args: a), dark: dark, window: const Size(900, 900));
      expect(tester.getTopLeft(find.text('PR review reminder')).dy,
          greaterThan(tester.getTopLeft(find.text('Morning briefing')).dy));
      expect(tester.getTopLeft(find.text('PR review reminder')).dx, tester.getTopLeft(find.text('Morning briefing')).dx);
      expect(tester.takeException(), isNull);
    });

    testWidgets('guidance hub: send to chat stages the prompt and closes ($mode)', (tester) async {
      final h = await _pumpPanel(tester, (a) => GuidanceHubPanel(args: a), dark: dark);
      await _tap(tester, find.text('Money handling'));
      final card = find.ancestor(of: find.text('Invoice chaser'), matching: find.byType(Column)).first;
      await _tap(tester, find.descendant(of: card, matching: find.text('Send to chat')));
      expect(h.sent, [
        'Set up this automation for me — When an invoice passes its due date, send a polite reminder and escalate the tone after a second week.',
      ]);
      expect(h.closes, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('guidance hub: a send that did not land leaves it open ($mode)', (tester) async {
      final h = await _pumpPanel(tester, (a) => GuidanceHubPanel(args: a), dark: dark, sendLands: false);
      await _tap(tester, find.text('Send to chat').last);
      expect(h.sent.single, contains('Every evening, summarize what you got done today'));
      expect(h.closes, 0);
      await _tap(tester, find.byTooltip('Close Suggested Automations'));
      expect(h.closes, 1);
      expect(tester.takeException(), isNull);
    });

    // ── Team Space ─────────────────────────────────────────────────────────────

    testWidgets('team space: members, overflow and the subtitle ($mode)', (tester) async {
      final fake = _FakeCollaborators(members: const [
        Collaborator(id: 1, name: 'Ada Lovelace', email: 'ada@example.com'),
        Collaborator(id: 2, name: 'Bo Diddley', email: 'bo@x.io'),
        Collaborator(id: 3, name: 'Cy', email: 'cy@x.io'),
        Collaborator(id: 4, name: 'Di', email: 'di@x.io'),
        Collaborator(id: 5, name: 'Ed', email: 'ed@x.io'),
      ]);
      await _pumpPanel(tester, (a) => TeamSpacePanel(args: a), dark: dark, width: 340, collaborators: fake);
      expect(find.text('Team Space'), findsOneWidget);
      expect(find.text('Everyone with access to Acme'), findsOneWidget);
      expect(fake.calls, ['members 42', 'invites 42']);
      expect(find.text('AL'), findsOneWidget);
      expect(find.text('BD'), findsOneWidget);
      expect(find.text('C'), findsOneWidget);
      expect(find.text('D'), findsNothing, reason: 'past three faces');
      expect(find.text('+2'), findsOneWidget);
      expect(find.byTooltip('Di, Ed'), findsOneWidget);
      expect(find.byTooltip('Add a collaborator'), findsOneWidget);
      expect(find.textContaining('to invite someone by email.', findRichText: true), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('team space: no workspace, no members ($mode)', (tester) async {
      final fake = _FakeCollaborators();
      await _pumpPanel(tester, (a) => TeamSpacePanel(args: a), dark: dark, width: 340, workspace: null, collaborators: fake);
      expect(find.text('Everyone with access to this workspace'), findsOneWidget);
      expect(fake.calls, isEmpty);
      // The signed-in user stands in.
      expect(find.text('AL'), findsOneWidget);
      expect(find.text('+1'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('team space: invite by email ($mode)', (tester) async {
      final fake = _FakeCollaborators(members: const [Collaborator(id: 1, name: 'Ada Lovelace', email: 'ada@example.com')]);
      await _pumpPanel(tester, (a) => TeamSpacePanel(args: a), dark: dark, width: 340, collaborators: fake);
      await _tap(tester, find.byTooltip('Add a collaborator'));
      expect(find.text('Invite people to your workspace'), findsOneWidget);
      expect(find.text('Acme'), findsOneWidget);
      expect(find.text('Member'), findsOneWidget);

      // Empty, then malformed: a toast, nothing sent.
      await _tap(tester, find.text('Send invitation'));
      expect(find.text('Enter the email address of the person you want to invite.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'nope');
      await _tap(tester, find.text('Send invitation'));
      expect(find.text('That does not look like a valid email address.'), findsOneWidget);
      expect(fake.calls.where((c) => c.startsWith('invite ')), isEmpty);

      // Admin, held in flight: the spinner shows and Esc does nothing.
      await _tap(tester, find.text('Member'));
      await _tap(tester, find.text('Admin').last);
      expect(find.text('Admin'), findsOneWidget);
      await tester.enterText(find.byType(TextField), ' grace@x.io ');
      fake.inviteGate = Completer<void>();
      await tester.tap(find.text('Send invitation'));
      await tester.pump();
      expect(fake.calls.last, 'invite 42 grace@x.io admin');
      expect(find.byType(SpinIcon), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.text('Invite people to your workspace'), findsOneWidget);
      fake.inviteGate!.complete();
      await _wait(tester, 16);
      expect(find.text('Invite people to your workspace'), findsNothing);
      expect(find.text('Invite sent to grace@x.io'), findsOneWidget);
      expect(fake.calls.sublist(fake.calls.length - 2), ['members 42', 'invites 42']);
      await _drain(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('team space: a refused invite stays open; Maybe later, ✕ and Esc close ($mode)', (tester) async {
      final fake = _FakeCollaborators()..inviteError = const ApiException('Already invited.');
      await _pumpPanel(tester, (a) => TeamSpacePanel(args: a), dark: dark, width: 340, collaborators: fake,
          window: const Size(700, 900));
      await _tap(tester, find.byTooltip('Add a collaborator'));
      expect(find.text('Ahmed'), findsNothing, reason: 'no photo below md');
      await tester.enterText(find.byType(TextField), 'grace@x.io');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _wait(tester);
      expect(fake.calls.last, 'invite 42 grace@x.io member');
      expect(find.text('Already invited.'), findsOneWidget);
      expect(find.text('Invite people to your workspace'), findsOneWidget);

      await _tap(tester, find.text('Maybe later'));
      expect(find.text('Invite people to your workspace'), findsNothing);
      await _tap(tester, find.byTooltip('Add a collaborator'));
      expect(find.byType(TextField), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '', reason: 'a fresh form');
      await _tap(tester, find.byTooltip('Close'));
      expect(find.text('Invite people to your workspace'), findsNothing);
      await _tap(tester, find.byTooltip('Add a collaborator'));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _wait(tester);
      expect(find.text('Invite people to your workspace'), findsNothing);
      await _drain(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('team space: the photo column on a wide window ($mode)', (tester) async {
      await _pumpPanel(tester, (a) => TeamSpacePanel(args: a), dark: dark, width: 340);
      await _tap(tester, find.byTooltip('Add a collaborator'));
      expect(find.text('Ahmed'), findsOneWidget);
      expect(find.text('Dewi'), findsOneWidget);
      expect(find.text('Malia'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _wait(tester);
      expect(tester.takeException(), isNull);
    });

    // ── Workflow Automation ────────────────────────────────────────────────────

    testWidgets('workflow: defaults and copy ($mode)', (tester) async {
      await _pumpPanel(tester, (a) => WorkflowAutomationPanel(args: a), dark: dark, width: 560);
      expect(find.text('Workflow Automation'), findsOneWidget);
      expect(find.text('How your agent runs the work you hand it'), findsOneWidget);
      expect(find.text('AI models'), findsOneWidget);
      expect(find.text('Builder'), findsOneWidget);
      expect(find.text('Chat'), findsOneWidget);
      expect(find.text('Used for conversations and tools in chat.'), findsOneWidget);
      expect(find.text('Automations'), findsOneWidget);
      expect(find.text('Used for scheduled and background tasks.'), findsOneWidget);
      expect(find.text('Automatic'), findsNWidgets(2));
      expect(find.textContaining('Chat takes effect on your next message.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('workflow: pinning a chat model saves it everywhere ($mode)', (tester) async {
      final api = _FakeAutopilotApi();
      final h = await _pumpPanel(tester, (a) => WorkflowAutomationPanel(args: a), dark: dark, width: 560, autopilotApi: api);
      await _pick(tester, find.text('Automatic').first, 'Claude Opus 5.5', group: 'Claude');
      expect(h.container.read(builderModelProvider), 'claude-opus-5-5');
      expect(h.prefs.getString(chatModeKey), 'pinned');
      expect(h.prefs.getString(BuilderModelController.storageKey), 'claude-opus-5-5');
      expect(api.saves, ['7 claude-opus-5-5']);
      expect(find.text('Claude Opus 5.5'), findsOneWidget);
      expect(find.text(modelCostWarning), findsOneWidget);

      // The pill elsewhere moves: this row follows.
      h.container.read(builderModelProvider.notifier).set('gpt-5');
      await _wait(tester);
      expect(find.text('GPT-5'), findsOneWidget);

      // Back to Automatic: stored, nothing sent.
      await _pick(tester, find.text('GPT-5'), 'Automatic');
      expect(h.prefs.getString(chatModeKey), automaticModel);
      expect(api.saves.length, 1);
      expect(h.container.read(builderModelProvider), 'gpt-5', reason: 'the shared model is left alone');
      expect(find.text('Automatic'), findsNWidgets(2));
      await _drain(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('workflow: automations is stored; a stored chat pin reads back ($mode)', (tester) async {
      final api = _FakeAutopilotApi();
      final h = await _pumpPanel(tester, (a) => WorkflowAutomationPanel(args: a), dark: dark, width: 560,
          autopilotApi: api,
          prefs: {chatModeKey: 'pinned', BuilderModelController.storageKey: 'gpt-4o', automationsModeKey: 'gpt-5-nano'});
      expect(find.text('GPT-4o'), findsOneWidget);
      expect(find.text('GPT-5 Nano'), findsOneWidget);
      await _pick(tester, find.text('GPT-5 Nano'), 'GPT-5.6 Luna');
      expect(h.prefs.getString(automationsModeKey), 'gpt-5.6-luna');
      expect(find.text(modelCostWarning), findsNothing, reason: 'the default model warns of nothing');
      expect(h.container.read(builderModelProvider), 'gpt-4o', reason: 'automations is its own setting');
      await _pick(tester, find.text('GPT-5.6 Luna'), 'Claude Haiku 4.5', group: 'Claude');
      expect(h.prefs.getString(automationsModeKey), 'claude-haiku-4-5');
      expect(find.text(modelCostWarning), findsOneWidget);
      expect(api.saves, isEmpty);
      await _drain(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('workflow: no autopilot to save to ($mode)', (tester) async {
      final api = _FakeAutopilotApi();
      final h = await _pumpPanel(tester, (a) => WorkflowAutomationPanel(args: a), dark: dark, width: 560,
          autopilotApi: api, autopilotId: null);
      await _pick(tester, find.text('Automatic').first, 'GPT-5', group: 'GPT');
      expect(h.container.read(builderModelProvider), 'gpt-5');
      expect(api.saves, isEmpty);
      await _drain(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('workflow: a failed save toasts and keeps the choice ($mode)', (tester) async {
      final failing = _FakeAutopilotApi()..error = const ApiException('Could not save the model.');
      final h =
          await _pumpPanel(tester, (a) => WorkflowAutomationPanel(args: a), dark: dark, width: 560, autopilotApi: failing);
      await _pick(tester, find.text('Automatic').first, 'GPT-5', group: 'GPT');
      expect(failing.saves, ['7 gpt-5']);
      expect(h.container.read(builderModelProvider), 'gpt-5');
      await _wait(tester, 16);
      expect(find.text('Could not save the model.'), findsOneWidget);
      await _drain(tester);
      expect(tester.takeException(), isNull);
    });

    // ── Inside the real flyout ─────────────────────────────────────────────────

    testWidgets('the panels open from the sidebar; the model menu works in the flyout ($mode)', (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final api = _FakeAutopilotApi();
      final router = GoRouter(initialLocation: '/auto-pilot/superly-7', routes: [
        GoRoute(
          path: '/auto-pilot/:slug',
          builder: (_, s) => Scaffold(
            body: Row(children: [
              SizedBox(width: 256, child: SidebarAutopilot(location: s.uri.path, onBack: () {})),
              Expanded(
                child: AutopilotChatScreen(
                  key: ValueKey(s.uri.toString()),
                  slug: s.pathParameters['slug']!,
                  prompt: s.uri.queryParameters['prompt'],
                ),
              ),
            ]),
          ),
        ),
      ]);
      addTearDown(router.dispose);
      final container = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authControllerProvider.overrideWith(_SignedIn.new),
        workspacesProvider.overrideWith(() => _Workspaces(_acme)),
        collaboratorsApiProvider.overrideWithValue(_FakeCollaborators()),
        autopilotApiProvider.overrideWithValue(api),
      ]);
      addTearDown(container.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: dark ? ThemeMode.dark : ThemeMode.light,
          routerConfig: router,
        ),
      ));
      await _wait(tester, 10);

      HoverFlyoutState flyout(String label) =>
          tester.state<HoverFlyoutState>(find.byWidgetPredicate((w) => w is HoverFlyout && w.label == label));

      // Guidance Hub: a send stages the prompt in the composer and closes.
      await tester.tap(find.text('Guidance Hub'));
      await _wait(tester);
      expect(find.text('Suggested Automations'), findsOneWidget);
      await tester.tap(find.text('Send to chat').first);
      await _wait(tester, 10);
      expect(find.text('Suggested Automations'), findsNothing);
      final composer = tester.widget<TextField>(find.byType(TextField).last);
      expect(composer.controller!.text, startsWith('Set up this automation for me — Every morning'));

      // Team Space.
      await tester.tap(find.text('Team Space').first);
      await _wait(tester);
      expect(find.text('Everyone with access to Acme'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _wait(tester);

      // Workflow Automation: pick a model from the menu inside the flyout.
      await tester.tap(find.text('Workflow Automation').first);
      await _wait(tester);
      expect(flyout('Workflow Automation').isPinned, isTrue);
      await _pick(tester, find.text('Automatic').first, 'Claude Sonnet 5.5', group: 'Claude');
      expect(container.read(builderModelProvider), 'claude-sonnet-5-5');
      expect(api.saves, ['7 claude-sonnet-5-5']);
      expect(flyout('Workflow Automation').isOpen, isTrue, reason: 'picking does not dismiss the panel');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _wait(tester);
      expect(flyout('Workflow Automation').isOpen, isFalse);

      // Opened by hover: opening the menu pins the panel, so moving onto the
      // menu (outside the card) does not hover-close it.
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: const Offset(900, 850));
      await mouse.moveTo(tester.getCenter(find.text('Workflow Automation').first));
      await _wait(tester);
      expect(flyout('Workflow Automation').isOpen, isTrue);
      expect(flyout('Workflow Automation').isPinned, isFalse);
      // The chat row reads its stored pin back.
      expect(find.text('Claude Sonnet 5.5'), findsOneWidget);
      await mouse.moveTo(tester.getCenter(find.text('Claude Sonnet 5.5')));
      await _wait(tester);
      await tester.tap(find.text('Claude Sonnet 5.5'));
      await _wait(tester);
      expect(flyout('Workflow Automation').isPinned, isTrue);
      // Only the open menu has these.
      final gpt = find.text('GPT');
      // Below the expanded Claude group, so scrolled into the menu's view.
      await tester.ensureVisible(gpt);
      await tester.pump();
      await mouse.moveTo(tester.getCenter(gpt));
      await _wait(tester, 8);
      expect(flyout('Workflow Automation').isOpen, isTrue);
      await tester.tap(gpt);
      await _wait(tester);
      final luna = find.text('GPT-5.6 Luna');
      await tester.ensureVisible(luna);
      await tester.pump();
      await tester.tap(luna);
      await _wait(tester);
      expect(container.read(builderModelProvider), 'gpt-5.6-luna');
      expect(api.saves.last, '7 gpt-5.6-luna');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _drain(tester);
      expect(tester.takeException(), isNull);
    });
  }
}
