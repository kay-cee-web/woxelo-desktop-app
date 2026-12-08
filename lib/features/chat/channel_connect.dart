import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/form_widgets.dart';
import '../../core/widgets/hoverable.dart';
import '../projects/widgets/react_project_card.dart' show SpinIcon, Tw, showWoxeloDialog, twText;
import '../autopilot/settings/settings_panel.dart' show channelConnectBusProvider;
import '../settings/billing/plans_api.dart' show openExternalUrlProvider;
import 'action_links.dart';
import 'connectors.dart';
import 'ai_message_text.dart' show chatMonoStyle;
import 'message_copy_button.dart';

/// communication-channels/channelConnectRequest.js (useRequestChannelConnect).
///
/// A channel chip publishes the request on [channelConnectBusProvider]: the
/// Autopilot rail's Settings group opens, pins the Communication Channels
/// flyout, and the panel claims the request and presses that row — the same
/// handler a click runs (see CommunicationChannelsPanel).
///
/// Returns true when [channelId] is a catalog row and the request went out,
/// as on the web.
///
/// Fallback, for a caller with no rail listening (outside a chat, or the
/// sidebar not mounted): if nobody has claimed the request after
/// [channelConnectFallbackDelay], it is withdrawn and the row's flow runs
/// here instead, the three ways the panel would:
///
///   code flow (WhatsApp)  a dialog fetches the pairing code and shows it
///                         (ChannelPairingCode.jsx)
///   link flow (Telegram,  [startConnect]: the link opens in the browser
///   Slack Bot)
///   no endpoint           [onAskAgent] gets the prompt the panel would send
///                         to the conversation (useSendToChat)
///
/// The fallback's own result is returned then. [autopilotId] is the
/// conversation's autopilot — a channel is paired to an agent.
///
/// The web also pre-opens a tab on the chip's click for link flows (pop-up
/// blockers); the desktop opens links with AppLinks.openExternal instead, so
/// the request carries no tab.
Future<bool> requestChannelConnect(
  BuildContext context,
  WidgetRef ref,
  String channelId, {
  Object? autopilotId,
  bool Function(String prompt)? onAskAgent,
}) async {
  final channel = findChannel(channelId);
  if (channel == null) return false;

  final bus = ref.read(channelConnectBusProvider.notifier);
  bus.publish(channel.id);
  final sent = ref.read(channelConnectBusProvider)?.id;

  await Future<void>.delayed(channelConnectFallbackDelay);
  if (!context.mounted) return true;
  final live = ref.read(channelConnectBusProvider);
  // Claimed (or superseded by a newer request): the panel has it.
  if (live == null || live.id != sent) return true;
  bus.consume();
  return runChannelConnectInline(context, ref, channel, autopilotId: autopilotId, onAskAgent: onAskAgent);
}

/// How long a chip's request may go unclaimed before [requestChannelConnect]
/// runs it inline. The rail opens and pins the panel within two frames.
const channelConnectFallbackDelay = Duration(milliseconds: 600);

/// The fallback half of [requestChannelConnect]: the row's flow run without
/// the panel.
Future<bool> runChannelConnectInline(
  BuildContext context,
  WidgetRef ref,
  ChatChannel channel, {
  Object? autopilotId,
  bool Function(String prompt)? onAskAgent,
}) async {
  if (channel.href != null) {
    await ref.read(openExternalUrlProvider)(channel.href!);
    return true;
  }
  if (channel.comingSoon) return false;

  if (isCodeFlow(channel)) {
    if (autopilotId == null || '$autopilotId'.isEmpty) {
      showToast(context, 'Open an autopilot first — a channel is paired to an agent.'.tr, error: true);
      return false;
    }
    await showWoxeloDialog<void>(
      context,
      builder: (_) => ChannelPairingDialog(channel: channel, autopilotId: autopilotId),
    );
    return true;
  }

  if (!hasConnectEndpoint(channel.provider)) {
    return onAskAgent?.call(channelPromptFor(channel)) ?? false;
  }

  if (_pending.contains(channel.id)) return false;
  _pending.add(channel.id);
  try {
    return await startConnect(context, channel, autopilotId: autopilotId);
  } finally {
    _pending.remove(channel.id);
  }
}

/// Channels whose connect request is in flight.
final _pending = <String>{};

/// The WhatsApp row's flow as a dialog: "Getting code", then the pairing card.
/// A failure toasts and closes it.
class ChannelPairingDialog extends ConsumerStatefulWidget {
  const ChannelPairingDialog({super.key, required this.channel, required this.autopilotId});

  final ChatChannel channel;
  final Object autopilotId;

