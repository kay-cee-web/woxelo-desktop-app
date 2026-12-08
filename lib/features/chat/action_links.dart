import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../core/i18n/i18n.dart';
import '../../core/navigation/app_links.dart';
import '../../core/network/api_exception.dart';
import '../../core/widgets/form_widgets.dart';
import '../settings/billing/plans_api.dart' show openExternalUrlProvider;
import 'connectors.dart';

/// chat/actionLinks.js (withActionLinks) and chat/useConnectLinkClicks.js:
/// a bare URL in a reply becomes a labelled link ("Connect Google"), and
/// pressing a connect link runs the connect request with the bearer token
/// instead of opening an endpoint a browser cannot authenticate against.
///
/// Every other link opens through [openChatLink]: an app path in the app (or
/// the browser, if that screen is not native yet — see [AppLinks.open]) and
/// anything else in the system browser.

// ── actionLinks.js ───────────────────────────────────────────────────────────

final _urlPattern = RegExp(r'''https?://[^\s<>()\[\]"'`]+''');
final _trailing = RegExp(r'[.,;:!?]+$');

String _title(String word) => word.isEmpty ? word : word[0].toUpperCase() + word.substring(1);

final _actions = <(RegExp, String Function(RegExpMatch))>[
  (RegExp(r'/connectors/([a-z0-9-]+)/connect\b', caseSensitive: false), (m) => 'Connect {name}'.trf({'name': _title(m.group(1)!)})),
  (RegExp(r'/connectors/([a-z0-9-]+)/disconnect\b', caseSensitive: false), (m) => 'Disconnect {name}'.trf({'name': _title(m.group(1)!)})),
];

/// labelFor: what the button for [url] says — a known action, else the host.
String actionLabelFor(String url) {
  for (final (test, label) in _actions) {
    final m = test.firstMatch(url);
    if (m != null) return label(m);
  }
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return 'Open link'.tr;
  return 'Open {host}'.trf({'host': uri.host.replaceFirst(RegExp(r'^www\.'), '')});
}

bool _isLabelled(String line, int index) {
  final before = line.substring(index - 8 < 0 ? 0 : index - 8, index);
  return RegExp(r'\]\($').hasMatch(before) ||
      RegExp(r'\($').hasMatch(before) ||
      RegExp(r'''href=["']?$''').hasMatch(before);
}

String _linkifyLine(String line) => line.replaceAllMapped(_urlPattern, (m) {
      final match = m.group(0)!;
      if (_isLabelled(line, m.start)) return match;
      final trailing = _trailing.firstMatch(match)?.group(0) ?? '';
      final url = trailing.isEmpty ? match : match.substring(0, match.length - trailing.length);
      return '[${actionLabelFor(url)}]($url)$trailing';
    });

/// withActionLinks: the reply with its bare URLs labelled as Markdown links.
/// Already-labelled links, fenced code and indented code are left alone, and
/// sentence punctuation stays outside the link.
String withActionLinks(String? markdown) {
  final text = markdown ?? '';
  if (!text.contains('http')) return text;
  var inFence = false;
  return text.split('\n').map((line) {
    if (RegExp(r'^\s*(```|~~~)').hasMatch(line)) {
      inFence = !inFence;
      return line;
    }
    if (inFence || RegExp(r'^(\s{4,}|\t)').hasMatch(line)) return line;
    return _linkifyLine(line);
  }).join('\n');
}

// ── useConnectLinkClicks.js ──────────────────────────────────────────────────

final _connectPath = RegExp(r'/connectors/([a-z0-9-]+)/connect\b', caseSensitive: false);

String _param(String href, String name) {
  final uri = Uri.tryParse(href);
  return uri == null ? '' : (uri.queryParameters[name] ?? '');
}

/// connectionFromHref: the connection a connect link asks for, or null for a
/// link to leave alone (not a connect route, or a provider with no flow). The
/// link's own `?service=` wins over the catalog row's.
ChatConnection? connectionFromHref(String? href) {
  final m = _connectPath.firstMatch(href ?? '');
  if (m == null) return null;
  final provider = m.group(1)!.toLowerCase();
  if (!hasConnectEndpoint(provider)) return null;
  final service = _param(href!, 'service').toLowerCase();
  final row = findConnection(provider, service) ?? findConnection(provider);
  final base = row ?? ChatConnection(id: provider, name: _title(provider), detail: '', provider: provider);
  return ChatConnection(
    id: base.id,
    name: base.name,
    detail: base.detail,
    provider: provider,
    service: service.isNotEmpty ? service : (row?.service ?? ''),
  );
}

