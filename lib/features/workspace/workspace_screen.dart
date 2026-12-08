import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/form_widgets.dart';
import '../../core/widgets/hoverable.dart';
import '../projects/widgets/react_project_card.dart' show Tw, TwButton, showConfirmDialog, twText;
import '../shell/data/shell_data.dart';
import '../shell/page_frame.dart';
import 'allocation_tab.dart';
import 'members_tab.dart';
import 'workspace_api.dart';
import 'workspace_integrations_tab.dart';
import 'workspace_widgets.dart';

/// WORKSPACE_SWITCH_RELOAD_DELAY_MS in lib/workspaces.js: long enough for the
/// "Workspace deleted" toast to be read before leaving the page.
const workspaceSwitchDelay = Duration(milliseconds: 800);

class WorkspaceTab {
  const WorkspaceTab(this.key, this.label, this.icon, {this.badge});

  final String key;
  final String label;
  final IconData icon;
  final String? badge;
}

/// TABS.
const workspaceTabs = [
  WorkspaceTab('details', /*tr*/ 'Basic Information', LucideIcons.fileText),
  WorkspaceTab('team-members', /*tr*/ 'Team Members', LucideIcons.users),
  WorkspaceTab('allocation', /*tr*/ 'Allocation', LucideIcons.slidersHorizontal),
  WorkspaceTab('auth', /*tr*/ 'Auth and Security', LucideIcons.lock),
  WorkspaceTab('integrations', /*tr*/ 'Integrations', LucideIcons.puzzle, badge: 'Builder+'),
  WorkspaceTab('skills', /*tr*/ 'Skills', LucideIcons.sparkles, badge: 'Builder+'),
  WorkspaceTab('configuration', /*tr*/ 'Configuration', LucideIcons.settings, badge: 'Enterprise'),
];

/// resolveTabKey: accepts a tab key or its slugified label
/// ("Team Members" → "team-members"); unknown or missing → null.
String? resolveWorkspaceTab(String? param) {
  if (param == null || param.isEmpty) return null;
  final normalized = param.toLowerCase();
  for (final t in workspaceTabs) {
    if (t.key == normalized || t.label.toLowerCase().replaceAll(RegExp(r'\s+'), '-') == normalized) return t.key;
  }
  return null;
}

/// (SidebarPages)/workspace/[id]/page.jsx — route `/workspace/:id?tab=<key>`.
///
/// "Workspace Settings": Basic Information (rename, leave), Team Members
/// (members, roles, email invites, invite links), Allocation, Integrations,
/// and the three "Coming Soon" tabs. The active tab lives in the URL so the
/// header's "Team Members" link deep-links into it.
class WorkspaceScreen extends StatefulWidget {
  const WorkspaceScreen({super.key, required this.id, this.tab});

  /// The `[id]` route param.
  final String id;

  /// `?tab=` from the URL.
  final String? tab;

  @override
  State<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen> {
  late String _tab = resolveWorkspaceTab(widget.tab) ?? 'details';

  @override
  void didUpdateWidget(covariant WorkspaceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tab != widget.tab || oldWidget.id != widget.id) {
      _tab = resolveWorkspaceTab(widget.tab) ?? 'details';
    }
  }

  /// handleTabChange: the URL is the source of truth, so the tab is written
  /// back to it (router.replace on the web).
  void _select(String key) {
    if (key == _tab) return;
    setState(() => _tab = key);
    GoRouter.maybeOf(context)?.go('/workspace/${widget.id}?tab=$key');
  }

  Widget _body() => switch (_tab) {
        'details' => WorkspaceDetailsTab(workspaceId: widget.id),
        'team-members' => MembersTab(workspaceId: widget.id),
        'allocation' => AllocationTab(workspaceId: widget.id),
        'auth' => _PlaceholderTab(
            title: 'Auth and security'.tr,
            description: 'Manage sign-in methods, session policies, and security settings for this workspace.'.tr,
            comingSoon: true,
          ),
        'integrations' => const WorkspaceIntegrationsTab(),
        'skills' => _PlaceholderTab(
            title: 'Skills'.tr,
            description: 'Manage the skills available to agents in this workspace.'.tr,
            comingSoon: true,
          ),
        'configuration' => _PlaceholderTab(
            title: 'Configuration'.tr,
            description: 'Advanced configuration options for enterprise workspaces.'.tr,
            comingSoon: true,
          ),
        _ => const SizedBox.shrink(),
      };

