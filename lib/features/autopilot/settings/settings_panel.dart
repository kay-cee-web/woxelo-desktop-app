import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What every Autopilot settings panel is handed (the web panels' props plus
/// what useOpenChatSlug / useOpenAutopilotId / useSendToChat read from the URL).
class SettingsPanelArgs {
  const SettingsPanelArgs({
    required this.onClose,
    required this.onPin,
    required this.chatSlug,
    required this.autopilotId,
    required this.sendToChat,
  });

  /// Closes the flyout (the panel's ✕).
  final VoidCallback onClose;

  /// Keeps it open while the panel is mid-action (e.g. a connect in flight).
  final VoidCallback onPin;

  /// The open conversation's slug (`/auto-pilot/<slug>`).
  final String chatSlug;

  /// useOpenAutopilotId: the open conversation's autopilot id — the loaded
  /// record's, else the slug's trailing digits; null when neither is known.
  final Object? autopilotId;

  /// useSendToChat: stages [text] in the open chat's composer (it never sends
  /// on its own). False when there is no chat or the text is blank.
  final bool Function(String text) sendToChat;
}

// ── channelConnectRequest.js ─────────────────────────────────────────────────

/// A chat's channel chip asking the Communication Channels panel to open on
/// that row and press it.
class ChannelConnectRequest {
  const ChannelConnectRequest({required this.channelId, required this.id, required this.createdAt});

  final String channelId;

  /// Bumps on every request, so asking twice for the same channel still fires.
  final int id;
  final DateTime createdAt;

  /// REQUEST_TTL_MS: a request nobody picked up in time is dropped rather
  /// than replayed whenever the panel next opens.
  static const ttl = Duration(seconds: 8);

  bool get live => DateTime.now().difference(createdAt) <= ttl;
}

class ChannelConnectBus extends Notifier<ChannelConnectRequest?> {
  int _sequence = 0;

  @override
  ChannelConnectRequest? build() => null;

  /// publish: the sidebar opens the Channels panel, pinned.
  void publish(String channelId) =>
      state = ChannelConnectRequest(channelId: channelId, id: ++_sequence, createdAt: DateTime.now());

  /// consumeChannelConnect: the panel takes the live request (once).
  ChannelConnectRequest? consume() {
    final request = state;
    if (request == null || !request.live) {
      state = null;
      return null;
    }
    state = null;
    return request;
  }
}

final channelConnectBusProvider =
    NotifierProvider<ChannelConnectBus, ChannelConnectRequest?>(ChannelConnectBus.new);

/// CHANNELS_SECTION_SLUG.
const channelsSectionSlug = 'communication-channels';
