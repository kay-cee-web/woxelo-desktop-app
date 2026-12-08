import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:woxelo_desktop/core/network/api_client.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/widgets/popover.dart';
import 'package:woxelo_desktop/features/auth/auth_controller.dart';
import 'package:woxelo_desktop/features/auth/data/app_user.dart';
import 'package:woxelo_desktop/features/shell/data/shell_data.dart';
import 'package:woxelo_desktop/features/tools/integrations/integrations_api.dart';
import 'package:woxelo_desktop/features/workspace/invite_accept_screen.dart';
import 'package:woxelo_desktop/features/workspace/workspace_api.dart';
import 'package:woxelo_desktop/features/workspace/workspace_screen.dart';

class _FakeAuth extends AuthController {
  @override
  Future<AppUser?> build() async => const AppUser(id: 1, name: 'Ada Lovelace', email: 'ada@example.com');

  @override
  Future<void> refreshUser() async {}
}

class _FakeWorkspaces extends WorkspacesController {
  @override
  Future<WorkspacesState> build() async {
    final primary = Workspace(id: 3, name: 'Primary Space', createdAt: DateTime(2023));
    final acme = Workspace(id: 7, name: 'Acme HQ', createdAt: DateTime(2024));
    return WorkspacesState(list: [primary, acme], active: acme);
  }
}

/// Only switchTo's POST reaches the client; anything else is a test bug.
class _FakeClient implements ApiClient {
  final posts = <String>[];

