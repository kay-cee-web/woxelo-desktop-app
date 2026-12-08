import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/i18n.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../chat/action_links.dart' show startConnect;
import '../../../chat/connectors.dart';
import '../connections/connected_status.dart';
import '../connections/connection_row.dart';
import '../hover_flyout.dart';
import '../settings_panel.dart';

/// app-connections/AppConnectionsPanel.jsx: the apps the autopilot can be
/// hooked up to, two across (one below the `lg` breakpoint).
///
/// What a click does:
///  - a row with a connect route (the five Google rows, which differ only by
///    `service`; Outlook, Notion, Linear, Slack) fetches its consent URL for
///    the open conversation's autopilot and opens it ([startConnect]);
///  - a row without one (Intercom) stages a request in the composer
///    ([SettingsPanelArgs.sendToChat]) and closes the panel.
///
/// What is already connected is asked on open ([ConnectedStatus]): one Google
/// call answers all five Google rows by service. Connected Google rows are a
/// state; Notion, Outlook, Linear and Slack can be disconnected in place.
///
/// The row spins for as long as the consent screen is open. On the web that is
/// "until the consent tab closes" (polled every 700 ms), then the panel closes.
/// A desktop app cannot see a browser tab, so this watches the app window
/// instead: the row stays "Connecting" while the user is away in the browser
/// and the panel closes when the window comes back to the foreground. If the
/// window never loses focus (the browser opened behind it, or on another
/// screen), the wait ends after [browserHandoffGrace]. The panel is pinned for
/// the duration ([SettingsPanelArgs.onPin]): leaving the window for the
/// browser would otherwise close a hover-opened flyout over the spinning row.
/// A failure keeps the panel open with its toast, so the row can be retried.
class AppConnectionsPanel extends ConsumerStatefulWidget {
  const AppConnectionsPanel({super.key, required this.args});

  final SettingsPanelArgs args;

  /// How long a connect waits for the window to lose focus to the browser
  /// before treating the handoff as done anyway.
  static const browserHandoffGrace = Duration(seconds: 5);

  @override
  ConsumerState<AppConnectionsPanel> createState() => _AppConnectionsPanelState();
}

class _AppConnectionsPanelState extends ConsumerState<AppConnectionsPanel> with ConnectedStatus {
  String _pendingId = '';
  String _disconnectingId = '';

  AppLifecycleListener? _watcher;
  Timer? _grace;

  @override
  List<ConnectorRow> get statusRows => connections;

  @override
  Object? get statusAutopilotId => widget.args.autopilotId;

  @override
  void initState() {
    super.initState();
    refreshConnected();
  }

  @override
  void didUpdateWidget(AppConnectionsPanel old) {
    super.didUpdateWidget(old);
    connectedAutopilotChanged(old.args.autopilotId);
  }

  @override
  void dispose() {
    _stopWatching();
    super.dispose();
  }

  void _stopWatching() {
    _watcher?.dispose();
    _watcher = null;
    _grace?.cancel();
    _grace = null;
  }

  /// The consent screen is done with: stop spinning and close, as the web does
  /// when the consent tab goes away.
  void _handoffFinished() {
    _stopWatching();
    if (!mounted) return;
    setState(() => _pendingId = '');
    widget.args.onClose();
  }

  Future<void> _connect(ChatConnection connection) async {
    if (!hasConnectEndpoint(connection.provider)) {
      if (widget.args.sendToChat(connectionPromptFor(connection))) widget.args.onClose();
      return;
    }
    if (_pendingId.isNotEmpty) return;

    widget.args.onPin();
    _stopWatching();
    setState(() => _pendingId = connection.id);

    final success = await startConnect(context, connection, autopilotId: widget.args.autopilotId);
    if (!mounted) return;
    if (!success) {
      setState(() => _pendingId = '');
      return;
    }

    // Under way in the browser: spin until the window comes back.
    var left = false;
    _watcher = AppLifecycleListener(onStateChange: (state) {
      if (state != AppLifecycleState.resumed) {
        left = true;
        _grace?.cancel();
        _grace = null;
      } else if (left) {
        _handoffFinished();
      }
    });
    _grace = Timer(AppConnectionsPanel.browserHandoffGrace, () {
      if (!left) _handoffFinished();
    });
  }

  /// disconnectApp + handleDisconnect: revoke, toast, cross the row off. The
  /// panel stays open; nothing is re-fetched.
  Future<void> _disconnect(ChatConnection connection) async {
    if (_disconnectingId.isNotEmpty) return;
    final autopilotId = widget.args.autopilotId;
    if (autopilotId == null || '$autopilotId'.isEmpty) {
      showToast(context, 'Open an autopilot first — a connection belongs to an agent.'.tr, error: true);
      return;
    }
    setState(() => _disconnectingId = connection.id);
    try {
      await ref.read(connectorsApiProvider).disconnect(connection.provider ?? '', autopilotId: autopilotId, name: connection.name);
      if (!mounted) return;
      setState(() => _disconnectingId = '');
      showToast(context, '{name} disconnected'.trf({'name': connection.name}));
      forgetConnected(connection.id);
    } catch (e) {
      if (!mounted) return;
      setState(() => _disconnectingId = '');
      showToast(context, e is ApiException ? e.message : 'Could not disconnect {name}'.trf({'name': connection.name}), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    // lg:grid-cols-2 — the viewport, as Tailwind measures it.
    final columns = MediaQuery.sizeOf(context).width >= 1024 ? 2 : 1;
    final ids = connectedIds;

    Widget row(ChatConnection c) => ConnectionRow(
          key: ValueKey('connection-${c.id}'),
          connection: c,
          onConnect: _connect,
          onDisconnect: hasDisconnectEndpoint(c.provider) ? _disconnect : null,
          pending: _pendingId == c.id,
          disconnecting: _disconnectingId == c.id,
          connected: ids.contains(c.id),
          checking: checking && hasStatusEndpoint(c.provider),
        );

    return FlyoutPanel(
      title: 'App Connections'.tr,
      subtitle: 'Connect the apps your agent works with'.tr,
      onClose: widget.args.onClose,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < connections.length; i += columns) ...[
          if (i > 0) const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var j = 0; j < columns; j++) ...[
                if (j > 0) const SizedBox(width: 12),
                Expanded(child: i + j < connections.length ? row(connections[i + j]) : const SizedBox()),
              ],
            ]),
          ),
        ],
      ]),
    );
  }
}
