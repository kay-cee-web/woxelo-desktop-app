import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:woxelo_desktop/features/auth/auth_controller.dart';
import 'package:woxelo_desktop/features/autopilot/autopilot_api.dart';
import 'package:woxelo_desktop/features/gallery/gallery_api.dart';
import 'package:woxelo_desktop/features/settings/profile/notification_settings_api.dart';
import 'package:woxelo_desktop/features/settings/profile/profile_api.dart';
import 'package:woxelo_desktop/features/shell/data/shell_data.dart';
import 'package:woxelo_desktop/features/tools/ada/ada_api.dart';
import 'package:woxelo_desktop/features/tools/email/email_api.dart';
import 'package:woxelo_desktop/features/tools/email/email_pages_api.dart';
import 'package:woxelo_desktop/features/tools/email/import_contacts_dialog.dart' show backendMapping;
import 'package:woxelo_desktop/features/tools/integrations/integrations_api.dart';
import 'package:woxelo_desktop/features/tools/livechat/livechat_api.dart';
import 'package:woxelo_desktop/features/workspace/workspace_api.dart';

import 'support/live_crud.dart';

const _email = 'zz-desktop-test@example.com';

/// The tools and settings on the real account: made or changed, read back,
/// put back. Nothing is sent to anyone: addresses are under example.com, and
/// no send, invite-by-email or AI request is made.
///
///   flutter test integration_test/live_crud_tools_test.dart -d windows
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('tools and settings: create, update, delete', (tester) async {
    final t = LiveCrud(tester);
    await t.start();
    try {
      for (final part in [_liveChat, _ada, _emailLists, _mailAccounts, _campaigns, _autopilots, _gallery, _integrations, _notifications, _profile, _workspaces]) {
        await part(t);
      }
    } finally {
      await t.finish();
    }
    expect(t.failures, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 15)));
}

Future<void> _liveChat(LiveCrud t) async {
  t.log('LIVE CHAT');
  final api = t.container.read(liveChatApiProvider);
  Future<LiveChatWidget?> row(String name) async => (await api.fetchLiveChats()).widgets.where((w) => w.name == name).firstOrNull;
  final id = await t.step('live chat: create', () async {
    await api.createLiveChat({'website': 'https://example.com', 'name': '$marker chat', 'email': _email, 'status': 1});
    final made = (await row('$marker chat'))!;
    t.undo('live chat', () => api.deleteLiveChat(made.id));
    return made.id as Object;
  });
  if (id == null) return;
  await t.step('live chat: update', () async {
    await api.updateLiveChat(id, {'website': 'https://example.com', 'name': '$marker chat 2', 'email': _email, 'status': 0});
    expect('${(await row('$marker chat 2'))?.id}', '$id');
  });
  await t.step('live chat help: create two, change, reorder, delete', () async {
    await api.createHelpCollection(id, {'title': 'First question?', 'description': 'The first answer.', 'category': 'General', 'order': 0});
    await api.createHelpCollection(id, {'title': 'Second question?', 'description': 'The second answer.', 'category': 'General', 'order': 1});
    Future<List<HelpFaq>> read() async => (await api.fetchHelpCollections(id))..sort((a, b) => a.orderNum.compareTo(b.orderNum));
    var faqs = await read();
    expect(faqs, hasLength(2));
    await api.updateHelpCollection(faqs.first.id, {'title': 'First question, changed?', 'description': 'Changed.', 'category': 'General'});
    await api.swapHelpOrder(livechatId: id, fromOrderId: faqs[0].orderId, toOrderId: faqs[1].orderId);
    faqs = await read();
    expect(faqs.map((f) => f.title), contains('First question, changed?'));
    expect(faqs.first.title, 'Second question?', reason: 'the order was swapped');
    for (final f in faqs) {
      await api.deleteHelpCollection(f.id);
    }
    expect(await api.fetchHelpCollections(id), isEmpty);
  });
  await t.step('live chat: sessions of a new widget', () async => expect(await api.fetchSessions(id), isEmpty));
  await t.step('live chat: delete', () async {
    await api.deleteLiveChat(id);
    t.undone('live chat');
    expect(await row('$marker chat 2'), isNull);
  });
}

