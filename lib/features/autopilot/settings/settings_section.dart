import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, twText;
import '../autopilot_api.dart';
import '../autopilot_store.dart';
import 'hover_flyout.dart';
import 'panels/app_connections_panel.dart';
import 'panels/communication_channels_panel.dart';
import 'panels/guidance_hub_panel.dart';
import 'panels/team_space_panel.dart';
import 'panels/workflow_automation_panel.dart';
import 'settings_panel.dart';

/// useOpenChatSlug: the conversation open at [location], or null off a chat
/// (`/auto-pilot/all` is a page, not a chat).
String? openChatSlug(String location) {
  final match = RegExp(r'^/auto-pilot/([^/?#]+)').firstMatch(location);
  final segment = match?.group(1);
  if (segment == null || segment == 'all') return null;
  return Uri.decodeComponent(segment);
}

/// useOpenAutopilotId: the loaded record's id, else the slug's trailing
/// digits, else null.
Object? openAutopilotId(String slug, List<Autopilot> agents) {
  final match = agents.where((a) => a.slug == slug).firstOrNull;
  if (match != null) return match.id;
  final fallback = idFromSlug(slug) ?? '';
  return RegExp(r'^\d+$').hasMatch(fallback) ? fallback : null;
}

class SettingsSection {
  const SettingsSection(this.slug, this.label, this.icon, this.width, this.panel);

  final String slug;
  final String label;
  final IconData icon;
  final double Function(double window) width;
  final Widget Function(SettingsPanelArgs args) panel;
}

double _wide(double w) => (w - 300).clamp(0, 980).toDouble();

/// settingsSections.jsx (SETTINGS_SECTIONS).
final settingsSections = [
  SettingsSection('guidance-hub', /*tr*/ 'Guidance Hub', LucideIcons.compass, _wide, (a) => GuidanceHubPanel(args: a)),
  SettingsSection('app-connections', /*tr*/ 'App Connections', LucideIcons.blocks, _wide, (a) => AppConnectionsPanel(args: a)),
  SettingsSection('team-space', /*tr*/ 'Team Space', LucideIcons.users, (_) => 340, (a) => TeamSpacePanel(args: a)),
  SettingsSection('your-preferences', /*tr*/ 'Your Preferences', LucideIcons.slidersHorizontal, (_) => 320,
      (a) => PendingSettingsPanel(label: 'Your Preferences'.tr, onClose: a.onClose)),
  SettingsSection(channelsSectionSlug, /*tr*/ 'Communication Channels', LucideIcons.messagesSquare,
      (w) => (w - 300).clamp(0, 640).toDouble(), (a) => CommunicationChannelsPanel(args: a)),
  SettingsSection('workflow-automation', /*tr*/ 'Workflow Automation', LucideIcons.workflow,
      (w) => (w - 300).clamp(0, 560).toDouble(), (a) => WorkflowAutomationPanel(args: a)),
];

/// PendingPanel: what the web shows for a section with no panel yet.
class PendingSettingsPanel extends StatelessWidget {
  const PendingSettingsPanel({super.key, required this.label, required this.onClose});

  final String label;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => FlyoutPanel(
        title: label,
        onClose: onClose,
        child: Text('This panel is not built yet.'.tr,
            style: twText(14, color: context.isDark ? Tw.gray400 : Tw.gray500)),
      );
}

/// SidebarSettingsSection.jsx: the Settings group under Recents in the
/// Autopilot rail. Only on a conversation — its panels act on that chat.
/// A channel request from the chat opens the group and pins the Channels
/// panel.
class SidebarSettingsSection extends ConsumerStatefulWidget {
  const SidebarSettingsSection({super.key, required this.location});

  final String location;

  @override
  ConsumerState<SidebarSettingsSection> createState() => _SidebarSettingsSectionState();
}