  @override
  Widget build(BuildContext context) {
    final t = WsTone(context);
    return PageFrame(children: [
      Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1400),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: t.dark ? Tw.darkBorder : Tw.gray100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(LucideIcons.building2, size: 20, color: t.muted),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Text('Workspace Settings'.tr,
                    style: twText(36, lineHeight: 40, weight: FontWeight.w800, color: t.strong)),
              ),
            ]),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.only(left: 52),
              child: Text('Manage members, allocation, and configuration for this workspace.'.tr,
                  style: twText(16, color: t.muted)),
            ),
            const SizedBox(height: 32),
            _TabBar(active: _tab, onSelect: _select),
            const SizedBox(height: 24),
            WsCard(
              // Keyed so each tab (and each workspace) mounts fresh, as on the web.
              child: KeyedSubtree(key: ValueKey('${widget.id}/$_tab'), child: _body()),
            ),
          ]),
        ),
      ),
      const SizedBox(height: 32),
    ]);
  }
}

/// The tab strip: icon, label, plan badge, underline on the active tab;
/// scrolls sideways on a narrow window (`overflow-x-auto`).
class _TabBar extends StatelessWidget {
  const _TabBar({required this.active, required this.onSelect});

  final String active;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = WsTone(context);
    return Container(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: t.border)),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final (i, tab) in workspaceTabs.indexed) ...[
            if (i > 0) const SizedBox(width: 4),
            Semantics(
              button: true,
              selected: tab.key == active,
              child: Hoverable(
                onTap: () => onSelect(tab.key),
                builder: (hover) {
                  final on = tab.key == active;
                  final color = on
                      ? (t.dark ? Tw.primary400 : Tw.primary600)
                      : (hover ? t.strong : t.muted);
                  return Stack(children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(tab.icon, size: 16, color: color),
                        const SizedBox(width: 8),
                        Text(tab.label.tr, style: twText(14, weight: FontWeight.w600, color: color)),
                        if (tab.badge != null) ...[const SizedBox(width: 8), PlanBadge(tab.badge!)],
                      ]),
                    ),
                    if (on)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: Container(
                          height: 2,
                          decoration:
                              BoxDecoration(color: Tw.primary600, borderRadius: BorderRadius.circular(999)),
                        ),
                      ),
                  ]);
                },
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

/// Badge: the orange "Builder+" / "Enterprise" / "Coming Soon" chip.
class PlanBadge extends StatelessWidget {
  const PlanBadge(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF7C2D12).withValues(alpha: .2) : const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
            color: dark ? const Color(0xFF7C2D12).withValues(alpha: .4) : const Color(0xFFFED7AA)),
      ),
      child: Text(label, style: twText(11, lineHeight: 16, weight: FontWeight.w600, color: Tw.orange600)),
    );
  }
}

/// PlaceholderTab.
class _PlaceholderTab extends StatelessWidget {
  const _PlaceholderTab({required this.title, required this.description, this.comingSoon = false});

  final String title;
  final String description;
  final bool comingSoon;

  @override
  Widget build(BuildContext context) {
    final t = WsTone(context);
    return WsCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Flexible(child: Text(title, style: twText(16, weight: FontWeight.w600, color: t.strong))),
          if (comingSoon) ...[const SizedBox(width: 8), PlanBadge('Coming Soon'.tr)],
        ]),
        const SizedBox(height: 4),
        Text(description, style: twText(14, color: t.muted)),
      ]),
    );
  }
}

// ── Basic Information ────────────────────────────────────────────────────────

/// DetailsTab: rename / describe the workspace, and leave (delete) it.
class WorkspaceDetailsTab extends ConsumerStatefulWidget {
  const WorkspaceDetailsTab({super.key, required this.workspaceId});