/// The autopilot a connect link was written for (`?autopilot_id=`), or null.
String? autopilotIdFromHref(String href) {
  final id = _param(href, 'autopilot_id');
  return id.isEmpty ? null : id;
}

enum ChatLinkKind {
  /// A `/connectors/{app}/connect` link taken over by [startConnect].
  connect,

  /// A path in the web app: opened with [AppLinks.open].
  app,

  /// Anywhere else: opened in the system browser.
  external,

  /// Nothing to open (an empty href or a bare `#fragment`).
  none,
}

class ChatLinkTarget {
  const ChatLinkTarget(this.kind, this.target, {this.connection});

  final ChatLinkKind kind;

  /// The app path (with its query) for [ChatLinkKind.app], else the href.
  final String target;
  final ChatConnection? connection;
}

/// What pressing [href] in a reply does.
ChatLinkTarget classifyChatLink(String href) {
  final h = href.trim();
  if (h.isEmpty || h.startsWith('#')) return ChatLinkTarget(ChatLinkKind.none, h);
  final connection = connectionFromHref(h);
  if (connection != null) return ChatLinkTarget(ChatLinkKind.connect, h, connection: connection);
  if (h.startsWith('/') && !h.startsWith('//')) return ChatLinkTarget(ChatLinkKind.app, h);
  final uri = Uri.tryParse(h);
  final appHost = Uri.parse(AppConfig.webAppUrl).host;
  if (uri != null && uri.hasScheme && uri.host.isNotEmpty && uri.host == appHost) {
    final path = uri.path.isEmpty ? '/' : uri.path;
    return ChatLinkTarget(
      ChatLinkKind.app,
      '$path${uri.hasQuery ? '?${uri.query}' : ''}${uri.hasFragment ? '#${uri.fragment}' : ''}',
    );
  }
  return ChatLinkTarget(ChatLinkKind.external, h);
}

/// A connect link already being fetched: a second press would start a second
/// consent flow for the same grant.
bool _connectBusy = false;

/// Pressing a link in a chat reply. [autopilotId] is the thread's own
/// autopilot, used when a connect link does not name one.
Future<void> openChatLink(BuildContext context, String href, {Object? autopilotId}) async {
  final link = classifyChatLink(href);
  final container = ProviderScope.containerOf(context, listen: false);
  switch (link.kind) {
    case ChatLinkKind.none:
      return;
    case ChatLinkKind.connect:
      if (_connectBusy) return;
      _connectBusy = true;
      try {
        await startConnect(context, link.connection!, autopilotId: autopilotIdFromHref(href) ?? autopilotId);
      } finally {
        _connectBusy = false;
      }
    case ChatLinkKind.app:
      await AppLinks.open(context, link.target);
    case ChatLinkKind.external:
      await container.read(openExternalUrlProvider)(link.target);
  }
}

/// connectorsApi.startConnect: fetch [connection]'s link with the bearer token
/// and open it in the system browser. Toasts its own failures. True when the
/// link was opened.
///
/// The web pre-opens a blank tab on the click (openTab) so pop-up blockers let
/// it through, hands it the URL once known (handOff), closes it again on a
/// failure, and falls back to the current window when blocked. None of that
/// exists on the desktop: the link opens through [openExternalUrlProvider]
/// (AppLinks.openExternal), and a browser that refuses it is a failure toast.
Future<bool> startConnect(BuildContext context, ConnectorRow connection, {Object? autopilotId, String? service}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final provider = connection.provider ?? '';
  if (!hasConnectEndpoint(provider)) {
    showToast(context, 'No connect endpoint for this app'.tr, error: true);
    return false;
  }
  if (autopilotId == null || '$autopilotId'.isEmpty) {
    showToast(context, 'Open an autopilot first — a connection is granted to an agent.'.tr, error: true);
    return false;
  }
  try {
    final url = await container.read(connectorsApiProvider).connectUrl(
          provider,
          autopilotId: autopilotId,
          service: service ?? connection.service ?? '',
          name: connection.name,
        );
    final opened = await container.read(openExternalUrlProvider)(url);
    if (!opened) {
      if (context.mounted) showToast(context, '{name} sign-in could not be opened in your browser.'.trf({'name': connection.name}), error: true);
      return false;
    }
    return true;
  } on ApiException catch (e) {
    if (context.mounted) showToast(context, e.message, error: true);
    return false;
  } catch (_) {
    if (context.mounted) showToast(context, 'Could not connect {name}'.trf({'name': connection.name}), error: true);
    return false;
  }
}