class _SidebarSettingsSectionState extends ConsumerState<SidebarSettingsSection> {
  bool _open = true;
  final _channelsFlyout = GlobalKey<HoverFlyoutState>();

  @override
  void initState() {
    super.initState();
    // A request made just before this mounted (e.g. right after navigation).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final r = ref.read(channelConnectBusProvider);
      if (r != null && r.live) _openChannels();
    });
  }

  void _openChannels() {
    if (!mounted) return;
    setState(() => _open = true);
    WidgetsBinding.instance.addPostFrameCallback((_) => _channelsFlyout.currentState?.pinOpen());
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(channelConnectBusProvider, (_, next) {
      if (next != null && next.live) _openChannels();
    });
    final slug = openChatSlug(widget.location);
    if (slug == null) return const SizedBox.shrink();
    final agents = ref.watch(autopilotsProvider).agents;
    final dark = context.isDark;

    bool sendToChat(String text) {
      final trimmed = text.trim();
      if (trimmed.isEmpty) return false;
      context.go(Uri(path: '/auto-pilot/$slug', queryParameters: {'prompt': trimmed}).toString());
      return true;
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Hoverable(
        onTap: () => setState(() => _open = !_open),
        builder: (h) {
          final c = h ? (dark ? Tw.gray300 : Tw.gray600) : (dark ? Tw.gray500 : Tw.gray400);
          return Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
            child: Row(children: [
              Expanded(
                child: Text('SETTINGS'.tr, style: twText(10, weight: FontWeight.w600, color: c).copyWith(letterSpacing: 1)),
              ),
              AnimatedRotation(
                turns: _open ? .25 : 0,
                duration: const Duration(milliseconds: 200),
                child: Icon(LucideIcons.chevronRight, size: 12, color: c),
              ),
            ]),
          );
        },
      ),
      if (_open)
        for (final s in settingsSections)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: HoverFlyout(
              key: s.slug == channelsSectionSlug ? _channelsFlyout : null,
              label: s.label.tr,
              width: s.width,
              panel: (_, close, pin) => s.panel(SettingsPanelArgs(
                onClose: close,
                onPin: pin,
                chatSlug: slug,
                autopilotId: openAutopilotId(slug, agents),
                sendToChat: sendToChat,
              )),
              builder: (context, open) => _SettingsRow(icon: s.icon, label: s.label.tr, active: open),
            ),
          ),
    ]);
  }
}

/// SidebarNavItem with a trailing chevron: these rows open a panel, not a page.
class _SettingsRow extends StatelessWidget {
  const _SettingsRow({required this.icon, required this.label, required this.active});

  final IconData icon;
  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: _HoverTint(
        builder: (h) {
          final fg = active
              ? (dark ? Tw.white : Tw.primary700)
              : (h ? (dark ? Tw.white : Tw.gray900) : (dark ? Tw.gray400 : Tw.gray600));
          return AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: active
                  ? (dark ? Tw.gray800 : Tw.primary50)
                  : (h ? (dark ? Tw.gray800.withValues(alpha: .5) : Tw.gray50) : null),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(children: [
              Icon(icon, size: 16, color: active ? (dark ? Tw.primary400 : Tw.primary600) : Tw.gray400),
              const SizedBox(width: 10),
              Expanded(
                child: Text(label,
                    overflow: TextOverflow.ellipsis,
                    style: twText(14, weight: active ? FontWeight.w600 : FontWeight.w400, color: fg)),
              ),
              const Icon(LucideIcons.chevronRight, size: 14, color: Tw.gray400),
            ]),
          );
        },
      ),
    );
  }
}

/// Hover state without a tap handler (the flyout owns the tap).
class _HoverTint extends StatefulWidget {
  const _HoverTint({required this.builder});

  final Widget Function(bool hover) builder;

  @override
  State<_HoverTint> createState() => _HoverTintState();
}

class _HoverTintState extends State<_HoverTint> {
  bool _h = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: widget.builder(_h),
      );
}