Future<void> _ada(LiveCrud t) async {
  t.log('ADA');
  final api = t.container.read(adaApiProvider);
  Future<AdaWidget?> row(String name) async => (await api.fetchAll()).widgets.where((w) => w.name == name).firstOrNull;
  final id = await t.step('accessibility widget: create', () async {
    await api.create({'website': 'https://example.com', 'name': '$marker ada', 'email': _email, 'status': 1});
    final made = (await row('$marker ada'))!;
    t.undo('ada', () => api.delete(made.id!));
    return made.id!;
  }, serverBug: 'the users table has no num_ada_widgets column');
  if (id == null) return;
  await t.step('accessibility widget: update', () async {
    await api.update(id, {'website': 'https://example.com', 'name': '$marker ada 2', 'email': _email, 'status': 0});
    final saved = await row('$marker ada 2');
    expect('${saved?.id}', '$id');
    expect(saved!.active, isFalse);
  });
  await t.step('accessibility widget: delete', () async {
    await api.delete(id);
    t.undone('ada');
    expect(await row('$marker ada 2'), isNull);
  });
}

Future<void> _emailLists(LiveCrud t) async {
  t.log('CONTACTS');
  final lists = t.container.read(emailApiProvider);
  final pages = t.container.read(emailPagesApiProvider);
  Future<Map<String, dynamic>?> row(String name) async => (await lists.fetchContactLists(filters: {'search': name}))
      .where((l) => l.values.contains(name))
      .firstOrNull;
  final id = await t.step('contact list: create', () async {
    await lists.createContactList(name: '$marker list', description: 'made by a test', status: 'active');
    final made = (await row('$marker list'))!;
    t.undo('contact list', () async => lists.deleteContactList(made['id']));
    return made['id'] as Object;
  });
  if (id == null) return;
  await t.step('contact list: update', () async {
    await lists.updateContactList(id, name: '$marker list 2', description: 'changed', status: 'inactive');
    expect('${(await row('$marker list 2'))?['id']}', '$id');
  });
  ContactForm form(String first) => ContactForm(firstName: first, lastName: 'Person', email: _email, phone: '+440000000000', country: 'United Kingdom', city: 'London', address: '1 Test Street');
  final contact = await t.step('contact: create', () async {
    await pages.createContact(form(marker), listId: id);
    final made = (await pages.fetchContacts(listId: id)).contacts.single;
    t.undo('contact', () async => pages.deleteContact(made['id']));
    return made['id'] as Object;
  });
  if (contact != null) {
    await t.step('contact: update', () async {
      await pages.updateContact(contact, form('$marker 2'));
      expect((await pages.fetchContacts(listId: id)).contacts.single['first_name'], '$marker 2');
    });
    await t.step('contact: delete', () async {
      await pages.deleteContact(contact);
      t.undone('contact');
      expect((await pages.fetchContacts(listId: id)).contacts, isEmpty);
    });
  }
  await t.step('contacts: import a CSV', () async {
    final csv = CsvFile(name: 'zz.csv', bytes: utf8.encode('first_name,last_name,email\n$marker,One,zz-desktop-one@example.com\n$marker,Two,zz-desktop-two@example.com\n'));
    await pages.uploadImportedContact(id, backendMapping({'first_name': 0, 'last_name': 1, 'email': 2}), csv);
    var rows = (await pages.fetchContacts(listId: id)).contacts;
    for (var i = 0; i < 8 && rows.length < 2; i++) {
      await t.settle(1);
      rows = (await pages.fetchContacts(listId: id)).contacts;
    }
    for (final r in rows) {
      t.undo('imported contact ${r['id']}', () async => pages.deleteContact(r['id']));
    }
    expect(rows.map((r) => r['email']).toSet(), {'zz-desktop-one@example.com', 'zz-desktop-two@example.com'});
    for (final r in rows) {
      await pages.deleteContact(r['id']);
      t.undone('imported contact ${r['id']}');
    }
  });
  await t.step('contact list: delete', () async {
    await lists.deleteContactList(id);
    t.undone('contact list');
    expect(await row('$marker list 2'), isNull);
  });
}

Future<void> _mailAccounts(LiveCrud t) async {
  t.log('MAIL ACCOUNTS');
  final api = t.container.read(emailApiProvider);
  MailAccountForm form(String name) => MailAccountForm(
      host: 'smtp.example.com', username: _email, password: 'not-a-real-password', port: '587', encryptionType: 'tls', senderEmail: _email, senderName: name, status: 'inactive');
  Future<Map<String, dynamic>?> row(String name) async =>
      (await api.fetchMailAccounts(filters: {'search': name})).where((a) => a.values.contains(name)).firstOrNull;
  final id = await t.step('mail account: create', () async {
    await api.createMailAccount(form('$marker mail'));
    final made = (await row('$marker mail'))!;
    t.undo('mail account', () async => api.deleteMailAccount(made['id']));
    return made['id'] as Object;
  });
  if (id == null) return;
  await t.step('mail account: update', () async {
    await api.updateMailAccount(id, form('$marker mail 2'));
    expect('${(await row('$marker mail 2'))?['id']}', '$id');
  });
  await t.step('mail account: delete', () async {
    await api.deleteMailAccount(id);
    t.undone('mail account');
    expect(await row('$marker mail 2'), isNull);
  });
}