  final String workspaceId;

  @override
  ConsumerState<WorkspaceDetailsTab> createState() => _WorkspaceDetailsTabState();
}

class _WorkspaceDetailsTabState extends ConsumerState<WorkspaceDetailsTab> {
  final _name = TextEditingController();
  final _description = TextEditingController();
  bool _loading = true;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _fetch() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final w = await ref.read(workspaceApiProvider).fetchWorkspace(widget.workspaceId);
      _name.text = '${w['name'] ?? ''}';
      _description.text = '${w['description'] ?? ''}';
    } on ApiException {
      _error = 'Could not load workspace details.'.tr;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final name = _name.text;
    final description = _description.text;
    try {
      final message = await ref
          .read(workspaceApiProvider)
          .updateWorkspace(widget.workspaceId, name: name, description: description);
      // Push the rename into the switcher and header straight away, from the
      // values just sent (the response has been seen without a workspace).
      ref.read(workspacesProvider.notifier).updateWorkspace(widget.workspaceId, name: name);
      if (mounted) showToast(context, message ?? 'Workspace updated successfully'.tr);
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _leave() async {
    final api = ref.read(workspaceApiProvider);
    final workspaces = ref.read(workspacesProvider.notifier);
    final router = GoRouter.maybeOf(context);
    await showConfirmDialog(
      context,
      title: 'Leave this workspace?'.tr,
      message: "You'll lose access to all apps, projects, and data associated with this workspace immediately.".tr,
      confirmLabel: 'Leave Workspace'.tr,
      onConfirm: () async {
        try {
          final message = await api.deleteWorkspace(widget.workspaceId);
          if (mounted) showToast(context, message ?? 'Workspace deleted successfully'.tr);
          // Drop it from the switcher; if it was the active one, move to the
          // primary workspace here and on the backend.
          final movedTo = workspaces.removeWorkspace(widget.workspaceId);
          if (movedTo != null) {
            try {
              await workspaces.switchTo(movedTo);
            } on ApiException {
              // The web ignores a failed switch here too.
            }
          }
          // The web hard-reloads to "/" so every page drops the left
          // workspace's data; here the scoped providers follow the switch.
          Future.delayed(workspaceSwitchDelay, () => router?.go('/'));
        } on ApiException catch (e) {
          if (mounted) showToast(context, e.message, error: true);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return WsLoading('Loading workspace...'.tr);
    final t = WsTone(context);
    final label = twText(14, weight: FontWeight.w600, color: t.strong);
    final input = twText(16, color: t.strong);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_error != null) ...[
        WsErrorBanner(message: _error!, onRetry: _fetch),
        const SizedBox(height: 24),
      ],
      WsCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Workspace name'.tr, style: label),
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('workspace-name'),
            controller: _name,
            style: input,
            decoration: wsInputDecoration(context),
          ),
          const SizedBox(height: 24),
          Text('Workspace description'.tr, style: label),
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('workspace-description'),
            controller: _description,
            style: input,
            minLines: 4,
            maxLines: 8,
            decoration: wsInputDecoration(context, hint: 'Describe your workspace...'.tr),
          ),
          const SizedBox(height: 24),
          WsPrimaryButton(label: 'Save Changes'.tr, busy: _saving, onTap: _save),
        ]),
      ),
      const SizedBox(height: 24),
      WsCard(
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Leave workspace'.tr, style: twText(16, weight: FontWeight.w600, color: t.strong)),
              const SizedBox(height: 4),
              Text('If you leave this workspace, you will lose access to all associated apps.'.tr,
                  style: twText(14, color: t.muted)),
            ]),
          ),
          const SizedBox(width: 16),
          TwButton(
            onTap: _leave,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            border: Tw.red200,
            hoverColor: t.dark ? Tw.red900.withValues(alpha: .1) : Tw.red50,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(LucideIcons.house, size: 16, color: Tw.red500),
              const SizedBox(width: 8),
              Text('Leave Workspace'.tr, style: twText(14, weight: FontWeight.w500, color: Tw.red500)),
            ]),
          ),
        ]),
      ),
    ]);
  }
}
