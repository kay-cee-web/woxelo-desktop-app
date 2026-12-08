import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:woxelo_desktop/app.dart';
import 'package:woxelo_desktop/core/router/app_router.dart';
import 'package:woxelo_desktop/features/autopilot/autopilot_store.dart';
import 'package:woxelo_desktop/features/autopilot/settings/hover_flyout.dart';
import 'package:woxelo_desktop/features/autopilot/sidebar_autopilot.dart';
import 'package:woxelo_desktop/features/projects/all_projects_screen.dart';
import 'package:woxelo_desktop/features/shell/data/shell_data.dart';
import 'package:woxelo_desktop/features/tools/email/email_api.dart';
import 'package:woxelo_desktop/main.dart' as app;
import 'package:woxelo_desktop/features/support/tutorial_videos_api.dart';

/// Launches the real desktop app (real main(), saved session, live API) and
/// walks the ported screens, read-only: it opens screens and tabs, and never
/// creates, deletes or buys anything.
///
///   flutter test integration_test/click_through_test.dart -d windows
///
/// Set SHOT_DIR to save a PNG of the window after each step (Windows only;
/// uses tool/window_shot.ps1).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('click through the ported screens', (tester) async {
    final errors = <String>[];
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      errors.add(details.exceptionAsString().split('\n').first);
      previous?.call(details);
    };
    addTearDown(() => FlutterError.onError = previous);

    Future<void> settle([int seconds = 3]) async {
      for (var i = 0; i < seconds * 4; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        await tester.pump();
      }
    }

    final shotDir = Platform.environment['SHOT_DIR'];
    var step = 0;
    Future<void> shot(String name) async {
      step++;
      final script = Platform.environment['SHOT_SCRIPT'];
      if (shotDir == null || script == null) return;
      await Process.run('powershell', [
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', script, //
        '-Action', 'shot', '-Out', '$shotDir/${step.toString().padLeft(2, '0')}-$name.png',
      ]);
    }

    await app.main();
    await settle(6);
    expect(find.byType(WoxeloApp), findsOneWidget);
    // The saved session must have signed in; the login screen means it did not.
    expect(find.text('Sign in'), findsNothing, reason: 'expected a saved session');
    await shot('home');

    final container = ProviderScope.containerOf(tester.element(find.byType(WoxeloApp)));
    final router = container.read(routerProvider);

    Future<void> visit(String path, String expectText, {int wait = 4}) async {
      final before = errors.length;
      router.go(path);
      await settle(wait);
      final found = find.textContaining(expectText).evaluate().isNotEmpty;
      // ignore: avoid_print
      print(
        'VISIT $path → ${found ? 'ok' : 'MISSING "$expectText"'}'
        '${errors.length > before ? ' errors: ${errors.sublist(before)}' : ''}',
      );
      await shot(path.replaceAll(RegExp(r'[^a-z0-9]+'), '_'));
    }

    // Settings: open on User Details, then click every tab in the bar.
    await visit('/settings', 'Settings & Profile');
    for (final tab in [
      'Change Password',
      'Appearance',
      'Notifications',
      'Resell',
      'Plans and Billing',
      'Danger Zone',
      'User Details',
    ]) {
      final before = errors.length;
      // The bar scrolls sideways when the window is narrow.
      await tester.ensureVisible(find.text(tab).first);
      await settle(1);
      await tester.tap(find.text(tab).first);
      await settle(3);
      // ignore: avoid_print
      print('TAB $tab → ${errors.length > before ? 'errors: ${errors.sublist(before)}' : 'ok'}');
      await shot('settings_${tab.toLowerCase().replaceAll(' ', '_')}');
    }

    await visit('/settings/plans-billing', 'Monthly');
    await visit('/templates', 'Start from a website');
    await tester.tap(find.text('Mobile apps').first);
    await settle(3);
    await shot('templates_apps');
    await visit('/website-template', 'Website Template Management');
    await visit('/mobile-app-template', 'Mobile App Template Management');
    await visit('/all-projects', 'All Projects', wait: 6);
    await tester.tap(find.byTooltip('List view').first);
    await settle(2);
    await shot('all_projects_list');
    await tester.tap(find.text('All Status').first);
    await settle(1);
    await shot('all_projects_status_menu');
    await tester.tap(find.text('All Status').last);
    await settle(1);
    await visit('/tutorial-videos', 'Tutorial Videos', wait: 8);
    final videos = await container.read(tutorialVideosApiProvider).fetchAll();
    // ignore: avoid_print
    print('VIDEO LINKS: ${videos.take(3).map((v) => '${v.videoLink} -> ${v.youtubeId}').join(' , ')}');
    await visit('/resell', 'Resell Accounts');
    await visit('/react-projects', 'Projects');
    await visit('/gallery', 'Image Library');
    await visit('/livechat', 'Live Chat');
    await visit('/integrations', 'Integrations');

    // Autopilot: home, all, and the newest existing chat (opened, never sent to).
    await visit('/auto-pilot', 'Pick up where you left off', wait: 6);
    await visit('/auto-pilot/all', 'All Autopilots', wait: 5);
    final agents = container.read(autopilotsProvider).agents;
    // ignore: avoid_print
    print('AUTOPILOTS: ${agents.length}');
    if (agents.isNotEmpty) {
      await visit('/auto-pilot/${agents.first.slug}', 'Chat With', wait: 8);
      // Each settings flyout, pinned open by a click, read-only (no connect,
      // invite or model pick), then closed with Escape.
      for (final label in [
        'Guidance Hub',
        'App Connections',
        'Team Space',
        'Your Preferences',
        'Communication Channels',
        'Workflow Automation',
      ]) {
        final before = errors.length;
        // The rail scrolls: bring the row into view first, as a person would.
        final row = find.descendant(of: find.byType(SidebarAutopilot), matching: find.text(label));
        await tester.scrollUntilVisible(row, 60,
            scrollable: find.descendant(of: find.byType(SidebarAutopilot), matching: find.byType(Scrollable)).first);
        await settle(1); // draw the scroll before aiming at the row
        await tester.tap(row.first);
        await settle(4);
        final flyout = tester.state<HoverFlyoutState>(find.byWidgetPredicate((w) => w is HoverFlyout && w.label == label));
        // ignore: avoid_print
        print('FLYOUT $label → ${flyout.isOpen ? 'open' : 'NOT OPEN'}'
            '${errors.length > before ? ' errors: ${errors.sublist(before)}' : ''}');
        await shot('flyout_${label.toLowerCase().replaceAll(' ', '_')}');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await settle(1);
      }
    }
    await tester.tap(find.byTooltip('Back to menu').first);
    await settle(2);
    await shot('autopilot_back');

    // Statistics for the first project that has a slug and id (read-only).
    final projects = await container.read(allProjectsApiProvider).fetch();
    final withStats = projects.where((p) => (p.slug ?? '').isNotEmpty && p.projectId != null).firstOrNull;
    if (withStats != null) {
      await visit(
        '/website-statistics/${withStats.slug}?projectId=${withStats.projectId}&project_type=${withStats.type}'
        '&name=${Uri.encodeComponent(withStats.name)}',
        'Analytics',
        wait: 8,
      );
    }
    final legal = projects.where((p) => p.type == 'legal_page' && (p.slug ?? '').isNotEmpty).firstOrNull;
    if (legal != null) {
      router.push('/legal/${legal.slug}');
      await settle(5);
      // ignore: avoid_print
      print('VISIT /legal/${legal.slug} → ${find.text('Back').evaluate().isNotEmpty ? 'ok' : 'MISSING'}');
      await shot('legal');
      router.pop();
      await settle(2);
    }
    // The active workspace's page and every tab (opened, nothing saved).
    final ws = container.read(workspacesProvider).value?.active;
    if (ws != null) {
      for (final tab in ['details', 'team-members', 'allocation', 'auth', 'integrations', 'skills', 'configuration']) {
        await visit('/workspace/${ws.id}?tab=$tab', 'Workspace', wait: 5);
      }
    }
    await visit('/invite/not-a-real-token', 'invite', wait: 5);

    // Email pages, read-only: nothing is created, sent or saved.
    await visit('/email-campaign-templates', 'Templates', wait: 6);
    await visit('/create-email-campaign', 'Campaign', wait: 5);
    final lists = await container.read(emailApiProvider).fetchContactLists();
    if (lists.isNotEmpty) await visit('/contacts/${lists.first['id']}', 'contact', wait: 5);
    final campaigns = (await container.read(emailApiProvider).fetchEmailCampaigns()).campaigns;
    final slug = campaigns.map((c) => '${c['slug'] ?? ''}').where((s) => s.isNotEmpty).firstOrNull;
    if (slug != null) {
      router.push('/email-editor/$slug');
      await settle(6);
      // ignore: avoid_print
      print('VISIT /email-editor/$slug → ${find.text('Email Editor').evaluate().isNotEmpty ? 'ok' : 'MISSING'}');
      await shot('email_editor');
      router.pop();
      await settle(2);
    }

    // Help Center and Documentation: standalone, pushed, read-only.
    for (final (path, expect) in [
      ('/help-center?q=domain', 'result'),
      ('/help-center', 'Help'),
      ('/documentation', 'Quick start'),
      ('/documentation/website/templates', 'Templates'),
    ]) {
      router.push(path);
      await settle(5);
      // ignore: avoid_print
      print('VISIT $path → ${find.textContaining(expect).evaluate().isNotEmpty ? 'ok' : 'MISSING "$expect"'}');
      await shot(path.replaceAll(RegExp(r'[^a-z0-9]+'), '_'));
      router.pop();
      await settle(2);
    }

    // Community & Support is full-window and pushed, so Back returns.
    router.push('/community-and-support');
    await settle(3);
    // ignore: avoid_print
    print(
      'VISIT /community-and-support → '
      '${find.textContaining('Stuck on something').evaluate().isNotEmpty ? 'ok' : 'MISSING'}',
    );
    await shot('community');
    await tester.tap(find.text('Back').first);
    await settle(2);
    await shot('back_from_community');

    // ignore: avoid_print
    print('ERRORS (${errors.length}): ${errors.toSet().join(' | ')}');
  });
}