  @override
  ConsumerState<ChannelPairingDialog> createState() => _ChannelPairingDialogState();
}

class _ChannelPairingDialogState extends ConsumerState<ChannelPairingDialog> {
  WhatsappPairing? _pairing;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final pairing = await ref.read(connectorsApiProvider).whatsappPairing(widget.autopilotId);
      if (mounted) setState(() => _pairing = pairing);
    } catch (e) {
      if (!mounted) return;
      final message = e is ApiException ? e.message : 'Could not connect WhatsApp'.tr;
      showToast(context, message, error: true);
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      width: 440,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
        boxShadow: Tw.shadowXl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(widget.channel.name.tr,
                    style: twText(16, weight: FontWeight.w600, color: dark ? Colors.white : Tw.gray900)),
              ),
              Hoverable(
                onTap: () => Navigator.of(context).maybePop(),
                tooltip: 'Close'.tr,
                builder: (hover) => Icon(LucideIcons.x,
                    size: 18, color: hover ? (dark ? Tw.gray200 : Tw.gray700) : Tw.gray400),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(widget.channel.detail.tr, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
          const SizedBox(height: 16),
          if (_pairing == null)
            Row(
              children: [
                SpinIcon(size: 16, color: dark ? Tw.gray300 : Tw.gray500),
                const SizedBox(width: 8),
                Text(widget.channel.pendingLabel?.tr ?? 'Connecting'.tr,
                    style: twText(14, color: dark ? Tw.gray300 : Tw.gray600)),
              ],
            )
          else
            ChannelPairingCode(pairing: _pairing!, onDone: () => Navigator.of(context).maybePop()),
        ],
      ),
    );
  }
}

/// "Send this message to {number} from the phone you want to connect.", kept
/// as one sentence for translators, with the number drawn bold.
List<InlineSpan> _numberSentence(String number, TextStyle bold) {
  final sentence = 'Send this message to {number} from the phone you want to connect.'.tr;
  final at = sentence.indexOf('{number}');
  if (at < 0) return [TextSpan(text: sentence)];
  return [
    TextSpan(text: sentence.substring(0, at)),
    TextSpan(text: number, style: bold),
    TextSpan(text: sentence.substring(at + '{number}'.length)),
  ];
}

/// communication-channels/ChannelPairingCode.jsx: send this text, to this
/// number, from the phone you want connected.
class ChannelPairingCode extends ConsumerWidget {
  const ChannelPairingCode({super.key, required this.pairing, required this.onDone});

  final WhatsappPairing pairing;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = context.isDark;
    final strong = dark ? Colors.white : Tw.gray900;
    final message = pairing.text.isEmpty ? pairing.code : pairing.text;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: dark ? Tw.darkBg : Tw.gray50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (pairing.instructions.isNotEmpty)
            Text(pairing.instructions, style: twText(14, color: dark ? Tw.gray300 : Tw.gray600))
          else
            Text.rich(
              TextSpan(children: _numberSentence(pairing.number, TextStyle(fontWeight: FontWeight.w600, color: strong))),
              style: twText(14, color: dark ? Tw.gray300 : Tw.gray600),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: dark ? Tw.darkCard : Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
                  ),
                  child: SelectableText(
                    message,
                    maxLines: 1,
                    style: chatMonoStyle(twText(14, weight: FontWeight.w600, color: strong)).copyWith(letterSpacing: .35),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              MessageCopyButton(text: message, tooltip: /*tr*/ 'Copy the pairing message'),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              if (pairing.waLink.isNotEmpty)
                Hoverable(
                  onTap: () => ref.read(openExternalUrlProvider)(pairing.waLink),
                  builder: (hover) => AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: hover ? const Color(0xFF15803D) : const Color(0xFF16A34A),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Open WhatsApp'.tr, style: twText(14, weight: FontWeight.w600, color: Colors.white)),
                        const SizedBox(width: 8),
                        const Icon(LucideIcons.externalLink, size: 16, color: Colors.white),
                      ],
                    ),
                  ),
                ),
              Hoverable(
                onTap: onDone,
                builder: (hover) => AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: hover ? (dark ? Tw.darkCard : Tw.gray100) : null,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: dark ? Tw.darkBorder : Tw.gray300),
                  ),
                  child: Text('Done'.tr,
                      style: twText(14, weight: FontWeight.w600, color: dark ? Tw.gray200 : Tw.gray700)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Your agent replies as soon as the message arrives. The code pairs one number — press Connect again to pair another.'.tr,
            style: twText(12, color: dark ? Tw.gray400 : Tw.gray500),
          ),
        ],
      ),
    );
  }
}