Future<void> _campaigns(LiveCrud t) async {
  t.log('CAMPAIGNS (drafts only, never sent)');
  final api = t.container.read(emailApiProvider);
  final pages = t.container.read(emailPagesApiProvider);
  Future<Object?> idOf(String slug) async =>
      (await api.fetchEmailCampaigns()).campaigns.where((c) => '${c['slug']}' == slug).firstOrNull?['id'];
  for (final (name, make) in [
    ('campaign from scratch', api.createCampaignFromScratch),
    ('campaign from a template', () => pages.createEmailCampaignFromTemplate('<div style="width:660px">$marker</div>')),
  ]) {
    final slug = await t.step('$name: create', () async {
      final slug = await make();
      final id = await idOf(slug);
      expect(id, isNotNull, reason: 'the new draft is in the list');
      t.undo(name, () async => api.deleteEmailCampaign(id));
      return slug;
    });
    if (slug == null) continue;
    await t.step('$name: save the design, read it back', () async {
      await pages.saveTemplateDraft(slug, '<div style="width:660px"><p>$marker changed</p></div>');
      expect((await pages.loadEditorCampaign(slug)).body, contains('$marker changed'));
    });
    await t.step('$name: delete', () async {
      await api.deleteEmailCampaign(await idOf(slug));
      t.undone(name);
      expect(await idOf(slug), isNull);
    });
  }
  await t.step('campaign templates: list and open one', () async {
    final all = await pages.fetchEmailCampaignTemplates();
    expect(all, isNotEmpty);
  });
}

Future<void> _autopilots(LiveCrud t) async {
  t.log('AUTOPILOTS');
  final api = t.container.read(autopilotApiProvider);
  final made = await t.step('autopilot: create', () async {
    final a = (await api.create())!;
    t.undo('autopilot', () async => api.delete(a.id));
    return a;
  });
  if (made == null) return;
  await t.step('autopilot: rename', () async {
    await api.rename(made.id, marker);
    expect((await api.fetchAll()).where((a) => '${a.id}' == '${made.id}').single.name, marker);
  });
  await t.step('autopilot: choose a model', () async => expect(await api.updateModel(made.id, 'claude-sonnet'), isNotNull));
  await t.step('autopilot: store a message and read it back (no AI)', () async {
    expect(await api.storeMessage(made.id, 'assistant', 'Hello from a test.'), isTrue);
    expect((await api.fetchMessages(made.id)).map((m) => m.content), contains('Hello from a test.'));
  });
  await t.step('autopilot: delete', () async {
    await api.delete(made.id);
    t.undone('autopilot');
    expect((await api.fetchAll()).where((a) => '${a.id}' == '${made.id}'), isEmpty);
  });
}

Future<void> _gallery(LiveCrud t) async {
  t.log('GALLERY');
  final api = t.container.read(galleryApiProvider);
  Future<List<MediaItem>> images() async => (await api.fetchGallery(type: 'image')).items;
  final before = (await t.step('gallery: read', images))?.map((i) => '${i.id}').toSet();
  if (before == null) return;
  final id = await t.step('gallery: upload an image', () async {
    await api.upload(UploadSource.bytes(tinyPng, 'zz-desktop-test.png'));
    final made = (await images()).where((i) => !before.contains('${i.id}')).toList();
    expect(made, hasLength(1));
    t.undo('gallery image', () => api.delete(made.single.id));
    return made.single.id;
  });
  if (id == null) return;
  await t.step('gallery: delete the image', () async {
    await api.delete(id);
    t.undone('gallery image');
    expect((await images()).map((i) => '${i.id}'), isNot(contains('$id')));
  });
}

Future<void> _integrations(LiveCrud t) async {
  t.log('INTEGRATIONS');
  final api = t.container.read(integrationsApiProvider);
  final before = await t.step('integrations: read', api.fetchAll);
  if (before == null) return;
  // One that isn't connected, so nothing of the account's is touched.
  const service = 'getresponse';
  if (before.any((i) => '${i['service']}' == service)) return t.skip('integration', '$service is already connected');
  final id = await t.step('integration: connect', () async {
    await api.create({'service': service, 'status': true, 'api_key': 'zz-desktop-test-not-a-real-key'});
    final made = (await api.fetchAll()).where((i) => '${i['service']}' == service).single;
    t.undo('integration', () => api.delete(made['id']));
    return made['id'] as Object;
  });
  if (id == null) return;
  await t.step('integration: disconnect', () async {
    await api.delete(id);
    t.undone('integration');
    expect((await api.fetchAll()).length, before.length);
  });
}