  @override
  Future<dynamic> post(String path, {Object? body, String? fallback}) async {
    posts.add(path);
    return {'status': true};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

class _FakeIntegrations implements IntegrationsApi {
  @override
  Future<List<Map<String, dynamic>>> fetchAll() async => [
        {'id': 1, 'service': 'stripe'},
      ];

  @override
  Future<dynamic> create(Map<String, Object?> payload) async => {'data': {'id': 2}};

  @override
  Future<void> delete(Object? id) async {}
}

class _FakeApi implements WorkspaceApi {
  _FakeApi({
    this.failLoad = false,
    this.failMembers = false,
    this.failWrite = false,
    this.inviteValid = true,
    this.failAccept = false,
    this.noLinks = false,
  });

  final bool failLoad;
  final bool failMembers;
  final bool failWrite;
  final bool inviteValid;
  final bool failAccept;
  final bool noLinks;

  final calls = <String>[];
  int workspaceLoads = 0;
  int memberLoads = 0;
  int inviteLoads = 0;

  Map<String, dynamic> workspace = {
    'name': 'Acme HQ',
    'description': 'Our team space',
    'website_allocation': 1500,
    'websites_used': '296',
    'storage_allocation': 5,
    'storage_used': 0.07,
  };

  late List<Map<String, dynamic>> invites = [
    {'id': 20, 'type': 'email', 'email': 'new@acme.com', 'role': 'member', 'created_at': '2026-11-20T10:00:00Z'},
    if (!noLinks) ...[
      {'id': 21, 'type': 'link', 'token': 'tok-abc', 'role': 'admin', 'uses_count': 2, 'max_uses': 10},
      {'id': 22, 'type': 'link', 'url': 'https://app.woxelo.com/invite/xyz', 'role': 'member', 'max_uses': null},
    ],
  ];

  void _maybeFail(String message) {
    if (failWrite) throw ApiException(message);
  }

  @override
  Future<Map<String, dynamic>> fetchWorkspace(String id) async {
    workspaceLoads++;
    if (failLoad && workspaceLoads == 1) throw const ApiException('boom');
    return {...workspace};
  }

  @override
  Future<String?> updateWorkspace(String id, {required String name, required String description}) async {
    calls.add('PUT $id $name | $description');
    _maybeFail('The name has already been taken.');
    return null;
  }

  @override
  Future<String?> deleteWorkspace(String id) async {
    calls.add('DELETE $id');
    _maybeFail('You cannot leave this workspace.');
    return 'Workspace deleted successfully';
  }

  @override
  Future<List<WorkspaceMember>> fetchMembers(String id) async {
    memberLoads++;
    if (failMembers && memberLoads == 1) throw const ApiException('boom');
    return [
      WorkspaceMember.fromJson({
        'id': 10,
        'user': {'name': 'Ada Lovelace', 'email': 'ada@example.com'},
        'role': 'owner',
        'credits_used': 12,
        'apps_count': 3,
        'agents_count': 1,
        'last_active_at': '2 hours ago',
      }),
      WorkspaceMember.fromJson({'id': 11, 'name': 'Grace Hopper', 'email': 'grace@example.com', 'role': 'admin'}),
      WorkspaceMember.fromJson({'id': 12, 'name': 'Alan Turing', 'email': 'alan@example.com', 'role': 'member'}),
    ];
  }

  @override
  Future<List<WorkspaceInvite>> fetchInvites(String id) async {
    inviteLoads++;
    return [for (final i in invites) WorkspaceInvite(i)];
  }

  @override
  Future<String?> inviteByEmail(String id, {required String email, required String role}) async {
    calls.add('INVITE $email ${role.toLowerCase()}');
    _maybeFail('The email has already been invited.');
    invites = [...invites, {'id': 30, 'type': 'email', 'email': email, 'role': role.toLowerCase()}];
    return null;
  }

  @override
  Future<({WorkspaceInvite? invite, String? message})> createInviteLink(String id,
      {required String role, int? maxUses}) async {
    calls.add('LINK ${role.toLowerCase()} $maxUses');
    _maybeFail('Invite link limit reached.');
    final invite = {'id': 40, 'type': 'link', 'token': 'fresh', 'role': role.toLowerCase(), 'max_uses': maxUses};
    invites = [...invites, invite];
    return (invite: WorkspaceInvite(invite), message: null);
  }

  @override
  Future<String?> deleteInvite(String id, Object? inviteId) async {
    calls.add('DELETE INVITE $inviteId');
    _maybeFail('Could not cancel invite.');
    invites = invites.where((i) => i['id'] != inviteId).toList();
    return null;
  }

  @override
  Future<String?> updateMemberRole(String id, Object? memberId, String role) async {
    calls.add('ROLE $memberId $role');
    _maybeFail('Only the owner can change roles.');
    return null;
  }

  @override
  Future<String?> removeMember(String id, Object? memberId) async {
    calls.add('REMOVE $memberId');
    _maybeFail("You can't remove the workspace owner");
    return null;
  }

  @override
  Future<String?> updateAllocation(String id, AllocationField field, num amount) async {
    calls.add('ALLOC ${field.key} ${field.allocationField}=$amount');
    _maybeFail('Not enough in your package.');
    return null;
  }

  @override
  Future<InvitePreview> fetchInvite(String token) async {
    calls.add('GET INVITE $token');
    if (!inviteValid) throw const ApiException('Not found');
    return const InvitePreview({
      'role': 'admin',
      'workspace': {'name': 'Acme HQ'},
    });
  }

  @override
  Future<({Object? workspaceId, String? message})> acceptInvite(String token) async {
    calls.add('ACCEPT $token');
    if (failAccept) throw const ApiException('Invite expired');
    return (workspaceId: 7, message: null);
  }
}

Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

late GoRouter _router;
late _FakeClient _client;

Future<void> _pump(WidgetTester tester, String location,
    {required bool dark, required _FakeApi api, Size size = const Size(1360, 900)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  _client = _FakeClient();
  _router = GoRouter(initialLocation: location, routes: [
    GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('HOME PAGE'))),
    GoRoute(
      path: '/workspace/:id',
      builder: (_, s) => Scaffold(
        body: Column(children: [
          // Stands in for the header's workspace switcher, which keeps the list loaded.
          Consumer(builder: (_, ref, _) => Text('Header: ${ref.watch(workspacesProvider).value?.active?.name}')),
          Expanded(child: WorkspaceScreen(id: s.pathParameters['id']!, tab: s.uri.queryParameters['tab'])),
        ]),
      ),
    ),
    GoRoute(
      path: '/invite/:token',
      builder: (_, s) => Scaffold(body: InviteAcceptScreen(token: s.pathParameters['token']!)),
    ),
  ]);
  addTearDown(_router.dispose);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(_FakeAuth.new),
      workspacesProvider.overrideWith(_FakeWorkspaces.new),
      workspaceApiProvider.overrideWithValue(api),
      apiClientProvider.overrideWithValue(_client),
      integrationsApiProvider.overrideWithValue(_FakeIntegrations()),
      integrationsCountProvider.overrideWith((ref) async => 1),
    ],
    child: MaterialApp.router(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      routerConfig: _router,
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

WorkspacesState _workspaces(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(workspacesProvider).value!;

String get _location => _router.routeInformationProvider.value.uri.toString();

Finder _within(Key key, String text) => find.descendant(of: find.byKey(key), matching: find.text(text));

/// An option in the open dropdown.
Finder _option(String text) => find.descendant(of: find.byType(PopoverCard), matching: find.text(text));

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    group('WorkspaceScreen tabs ($mode)', () {
      testWidgets('defaults to Basic Information; tabs, badges and URL sync', (tester) async {
        final api = _FakeApi();
        await _pump(tester, '/workspace/7', dark: dark, api: api);
        expect(find.text('Workspace Settings'), findsOneWidget);
        expect(find.text('Manage members, allocation, and configuration for this workspace.'), findsOneWidget);
        for (final label in [
          'Basic Information',
          'Team Members',
          'Allocation',
          'Auth and Security',
          'Integrations',
          'Skills',
          'Configuration',
        ]) {
          expect(find.text(label), findsOneWidget);
        }
        expect(find.text('Builder+'), findsNWidgets(2));
        expect(find.text('Enterprise'), findsOneWidget);
        expect(find.text('Workspace name'), findsOneWidget);

        await _tap(tester, find.text('Auth and Security'));
        expect(_location, '/workspace/7?tab=auth');
        expect(find.text('Auth and security'), findsOneWidget);
        expect(find.text('Coming Soon'), findsOneWidget);

        await _tap(tester, find.text('Skills'));
        expect(find.text('Manage the skills available to agents in this workspace.'), findsOneWidget);
        expect(find.text('Coming Soon'), findsOneWidget);

        await _tap(tester, find.text('Configuration'));
        expect(find.text('Advanced configuration options for enterprise workspaces.'), findsOneWidget);

        await _tap(tester, find.text('Integrations'));
        expect(_location, '/workspace/7?tab=integrations');
        expect(find.text('Stripe'), findsOneWidget);
        expect(find.text('Integrated'), findsOneWidget);
        expect(find.text('Disconnect'), findsOneWidget);
        expect(find.text('Connect'), findsWidgets);
        expect(tester.takeException(), isNull);
      });

      testWidgets('deep links by key or label slug; unknown falls back', (tester) async {
        final api = _FakeApi();
        await _pump(tester, '/workspace/7?tab=team-members', dark: dark, api: api);
        expect(find.text('View and manage members and roles for this workspace.'), findsOneWidget);

        _router.go('/workspace/7?tab=Allocation');
        await _wait(tester);
        expect(find.text('Assign website allocation to your workspace.'), findsOneWidget);

        _router.go('/workspace/7?tab=nope');
        await _wait(tester);
        expect(find.text('Workspace name'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    });

    group('Basic Information ($mode)', () {
      testWidgets('loads, saves a rename and pushes it into the switcher', (tester) async {
        final api = _FakeApi();
        await _pump(tester, '/workspace/7', dark: dark, api: api);
        final name = find.byKey(const ValueKey('workspace-name'));
        expect(tester.widget<TextField>(name).controller!.text, 'Acme HQ');
        expect(tester.widget<TextField>(find.byKey(const ValueKey('workspace-description'))).controller!.text,
            'Our team space');

        await tester.enterText(name, 'Acme Global');
        await _tap(tester, find.text('Save Changes'));
        expect(api.calls, ['PUT 7 Acme Global | Our team space']);
        expect(find.text('Workspace updated successfully'), findsOneWidget);
        final state = _workspaces(tester);
        expect(state.active!.name, 'Acme Global');
        expect(state.list.map((w) => w.name), ['Primary Space', 'Acme Global']);
        expect(find.text('Header: Acme Global'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('save failure shows the server error', (tester) async {
        final api = _FakeApi(failWrite: true);
        await _pump(tester, '/workspace/7', dark: dark, api: api);
        await _tap(tester, find.text('Save Changes'));
        expect(find.text('The name has already been taken.'), findsOneWidget);
        expect(_workspaces(tester).active!.name, 'Acme HQ');
        expect(find.text('Header: Acme HQ'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('load error shows the banner; Try again reloads', (tester) async {
        final api = _FakeApi(failLoad: true);
        await _pump(tester, '/workspace/7', dark: dark, api: api);
        expect(find.text('Could not load workspace details.'), findsOneWidget);
        await _tap(tester, find.text('Try again'));
        expect(find.text('Could not load workspace details.'), findsNothing);
        expect(tester.widget<TextField>(find.byKey(const ValueKey('workspace-name'))).controller!.text, 'Acme HQ');
        expect(tester.takeException(), isNull);
      });

      testWidgets('leave: cancel does nothing; confirm deletes, moves to primary, goes home', (tester) async {
        final api = _FakeApi();
        await _pump(tester, '/workspace/7', dark: dark, api: api);
        expect(find.text('If you leave this workspace, you will lose access to all associated apps.'), findsOneWidget);

        await _tap(tester, find.text('Leave Workspace'));
        expect(find.text('Leave this workspace?'), findsOneWidget);
        await _tap(tester, find.text('Cancel'));
        expect(find.text('Leave this workspace?'), findsNothing);
        expect(api.calls, isEmpty);

        await _tap(tester, find.text('Leave Workspace'));
        await _tap(tester, find.text('Leave Workspace').last);
        expect(api.calls, ['DELETE 7']);
        expect(find.text('Workspace deleted successfully'), findsOneWidget);
        final state = _workspaces(tester);
        expect(state.list.map((w) => w.id), [3]);
        expect(state.active!.id, 3);
        expect(_client.posts, ['/workspaces/3/switch']);
        await _wait(tester);
        expect(find.text('HOME PAGE'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('leave failure toasts and stays', (tester) async {
        final api = _FakeApi(failWrite: true);
        await _pump(tester, '/workspace/7', dark: dark, api: api);
        await _tap(tester, find.text('Leave Workspace'));
        await _tap(tester, find.text('Leave Workspace').last);
        expect(find.text('You cannot leave this workspace.'), findsOneWidget);
        expect(_workspaces(tester).list, hasLength(2));
        await _wait(tester);
        expect(find.text('HOME PAGE'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    });

    group('Team Members ($mode)', () {
      testWidgets('lists members, stats, pending invites; search filters', (tester) async {
        final api = _FakeApi();
        await _pump(tester, '/workspace/7?tab=team-members', dark: dark, api: api);
        expect(find.text('Workspace members'), findsOneWidget);
        expect(find.text('1 Owner · 1 Admin · 1 Members'), findsOneWidget);
        expect(find.text('Credits Usage'), findsOneWidget);
        expect(find.text('Unlimited'), findsOneWidget);
        expect(find.text('Top builders'), findsOneWidget);
        expect(find.text('No activity in the last 30 days'), findsOneWidget);
        expect(find.text('PEOPLE (3)'), findsOneWidget);
        expect(find.text('Ada Lovelace'), findsOneWidget);
        expect(find.text('Owner'), findsOneWidget, reason: 'owner role is plain text');
        expect(find.text('2 hours ago'), findsOneWidget);
        expect(find.text('12'), findsOneWidget);
        expect(find.byTooltip('Remove member'), findsNWidgets(2), reason: 'not on the owner');
        expect(find.text('Pending Invites (1)'), findsOneWidget);
        expect(find.text('new@acme.com'), findsOneWidget);
        expect(find.text('11/20/2026'), findsOneWidget);

        await tester.enterText(find.byKey(const ValueKey('member-search')), 'ADMIN');
        await _wait(tester);
        expect(find.text('PEOPLE (1)'), findsOneWidget);
        expect(find.text('Grace Hopper'), findsOneWidget);
        expect(find.text('Alan Turing'), findsNothing);

        await tester.enterText(find.byKey(const ValueKey('member-search')), 'zzz');
        await _wait(tester);
        expect(find.text('No members match your search.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('role change saves; failure rolls back', (tester) async {
        final api = _FakeApi();
        await _pump(tester, '/workspace/7?tab=team-members', dark: dark, api: api);
        await _tap(tester, _within(const ValueKey('role-12'), 'Member'));
        await _tap(tester, _option('Admin'));
        expect(api.calls, ['ROLE 12 admin']);
        expect(find.text("Alan Turing's role updated to admin"), findsOneWidget);
        expect(_within(const ValueKey('role-12'), 'Admin'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('role change failure reverts', (tester) async {
        final api = _FakeApi(failWrite: true);
        await _pump(tester, '/workspace/7?tab=team-members', dark: dark, api: api);
        await _tap(tester, _within(const ValueKey('role-11'), 'Admin'));
        await _tap(tester, _option('Member'));
        expect(api.calls, ['ROLE 11 member']);
        expect(find.text('Only the owner can change roles.'), findsOneWidget);
        expect(_within(const ValueKey('role-11'), 'Admin'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('remove member confirms then drops the row', (tester) async {
        final api = _FakeApi();
        await _pump(tester, '/workspace/7?tab=team-members', dark: dark, api: api);
        await _tap(tester, find.byTooltip('Remove member').last);
        expect(find.text('Remove this member?'), findsOneWidget);
        expect(find.text('Alan Turing will lose access to this workspace immediately.'), findsOneWidget);
        await _tap(tester, find.text('Remove Member'));
        expect(api.calls, ['REMOVE 12']);
        expect(find.text('Alan Turing removed from workspace'), findsOneWidget);
        expect(find.text('Alan Turing'), findsNothing);
        expect(find.text('PEOPLE (2)'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('remove member failure keeps the row', (tester) async {
        final api = _FakeApi(failWrite: true);
        await _pump(tester, '/workspace/7?tab=team-members', dark: dark, api: api);
        await _tap(tester, find.byTooltip('Remove member').first);
        await _tap(tester, find.text('Remove Member'));
        expect(find.text("You can't remove the workspace owner"), findsOneWidget);
        expect(find.text('Grace Hopper'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('cancel a pending invite (revoke)', (tester) async {
        final api = _FakeApi();
        await _pump(tester, '/workspace/7?tab=team-members', dark: dark, api: api);
        await _tap(tester, find.byTooltip('Cancel invite'));
        expect(api.calls, ['DELETE INVITE 20']);
        expect(find.text('Invite canceled'), findsOneWidget);
        expect(find.text('new@acme.com'), findsNothing);
        expect(find.textContaining('Pending Invites'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('cancel invite failure keeps it', (tester) async {
        final api = _FakeApi(failWrite: true);
        await _pump(tester, '/workspace/7?tab=team-members', dark: dark, api: api);
        await _tap(tester, find.byTooltip('Cancel invite'));
        expect(find.text('Could not cancel invite.'), findsOneWidget);
        expect(find.text('new@acme.com'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('invite by email: validation, role, success refetches', (tester) async {
        final api = _FakeApi();
        await _pump(tester, '/workspace/7?tab=team-members', dark: dark, api: api);
        await _tap(tester, find.text('Invite Members'));
        expect(find.text('Invite by email'), findsOneWidget);
        expect(find.text('Create Invite Link'), findsOneWidget);
        await _tap(tester, find.text('Invite by email'));
        expect(find.text('Invite people to your workspace'), findsOneWidget);
        expect(find.text('Acme HQ'), findsOneWidget, reason: 'workspace name under the title');
        expect(find.text('Ahmed'), findsOneWidget);

        await _tap(tester, find.text('Send invitation'));
        expect(find.text('Enter an email address.'), findsOneWidget);
        await tester.enterText(find.byKey(const ValueKey('invite-email')), 'not-an-email');
        await _tap(tester, find.text('Send invitation'));
        expect(find.text('Enter a valid email address.'), findsOneWidget);
        expect(api.calls, isEmpty);

        await _tap(tester, _within(const ValueKey('invite-email-role'), 'Member'));
        await _tap(tester, _option('Admin'));
        await tester.enterText(find.byKey(const ValueKey('invite-email')), '  kat@acme.com ');
        final loadsBefore = api.inviteLoads;
        await _tap(tester, find.text('Send invitation'));
        expect(api.calls, ['INVITE kat@acme.com admin']);
        expect(find.text('Invite sent to kat@acme.com'), findsOneWidget);
        expect(find.text('Invite people to your workspace'), findsNothing);
        expect(api.inviteLoads, loadsBefore + 1);
        expect(find.text('Pending Invites (2)'), findsOneWidget);
        expect(find.text('kat@acme.com'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('invite by email: server error keeps the modal; Maybe later closes', (tester) async {
        final api = _FakeApi(failWrite: true);
        await _pump(tester, '/workspace/7?tab=team-members', dark: dark, api: api);
        await _tap(tester, find.text('Invite Members'));
        await _tap(tester, find.text('Invite by email'));
        await tester.enterText(find.byKey(const ValueKey('invite-email')), 'grace@example.com');
        await _tap(tester, find.text('Send invitation'));
        expect(find.text('The email has already been invited.'), findsOneWidget);
        expect(find.text('Invite people to your workspace'), findsOneWidget);
        await _tap(tester, find.text('Maybe later'));
        expect(find.text('Invite people to your workspace'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('create link from the email modal, then manage: copy and delete', (tester) async {
        String? copied;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
          return null;
        });
        addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

        final api = _FakeApi();
        await _pump(tester, '/workspace/7?tab=team-members', dark: dark, api: api);
        await _tap(tester, find.text('Invite Members'));
        await _tap(tester, find.text('Invite by email'));
        await _tap(tester, find.text('Invite via link'));
        expect(find.text('Invite people to your workspace'), findsNothing);
        expect(find.text('Create invite link'), findsOneWidget);
        expect(find.textContaining('Anyone with this link can join your workspace'), findsOneWidget);
        expect(find.text('10 uses'), findsOneWidget);

        await _tap(tester, _within(const ValueKey('link-role'), 'Member'));
        await _tap(tester, _option('Admin'));
        await _tap(tester, find.text('10 uses'));
        await _tap(tester, _option('Unlimited'));
        await _tap(tester, find.text('Create'));
        expect(api.calls, ['LINK admin null']);
        expect(find.text('Invite link created'), findsOneWidget);

        // onCreated: refetch and open the manage modal.
        expect(find.text('Invite links'), findsOneWidget);
        expect(find.text('https://app.woxelo.com/invite/fresh'), findsOneWidget);
        expect(find.text('Admin · 2/10 Uses'), findsOneWidget);
        expect(find.text('Member · 0/∞ Uses'), findsOneWidget);
        expect(find.text('Admin · 0/∞ Uses'), findsOneWidget);

        await _tap(tester, find.descendant(of: find.byKey(const ValueKey('link-21')), matching: find.byTooltip('Copy link')));
        expect(copied, 'https://app.woxelo.com/invite/tok-abc');
        expect(find.byTooltip('Copied'), findsOneWidget);
        await _wait(tester);
        await _wait(tester);
        expect(find.byTooltip('Copied'), findsNothing);

        await _tap(tester,
            find.descendant(of: find.byKey(const ValueKey('link-22')), matching: find.byTooltip('Remove invite link')));
        expect(api.calls.last, 'DELETE INVITE 22');
        expect(find.text('Invite link removed'), findsOneWidget);
        expect(find.text('https://app.woxelo.com/invite/xyz'), findsNothing);

        await _tap(tester, find.byTooltip('Close'));
        expect(find.text('Invite links'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('manage links: empty state; Create Invite Link opens the create modal', (tester) async {
        final api = _FakeApi(noLinks: true);
        await _pump(tester, '/workspace/7?tab=team-members', dark: dark, api: api);
        await _tap(tester, find.byTooltip('More'));
        await _tap(tester, find.text('Manage Invite Links'));
        expect(find.text('No invite links yet'), findsOneWidget);
        expect(find.text('Create an invite link to easily share access to this workspace.'), findsOneWidget);
        await _tap(tester, find.text('Create Invite Link'));
        expect(find.text('Create invite link'), findsOneWidget);
        await _tap(tester, find.text('Create'));
        expect(api.calls, ['LINK member 10']);
        expect(find.text('Invite links'), findsOneWidget);
        expect(find.text('Member · 0/10 Uses'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('create link failure and remove-link failure toast', (tester) async {
        final api = _FakeApi(failWrite: true);
        await _pump(tester, '/workspace/7?tab=team-members', dark: dark, api: api);
        await _tap(tester, find.text('Invite Members'));
        await _tap(tester, find.text('Create Invite Link'));
        await _tap(tester, find.text('Create'));
        expect(find.text('Invite link limit reached.'), findsOneWidget);
        expect(find.text('Create invite link'), findsOneWidget);
        await _tap(tester, find.text('Cancel'));
        expect(find.text('Create invite link'), findsNothing);

        await _tap(tester, find.byTooltip('More'));
        await _tap(tester, find.text('Manage Invite Links'));
        await _tap(tester, find.byTooltip('Remove invite link').first);
        expect(find.text('Could not cancel invite.'), findsOneWidget);
        expect(find.text('https://app.woxelo.com/invite/tok-abc'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('members load error shows the banner; Try again reloads', (tester) async {
        final api = _FakeApi(failMembers: true);
        await _pump(tester, '/workspace/7?tab=team-members', dark: dark, api: api);
        expect(find.text('Could not load members.'), findsOneWidget);
        await _tap(tester, find.text('Try again'));
        expect(find.text('Could not load members.'), findsNothing);
        expect(find.text('Grace Hopper'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('fits the minimum window', (tester) async {
        final api = _FakeApi();
        await _pump(tester, '/workspace/7?tab=team-members', dark: dark, api: api, size: const Size(960, 640));
        expect(find.text('Grace Hopper'), findsOneWidget);
        await _tap(tester, find.text('Invite Members'));
        await _tap(tester, find.text('Invite by email'));
        expect(find.text('Invite people to your workspace'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    });

    group('Allocation ($mode)', () {
      testWidgets('shows remaining per resource, sanitises input, saves', (tester) async {
        final api = _FakeApi();
        await _pump(tester, '/workspace/7?tab=allocation', dark: dark, api: api);
        expect(find.text('Website Remaining'), findsOneWidget);
        expect(find.text('1,204'), findsOneWidget);
        expect(find.text('296 used of 1,500'), findsOneWidget);
        expect(find.text('Website Allocation'), findsOneWidget);

        final field = find.byKey(const ValueKey('allocation-value'));
        await _tap(tester, find.text('Save Changes'));
        expect(api.calls, isEmpty, reason: 'nothing typed yet');

        await tester.enterText(field, 'abc0042e+');
        await _wait(tester);
        expect(tester.widget<TextField>(field).controller!.text, '42');
        await _tap(tester, find.text('Save Changes'));
        expect(api.calls, ['ALLOC websites website_allocation=42']);
        expect(find.text('Website allocation updated'), findsOneWidget);
        expect(tester.widget<TextField>(field).controller!.text, isEmpty);
        expect(find.text('0'), findsWidgets, reason: '42 - 296 floors at 0');
        expect(find.text('296 used of 42'), findsOneWidget);

        await _tap(tester, find.text('Storage'));
        expect(find.text('Assign storage allocation to your workspace.'), findsOneWidget);
        expect(find.text('Storage Allocation (GB)'), findsOneWidget);
        expect(find.text('4.93 GB'), findsOneWidget);
        expect(find.text('72 MB used of 5 GB'), findsOneWidget);
        expect(find.text('GB'), findsOneWidget, reason: 'unit inside the field');
        await tester.enterText(field, '00.5.5x');
        await _wait(tester);
        expect(tester.widget<TextField>(field).controller!.text, '0.55');
        await _tap(tester, find.text('Save Changes'));
        expect(api.calls.last, 'ALLOC storage storage_allocation=0.55');
        expect(find.text('492 MB'), findsOneWidget);

        for (final label in [
          'Mobile App',
          'Website to Mobile App',
          'Website Optimization',
          'Email Campaign',
          'Sales Funnel',
          'Token',
          'Team',
          'Resell',
          'Custom Domain',
          'Ada Widget',
          'Live Chat Widget',
          'Agent',
          'Integration',
        ]) {
          expect(find.text(label), findsOneWidget);
        }
        await _tap(tester, find.text('Live Chat Widget'));
        expect(find.text('Live Chat Widget Remaining'), findsOneWidget);
        expect(find.text('0 used of 0'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('save failure toasts; load error retries', (tester) async {
        final api = _FakeApi(failWrite: true, failLoad: true);
        await _pump(tester, '/workspace/7?tab=allocation', dark: dark, api: api);
        expect(find.text('Could not load allocation data.'), findsOneWidget);
        await _tap(tester, find.text('Try again'));
        expect(find.text('Website Remaining'), findsOneWidget);
        await tester.enterText(find.byKey(const ValueKey('allocation-value')), '5');
        await _tap(tester, find.text('Save Changes'));
        expect(find.text('Not enough in your package.'), findsOneWidget);
        expect(tester.widget<TextField>(find.byKey(const ValueKey('allocation-value'))).controller!.text, '5');
        expect(tester.takeException(), isNull);
      });
    });

    group('InviteAcceptScreen ($mode)', () {
      testWidgets('valid invite: accept joins, refreshes and opens the workspace', (tester) async {
        final api = _FakeApi();
        await _pump(tester, '/invite/tok-abc', dark: dark, api: api);
        expect(api.calls, ['GET INVITE tok-abc']);
        expect(find.text('Join Acme HQ'), findsOneWidget);
        expect(find.text("You've Been Invited As Admin."), findsOneWidget);
        await _tap(tester, find.text('Accept Invite'));
        expect(api.calls.last, 'ACCEPT tok-abc');
        expect(find.text("You've joined Acme HQ! Redirecting..."), findsOneWidget);
        await _wait(tester);
        expect(_location, '/workspace/7');
        expect(find.text('Workspace Settings'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('invalid or expired token shows the error card', (tester) async {
        final api = _FakeApi(inviteValid: false);
        await _pump(tester, '/invite/bad', dark: dark, api: api);
        expect(find.text('Invite unavailable'), findsOneWidget);
        expect(find.text('This invite link is invalid or has expired.'), findsOneWidget);
        expect(find.text('Accept Invite'), findsNothing);
        await _tap(tester, find.text('Go to Dashboard'));
        expect(find.text('HOME PAGE'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('accept failure (already used) shows the error card', (tester) async {
        final api = _FakeApi(failAccept: true);
        await _pump(tester, '/invite/used', dark: dark, api: api);
        await _tap(tester, find.text('Accept Invite'));
        expect(find.text('Invite unavailable'), findsOneWidget);
        expect(find.text('Could not accept this invite. It may have already been used or expired.'), findsOneWidget);
        expect(find.text('Could not accept this invite.'), findsOneWidget);
        await _wait(tester);
        await _wait(tester);
        expect(_location, '/invite/used');
        expect(tester.takeException(), isNull);
      });
    });
  }

  test('formatAllocation and sanitizeAllocationInput match the web', () {
    expect(formatAllocation(null), '0');
    expect(formatAllocation('1204'), '1,204');
    expect(formatAllocation(-3), '0');
    expect(formatAllocation(0.07, 'GB'), '72 MB');
    expect(formatAllocation(12.5, 'GB'), '12.5 GB');
    expect(formatAllocation(0, 'GB'), '0 GB');
    expect(sanitizeAllocationInput('0005', fractional: false), '5');
    expect(sanitizeAllocationInput('1.2.3', fractional: false), '123');
    expect(sanitizeAllocationInput('0.5', fractional: true), '0.5');
    expect(sanitizeAllocationInput('.', fractional: true), '.');
    expect(resolveWorkspaceTab('Team-Members'), 'team-members');
    expect(resolveWorkspaceTab('basic-information'), 'details');
    expect(resolveWorkspaceTab('x'), isNull);
  });
}
