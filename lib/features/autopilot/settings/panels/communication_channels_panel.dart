import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/i18n.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../chat/action_links.dart' show startConnect;
import '../../../chat/channel_connect.dart' show ChannelPairingCode;
import '../../../chat/connectors.dart';
import '../../../projects/widgets/react_project_card.dart' show Tw;
import '../../../settings/billing/plans_api.dart' show openExternalUrlProvider;
import '../channels/channel_row.dart';
import '../connections/connected_status.dart';
import '../hover_flyout.dart';
import '../settings_panel.dart';

/// communication-channels/CommunicationChannelsPanel.jsx: where you can reach
/// this autopilot from, outside the app. One column, rows separated by rules.
///
/// What "Connect" does:
///   WhatsApp  POST /connectors/whatsapp/connect → a pairing code shown under
///             the row ([ChannelPairingCode]). The panel pins itself first
///             ([SettingsPanelArgs.onPin]) so a hover-opened flyout is not
///             closed over a code someone is typing into a phone, and stays
///             open after.
///   Telegram  the t.me link opens in the browser ([startConnect]); the panel
///   Slack Bot closes once it is open. A failure toasts and keeps it open.
///   no route  the request is staged in the composer
///             ([SettingsPanelArgs.sendToChat]) and the panel closes.
///
/// Only Slack has status and disconnect routes, so it is the one row that can
/// arrive "Connected" (and toggle to "Disconnect"); asked on open for the
/// open conversation's autopilot ([ConnectedStatus]).
///
/// A chat's channel chip publishes on [channelConnectBusProvider]; the rail
/// pins this panel open and the panel *claims* the request (consume, so it
/// runs exactly once however often the panel remounts) and presses that row —
/// the same handler a click runs. A request arriving while the panel is
/// already open is handled the same way.
///
/// The web passes a pre-opened browser tab along with a chip's request (pop-up
/// blockers); the desktop opens links with AppLinks.openExternal, so there is
/// none to carry.
class CommunicationChannelsPanel extends ConsumerStatefulWidget {
  const CommunicationChannelsPanel({super.key, required this.args});

  final SettingsPanelArgs args;

  @override
  ConsumerState<CommunicationChannelsPanel> createState() => _CommunicationChannelsPanelState();
}

class _CommunicationChannelsPanelState extends ConsumerState<CommunicationChannelsPanel> with ConnectedStatus {
  String _pendingId = '';
  String _disconnectingId = '';

  /// The code on screen and the row it belongs to.
  (String, WhatsappPairing)? _pairing;

  ProviderSubscription<ChannelConnectRequest?>? _bus;

  @override
  List<ConnectorRow> get statusRows => channels;

  @override
  Object? get statusAutopilotId => widget.args.autopilotId;

  @override
  void initState() {
    super.initState();
    refreshConnected();
    // Handed the live request on subscribing (it may have fired before this
    // panel mounted), then every later one. Claimed outside the build.
    _bus = ref.listenManual<ChannelConnectRequest?>(channelConnectBusProvider, (_, next) {
      if (next != null) scheduleMicrotask(_claim);
    }, fireImmediately: true);
  }

  @override
  void didUpdateWidget(CommunicationChannelsPanel old) {
    super.didUpdateWidget(old);
    connectedAutopilotChanged(old.args.autopilotId);
  }

  @override
  void dispose() {
    _bus?.close();
    super.dispose();
  }

  /// consumeChannelConnect, then press that row.
  void _claim() {
    if (!mounted) return;
    final request = ref.read(channelConnectBusProvider.notifier).consume();
    if (request == null) return;
    final channel = findChannel(request.channelId);
    if (channel != null) _action(channel);
  }

  Future<void> _action(ChatChannel channel) async {
    if (_pendingId.isNotEmpty) return;
    final args = widget.args;

    // Code flows first: they have a provider, but nothing to open.
    if (isCodeFlow(channel)) {
      args.onPin();
      // A fresh code supersedes whatever is showing.
      setState(() {
        _pairing = null;
        _pendingId = channel.id;
      });
      final autopilotId = args.autopilotId;
      if (autopilotId == null || '$autopilotId'.isEmpty) {
        setState(() => _pendingId = '');
        showToast(context, 'Open an autopilot first — a channel is paired to an agent.'.tr, error: true);
        return;
      }
      try {
        final pairing = await ref.read(connectorsApiProvider).whatsappPairing(autopilotId);
        if (!mounted) return;
        setState(() {
          _pendingId = '';
          _pairing = (channel.id, pairing);
        });
      } catch (e) {
        if (!mounted) return;
        setState(() => _pendingId = '');
        showToast(context, e is ApiException ? e.message : 'Could not connect {channel}'.trf({'channel': 'WhatsApp'}), error: true);
      }
      return;
    }

    // An external link (the extension's store page, once it has one).
    final href = channel.href;
    if (href != null) {
      await ref.read(openExternalUrlProvider)(href);
      return;
    }

    if (!hasConnectEndpoint(channel.provider)) {
      if (args.sendToChat(channelPromptFor(channel))) args.onClose();
      return;
    }

    setState(() => _pendingId = channel.id);
    final success = await startConnect(context, channel, autopilotId: args.autopilotId);
    if (!mounted) return;
    setState(() => _pendingId = '');
    if (success) args.onClose();
  }

  Future<void> _disconnect(ChatChannel channel) async {
    if (_disconnectingId.isNotEmpty) return;
    final autopilotId = widget.args.autopilotId;
    if (autopilotId == null || '$autopilotId'.isEmpty) {
      showToast(context, 'Open an autopilot first — a connection belongs to an agent.'.tr, error: true);
      return;
    }
    setState(() => _disconnectingId = channel.id);
    try {
      await ref.read(connectorsApiProvider).disconnect(channel.provider ?? '', autopilotId: autopilotId, name: channel.name);
      if (!mounted) return;
      setState(() => _disconnectingId = '');
      showToast(context, '{name} disconnected'.trf({'name': channel.name.tr}));
      forgetConnected(channel.id);
    } catch (e) {
      if (!mounted) return;
      setState(() => _disconnectingId = '');
      showToast(context, e is ApiException ? e.message : 'Could not disconnect {name}'.trf({'name': channel.name.tr}), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final ids = connectedIds;
    final pairing = _pairing;
    return FlyoutPanel(
      title: 'Communication Channels'.tr,
      subtitle: 'Reach your agent from the apps you already use'.tr,
      onClose: widget.args.onClose,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < channels.length; i++)
          // The code card counts as part of its own row: the rule runs under
          // both (divide-y: none above the first, none below the last).
          Container(
            key: ValueKey('channel-${channels[i].id}'),
            decoration: i == 0
                ? null
                : BoxDecoration(border: Border(top: BorderSide(color: dark ? Tw.darkBorder : Tw.gray100))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ChannelRow(
                channel: channels[i],
                onAction: _action,
                onDisconnect: hasDisconnectEndpoint(channels[i].provider) ? _disconnect : null,
                pending: _pendingId == channels[i].id,
                connected: ids.contains(channels[i].id),
                disconnecting: _disconnectingId == channels[i].id,
                checking: checking && hasStatusEndpoint(channels[i].provider),
              ),
              if (pairing != null && pairing.$1 == channels[i].id)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: ChannelPairingCode(pairing: pairing.$2, onDone: () => setState(() => _pairing = null)),
                ),
            ]),
          ),
      ]),
    );
  }
}