Future<void> _notifications(LiveCrud t) async {
  t.log('NOTIFICATIONS');
  final api = t.container.read(notificationSettingsApiProvider);
  final workspace = t.container.read(workspacesProvider).value!.active!.id;
  final before = await t.step('notification settings: read', () => api.fetch(workspace));
  final events = before?['events'];
  if (events is! Map || events.isEmpty) return t.skip('notification settings', 'no events');
  final event = '${events.keys.first}';
  final was = (events[event] as Map)['in_app'] as bool;
  Future<bool> now() async => (((await api.fetch(workspace))!['events'] as Map)[event] as Map)['in_app'] as bool;
  Future<void> set(bool on) => api.update(workspace, {'events': {event: {'in_app': on}}});
  await t.step('notification settings: switch one and back', () async {
    t.undo('notification $event', () => set(was));
    await set(!was);
    expect(await now(), !was);
    await set(was);
    expect(await now(), was);
    expect(await api.fetch(workspace), before, reason: 'nothing else moved');
    t.undone('notification $event');
  });
}

Future<void> _profile(LiveCrud t) async {
  t.log('PROFILE');
  final api = t.container.read(profileApiProvider);
  final auth = t.container.read(authControllerProvider.notifier);
  final user = t.container.read(authControllerProvider).value!;
  Map<String, String> form() => {for (final k in ProfileApi.fields) k: k == 'name' ? user.name : '${user.raw[k] ?? ''}'};
  // Saving sends every field, so one the account's answer leaves out would be blanked.
  final absent = ProfileApi.fields.where((k) => k != 'name' && !user.raw.containsKey(k)).toList();
  if (absent.isNotEmpty) return t.skip('profile', 'the account does not return $absent');
  // Saved exactly as it is. The server can't clear a field again (an empty city
  // becomes 00000, an empty skills keeps the old text), so nothing is changed.
  await t.step('profile: save it unchanged', () async {
    await api.updateProfile(user, form());
    await auth.refreshUser();
    final now = t.container.read(authControllerProvider).value!;
    expect({for (final k in ProfileApi.fields) k: '${now.raw[k] ?? ''}'}, {for (final k in ProfileApi.fields) k: '${user.raw[k] ?? ''}'});
  });
}

Future<void> _workspaces(LiveCrud t) async {
  t.log('WORKSPACES');
  final notifier = t.container.read(workspacesProvider.notifier);
  final api = t.container.read(workspaceApiProvider);
  final before = await t.container.read(workspacesProvider.future);
  final home = before.active!;
  final ids = before.list.map((w) => w.id).toSet();

  final made = await t.step('workspace: create, and move into it', () async {
    final w = await notifier.create('$marker workspace', 'made by a test');
    expect(ids, isNot(contains(w.id)));
    t
      ..undo('workspace ${w.id}', () async => api.deleteWorkspace('${w.id}'))
      ..undo('back to ${home.name}', () => notifier.switchTo(home));
    final state = await t.container.read(workspacesProvider.future);
    expect(state.active?.id, w.id);
    return w;
  });
  if (made == null) return;
  await t.step('workspace: rename and describe', () async {
    await api.updateWorkspace('${made.id}', name: '$marker workspace 2', description: 'changed');
    final saved = await api.fetchWorkspace('${made.id}');
    expect(saved['name'], '$marker workspace 2');
    expect(saved['description'], 'changed');
  });
  await t.step('workspace: members and invites', () async {
    expect(await api.fetchMembers('${made.id}'), isNotEmpty, reason: 'its owner');
    await api.fetchInvites('${made.id}');
  });
  await t.step('workspace: back to the one that was active', () async {
    await notifier.switchTo(home);
    t.undone('back to ${home.name}');
    expect((await t.container.read(workspacesProvider.future)).active?.id, home.id);
  });
  await t.step('workspace: delete the test one', () async {
    // Only ever the one made above.
    expect(ids, isNot(contains(made.id)));
    await api.deleteWorkspace('${made.id}');
    t.container.invalidate(workspacesProvider);
    final after = await t.container.read(workspacesProvider.future);
    expect(after.list.map((w) => w.id).toSet(), ids);
    expect(after.active?.id, home.id);
    t.undone('workspace ${made.id}');
  });
}
