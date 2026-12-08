import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/config/app_config.dart';
import '../../core/i18n/i18n.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/form_widgets.dart';
import '../../core/widgets/hoverable.dart';
import '../../core/widgets/popover.dart';
import '../auth/auth_controller.dart';
import '../projects/widgets/react_project_card.dart'
    show SpinIcon, Tw, TwButton, TwSelect, WoxeloDialogBusy, showConfirmDialog, showWoxeloDialog, twText;
import '../shell/data/shell_data.dart';
import 'workspace_api.dart';
import 'workspace_widgets.dart';

/// The page's invites, shared with the Manage Invite Links modal so it sees
/// refetches and deletions while open (the web passes `links`/`loading` down).
class _InvitesModel extends ChangeNotifier {
  List<WorkspaceInvite> list = const [];
  bool loading = true;

  List<WorkspaceInvite> get emailInvites => list.where((i) => i.isEmailInvite).toList();
  List<WorkspaceInvite> get linkInvites => list.where((i) => i.isLink).toList();

  void set(List<WorkspaceInvite> value) {
    list = value;
    notifyListeners();
  }

  void setLoading(bool value) {
    loading = value;
    notifyListeners();
  }

  void remove(Object? id) => set(list.where((i) => '${i.id}' != '$id').toList());
}

/// The roles the server sends, as shown (translated where drawn).
// ignore: unused_element
const _roleNames = [/*tr*/ 'Owner', /*tr*/ 'Admin', /*tr*/ 'Member'];

String _roleLabel(String role) => capitalizeWords(role).tr;

/// MembersTab: stats, searchable members table with role changes and
/// removal, pending email invites, and the invite / invite-link modals.
class MembersTab extends ConsumerStatefulWidget {
  const MembersTab({super.key, required this.workspaceId});

  final String workspaceId;

  @override
  ConsumerState<MembersTab> createState() => _MembersTabState();
}

class _MembersTabState extends ConsumerState<MembersTab> {
  final _query = TextEditingController();
  final _invites = _InvitesModel();
  List<WorkspaceMember> _members = const [];
  bool _loading = true;
  String? _error;
  Object? _cancelingInviteId;
  Object? _updatingRoleId;

  WorkspaceApi get _api => ref.read(workspaceApiProvider);

  @override
  void initState() {
    super.initState();
    _query.addListener(() => setState(() {}));
    _invites.addListener(_onInvites);
    _fetchMembers();
    _fetchInvites();
  }

  void _onInvites() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _query.dispose();
    _invites.removeListener(_onInvites);
    _invites.dispose();
    super.dispose();
  }

  /// The workspace's name, for the invite modals.
  String? get _workspaceName {
    final list = ref.watch(workspacesProvider).value?.list ?? const <Workspace>[];
    return list.where((w) => '${w.id}' == widget.workspaceId).firstOrNull?.name;
  }

  Future<void> _fetchMembers() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      _members = await _api.fetchMembers(widget.workspaceId);
    } on ApiException {
      _error = 'Could not load members.'.tr;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _fetchInvites() async {
    _invites.setLoading(true);
    try {
      _invites.set(await _api.fetchInvites(widget.workspaceId));
    } on ApiException {
      // The web only logs it: the pending list just stays hidden.
    } finally {
      if (mounted) _invites.setLoading(false);
    }
  }

  void _toast(String message, {bool error = false}) {
    if (mounted) showToast(context, message, error: error);
  }

  Future<void> _changeRole(WorkspaceMember member, String role) async {
    if (role == member.role) return;
    final previous = _members;
    setState(() {
      _updatingRoleId = member.id;
      _members = [for (final m in _members) m.id == member.id ? m.copyWith(role: role) : m];
    });
    try {
      final message = await _api.updateMemberRole(widget.workspaceId, member.id, role);
      _toast(message ?? "{name}'s role updated to {role}".trf({'name': member.name, 'role': role}));
    } on ApiException catch (e) {
      if (mounted) setState(() => _members = previous);
      _toast(e.message, error: true);
    } finally {
      if (mounted) setState(() => _updatingRoleId = null);
    }
  }

  Future<void> _remove(WorkspaceMember member) async {
    await showConfirmDialog(
      context,
      title: 'Remove this member?'.tr,
      message: '{name} will lose access to this workspace immediately.'.trf({'name': member.name}),
      confirmLabel: 'Remove Member'.tr,
      onConfirm: () async {
        final me = ref.read(authControllerProvider).value?.email ?? '';
        final isSelf = me.isNotEmpty && member.email.isNotEmpty && me.toLowerCase() == member.email.toLowerCase();
        if (isSelf && member.isOwner) {
          _toast("Owner can't remove themselves.".tr, error: true);
          return;
        }
        try {
          final message = await _api.removeMember(widget.workspaceId, member.id);
          if (mounted) setState(() => _members = _members.where((m) => m.id != member.id).toList());
          _toast(message ?? '{name} removed from workspace'.trf({'name': member.name}));
        } on ApiException catch (e) {
          _toast(e.message, error: true);
        }
      },
    );
  }

  Future<void> _cancelInvite(WorkspaceInvite invite) async {
    setState(() => _cancelingInviteId = invite.id);
    try {
      final message = await _api.deleteInvite(widget.workspaceId, invite.id);
      _invites.remove(invite.id);
      _toast(message ?? 'Invite canceled'.tr);
    } on ApiException catch (e) {
      _toast(e.message, error: true);
    } finally {
      if (mounted) setState(() => _cancelingInviteId = null);
    }
  }

  // ── Modals ─────────────────────────────────────────────────────────────────

  Future<void> _openInviteEmail() async {
    final next = await showWoxeloDialog<String>(
      context,
      builder: (_) => _InviteEmailDialog(
        api: _api,
        workspaceId: widget.workspaceId,
        workspaceName: _workspaceName,
        onInvited: _fetchInvites,
      ),
    );
    if (next == 'link' && mounted) await _openCreateLink();
  }

  Future<void> _openCreateLink() async {
    final created = await showWoxeloDialog<bool>(
      context,
      builder: (_) => _CreateInviteLinkDialog(api: _api, workspaceId: widget.workspaceId, workspaceName: _workspaceName),
    );
    if (created == true && mounted) {
      unawaited(_fetchInvites());
      await _openManageLinks();
    }
  }

  Future<void> _openManageLinks() async {
    final next = await showWoxeloDialog<String>(
      context,
      builder: (_) => _ManageInviteLinksDialog(api: _api, workspaceId: widget.workspaceId, invites: _invites),
    );
    if (next == 'create' && mounted) await _openCreateLink();
  }

  @override
  Widget build(BuildContext context) {
    // Keeps the workspace list loaded for the modals' workspace name.
    ref.watch(workspacesProvider);
    final t = WsTone(context);
    final q = _query.text.toLowerCase();
    final filtered =
        _members.where((m) => '${m.name} ${m.email} ${m.role}'.toLowerCase().contains(q)).toList();
    final admins = _members.where((m) => m.role.toLowerCase() == 'admin').length;
    final owners = _members.where((m) => m.isOwner).length;
    final emailInvites = _invites.emailInvites;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
          child: Text('View and manage members and roles for this workspace.'.tr, style: twText(14, color: t.muted)),
        ),
        const SizedBox(width: 8),
        _Menu(
          anchor: (toggle) => WsIconButton(icon: LucideIcons.ellipsisVertical, tooltip: 'More'.tr, onTap: toggle),
          items: [(LucideIcons.link2, 'Manage Invite Links'.tr, _openManageLinks)],
        ),
        const SizedBox(width: 8),
        _Menu(
          anchor: (toggle) => TwButton(
            onTap: toggle,
            color: Tw.primary600,
            hoverColor: Tw.primary700,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text('Invite Members'.tr, style: twText(14, weight: FontWeight.w500, color: Tw.white)),
              const SizedBox(width: 6),
              const Icon(LucideIcons.chevronDown, size: 16, color: Tw.white),
            ]),
          ),
          items: [
            (LucideIcons.mail, 'Invite by email'.tr, _openInviteEmail),
            (LucideIcons.link2, 'Create Invite Link'.tr, _openCreateLink),
          ],
        ),
      ]),
      const SizedBox(height: 24),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: WsStatCard(
            icon: LucideIcons.users,
            label: 'Workspace members'.tr,
            value: '${_members.length}',
            sub: '{owners} Owner · {admins} Admin · {members} Members'
                .trf({'owners': owners, 'admins': admins, 'members': _members.length - owners - admins}),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(child: WsStatCard(label: 'Credits Usage'.tr, value: '0', sub: 'Unlimited'.tr)),
        const SizedBox(width: 16),
        Expanded(
          child: WsStatCard(
              icon: LucideIcons.trophy,
              label: 'Top builders'.tr,
              value: '—',
              sub: 'No activity in the last 30 days'.tr),
        ),
      ]),
      const SizedBox(height: 24),
      Row(children: [
        Expanded(
          child: TextField(
            key: const ValueKey('member-search'),
            controller: _query,
            style: twText(14, color: t.strong),
            decoration: wsInputDecoration(context, hint: 'Search by name, email, or role...'.tr, dense: true).copyWith(
              prefixIcon: Icon(LucideIcons.search, size: 16, color: Tw.gray400),
              prefixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 20),
            ),
          ),
        ),
        const SizedBox(width: 12),
        // Export and filter have no handler on the web either.
        WsIconButton(icon: LucideIcons.download, tooltip: 'Download'.tr),
        const SizedBox(width: 12),
        TwButton(
          onTap: () {},
          border: t.border,
          hoverColor: t.hover,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(LucideIcons.funnel, size: 16, color: t.strong),
            const SizedBox(width: 6),
            Text('Filter by'.tr, style: twText(14, weight: FontWeight.w500, color: t.strong)),
          ]),
        ),
      ]),
      if (_error != null) ...[
        const SizedBox(height: 24),
        WsErrorBanner(message: _error!, onRetry: _fetchMembers),
      ],
      const SizedBox(height: 24),
      if (_loading)
        WsLoading('Loading members...'.tr)
      else
        _MembersTable(
          members: filtered,
          updatingRoleId: _updatingRoleId,
          onRole: _changeRole,
          onRemove: _remove,
        ),
      if (!_invites.loading && emailInvites.isNotEmpty) ...[
        const SizedBox(height: 24),
        _PendingInvites(invites: emailInvites, cancelingId: _cancelingInviteId, onCancel: _cancelInvite),
      ],
    ]);
  }
}

/// A trigger that opens a `w-56` dropdown of actions under its right edge.
class _Menu extends StatelessWidget {
  const _Menu({required this.anchor, required this.items});

  final Widget Function(VoidCallback toggle) anchor;
  final List<(IconData, String, VoidCallback)> items;

  @override
  Widget build(BuildContext context) {
    final t = WsTone(context);
    return Popover(
      targetAnchor: Alignment.bottomRight,
      followerAnchor: Alignment.topRight,
      anchor: (context, toggle, _) => anchor(toggle),
      panel: (context, close) => PopoverCard(
        width: 224,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (icon, label, action) in items)
            TwButton(
              onTap: () {
                close();
                action();
              },
              radius: 0,
              hoverColor: t.hover,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(children: [
                Icon(icon, size: 16, color: Tw.gray400),
                const SizedBox(width: 10),
                Expanded(child: Text(label, style: twText(14, color: t.strong))),
              ]),
            ),
        ]),
      ),
    );
  }
}

// ── Tables ───────────────────────────────────────────────────────────────────

const _columnFlex = [30, 16, 13, 9, 9, 14, 9];

class _MembersTable extends StatelessWidget {
  const _MembersTable({
    required this.members,
    required this.updatingRoleId,
    required this.onRole,
    required this.onRemove,
  });

  final List<WorkspaceMember> members;
  final Object? updatingRoleId;
  final void Function(WorkspaceMember, String) onRole;
  final ValueChanged<WorkspaceMember> onRemove;

  @override
  Widget build(BuildContext context) {
    final t = WsTone(context);
    final head = twText(12, weight: FontWeight.w600, color: t.faint).copyWith(letterSpacing: .3);
    final headers = [
      'People ({count})'.trf({'count': members.length}),
      'Role'.tr,
      'Credits Used'.tr,
      'Apps'.tr,
      'Agents'.tr,
      'Last Active'.tr,
      'Actions'.tr,
    ];

    Widget cell(int i, Widget child, {bool end = false}) => Expanded(
          flex: _columnFlex[i],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Align(alignment: end ? Alignment.centerRight : Alignment.centerLeft, child: child),
          ),
        );

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: t.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.border))),
          child: Row(children: [
            for (final (i, h) in headers.indexed) cell(i, Text(h.toUpperCase(), style: head), end: i == 6),
          ]),
        ),
        for (final (i, m) in members.indexed)
          Container(
            key: ValueKey('member-${m.id}'),
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              border: i == members.length - 1 ? null : Border(bottom: BorderSide(color: t.rowBorder)),
            ),
            child: Row(children: [
              cell(
                0,
                Row(children: [
                  Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: t.dark ? Tw.primary600.withValues(alpha: .3) : Tw.primary100,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(m.name.isEmpty ? '' : m.name[0],
                        style: twText(14,
                            weight: FontWeight.w600, color: t.dark ? Tw.primary400 : const Color(0xFF1D4ED8))),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(m.name, style: twText(14, weight: FontWeight.w500, color: t.strong)),
                      if (m.email.isNotEmpty) Text(m.email, style: twText(12, color: t.faint)),
                    ]),
                  ),
                ]),
              ),
              cell(
                1,
                m.isOwner
                    ? Text(_roleLabel(m.role), style: twText(14, color: t.strong))
                    : SizedBox(
                        key: ValueKey('role-${m.id}'),
                        width: 120,
                        child: TwSelect(
                          value: m.role.toLowerCase(),
                          options: const ['member', 'admin'],
                          labelOf: _roleLabel,
                          enabled: updatingRoleId != m.id,
                          onChanged: (role) => onRole(m, role),
                        ),
                      ),
              ),
              cell(2, Text('${m.credits ?? 0}', style: twText(14, color: t.strong))),
              cell(3, Text('${m.apps ?? '—'}', style: twText(14, color: Tw.gray400))),
              cell(4, Text('${m.agents ?? '—'}', style: twText(14, color: Tw.gray400))),
              cell(5, Text('${m.lastActive ?? '—'}', style: twText(14, color: Tw.gray400))),
              cell(
                6,
                m.isOwner
                    ? const SizedBox.shrink()
                    : _RowIconButton(
                        tooltip: 'Remove member'.tr,
                        icon: LucideIcons.userMinus,
                        onTap: () => onRemove(m),
                      ),
                end: true,
              ),
            ]),
          ),
        if (members.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
            child: Text('No members match your search.'.tr,
                textAlign: TextAlign.center, style: twText(14, color: t.faint)),
          ),
      ]),
    );
  }
}

/// `p-1.5 rounded-md hover:bg-red-50` red icon button, with a spinner while busy.
class _RowIconButton extends StatelessWidget {
  const _RowIconButton({required this.tooltip, required this.icon, required this.onTap, this.busy = false});

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: busy ? null : onTap,
      tooltip: tooltip,
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: hover ? (dark ? Tw.red900.withValues(alpha: .1) : Tw.red50) : null,
          borderRadius: BorderRadius.circular(6),
        ),
        child: busy ? const SpinIcon(size: 16, color: Tw.red500) : Icon(icon, size: 16, color: Tw.red500),
      ),
    );
  }
}

/// `toLocaleDateString()` in en-US.
String _date(DateTime? d) => d == null ? '—' : DateFormat('M/d/yyyy').format(d.toLocal());

class _PendingInvites extends StatelessWidget {
  const _PendingInvites({required this.invites, required this.cancelingId, required this.onCancel});

  final List<WorkspaceInvite> invites;
  final Object? cancelingId;
  final ValueChanged<WorkspaceInvite> onCancel;

  @override
  Widget build(BuildContext context) {
    final t = WsTone(context);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: t.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.border))),
          child: Text('Pending Invites ({count})'.trf({'count': invites.length}),
              style: twText(14, weight: FontWeight.w600, color: t.strong)),
        ),
        for (final (i, invite) in invites.indexed)
          Container(
            key: ValueKey('invite-${invite.id}'),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              border: i == invites.length - 1 ? null : Border(bottom: BorderSide(color: t.rowBorder)),
            ),
            child: Row(children: [
              Expanded(
                flex: 4,
                child: Row(children: [
                  const Icon(LucideIcons.mail, size: 16, color: Tw.gray400),
                  const SizedBox(width: 8),
                  Expanded(child: Text(invite.email, style: twText(14, color: t.strong))),
                ]),
              ),
              Expanded(flex: 2, child: Text(_roleLabel(invite.role), style: twText(14, color: t.muted))),
              Expanded(
                flex: 2,
                child: Row(children: [
                  const Icon(LucideIcons.clock, size: 14, color: Tw.gray400),
                  const SizedBox(width: 6),
                  Expanded(child: Text(_date(invite.createdAt), style: twText(14, color: Tw.gray400))),
                ]),
              ),
              _RowIconButton(
                tooltip: 'Cancel invite'.tr,
                icon: LucideIcons.trash2,
                busy: '$cancelingId' == '${invite.id}' && cancelingId != null,
                onTap: () => onCancel(invite),
              ),
            ]),
          ),
      ]),
    );
  }
}

// ── Modals ───────────────────────────────────────────────────────────────────

/// Marks the surrounding dialog busy so the backdrop and Esc can't close it.
void _setBusy(BuildContext context, bool busy) => WoxeloDialogBusy.of(context)?.value = busy;

/// InviteEmailModal. Pops 'link' when "Invite via link" is chosen.
class _InviteEmailDialog extends StatefulWidget {
  const _InviteEmailDialog({
    required this.api,
    required this.workspaceId,
    required this.workspaceName,
    required this.onInvited,
  });

  final WorkspaceApi api;
  final String workspaceId;
  final String? workspaceName;
  final VoidCallback onInvited;

  @override
  State<_InviteEmailDialog> createState() => _InviteEmailDialogState();
}

class _InviteEmailDialogState extends State<_InviteEmailDialog> {
  final _email = TextEditingController();
  String _role = 'Member';
  bool _loading = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  void _close() {
    if (!_loading) Navigator.of(context).pop();
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    // `required` + `type="email"` + the handler's own empty check.
    if (email.isEmpty) {
      showToast(context, 'Enter an email address.'.tr, error: true);
      return;
    }
    if (!RegExp(r'^[^\s@]+@[^\s@]+$').hasMatch(email)) {
      showToast(context, 'Enter a valid email address.'.tr, error: true);
      return;
    }
    setState(() => _loading = true);
    _setBusy(context, true);
    try {
      final message = await widget.api.inviteByEmail(widget.workspaceId, email: email, role: _role);
      widget.onInvited();
      if (!mounted) return;
      showToast(context, message ?? 'Invite sent to {email}'.trf({'email': email}));
      _setBusy(context, false);
      Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (!mounted) return;
      showToast(context, e.message, error: true);
      _setBusy(context, false);
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = WsTone(context);
    return Transform.translate(
      offset: const Offset(0, -30),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 768),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: t.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: t.border),
          boxShadow: Tw.shadowXl,
        ),
        child: Stack(children: [
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // Left panel: hidden below md, as on the web.
              if (MediaQuery.sizeOf(context).width >= 768) const Expanded(child: _InvitePhotoPanel()),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(40),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Invite people to your workspace'.tr,
                          style: twText(24, lineHeight: 33, weight: FontWeight.w700, color: t.strong)),
                      const SizedBox(height: 4),
                      if (widget.workspaceName != null) ...[
                        Text(widget.workspaceName!, style: twText(14, color: t.muted)),
                        const SizedBox(height: 24),
                      ] else
                        const SizedBox(height: 20),
                      TwButton(
                        onTap: () => Navigator.of(context).pop('link'),
                        border: t.border,
                        hoverColor: t.hover,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        child: Row(children: [
                          const Icon(LucideIcons.link2, size: 16, color: Tw.gray400),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text('Invite via link'.tr,
                                style: twText(14, weight: FontWeight.w500, color: t.strong)),
                          ),
                        ]),
                      ),
                      const SizedBox(height: 24),
                      Row(children: [
                        Expanded(
                          child: Text('Email address'.tr, style: twText(14, weight: FontWeight.w600, color: t.strong)),
                        ),
                        SizedBox(
                          key: const ValueKey('invite-email-role'),
                          width: 110,
                          child: TwSelect(
                            value: _role,
                            options: const ['Member', 'Admin'],
                            labelOf: _roleLabel,
                            onChanged: (r) => setState(() => _role = r),
                          ),
                        ),
                      ]),
                      const SizedBox(height: 8),
                      TextField(
                        key: const ValueKey('invite-email'),
                        controller: _email,
                        autofocus: true,
                        keyboardType: TextInputType.emailAddress,
                        onSubmitted: (_) => _loading ? null : _submit(),
                        style: twText(16, color: t.strong),
                        decoration: wsInputDecoration(context, hint: 'teammate@company.com'),
                      ),
                      const SizedBox(height: 24),
                      Wrap(spacing: 12, runSpacing: 8, children: [
                        WsPrimaryButton(
                            label: 'Send invitation'.tr, busy: _loading, weight: FontWeight.w600, onTap: _submit),
                        TwButton(
                          onTap: _loading ? null : _close,
                          hoverColor: t.dark ? Tw.darkBorder : Tw.gray100,
                          disabledOpacity: .6,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          child: Text('Maybe later'.tr,
                              style: twText(14,
                                  weight: FontWeight.w500, color: t.dark ? Tw.gray300 : Tw.gray600)),
                        ),
                      ]),
                    ],
                  ),
                ),
              ),
            ]),
          ),
          Positioned(top: 16, right: 16, child: WsCloseButton(circle: true, onTap: _loading ? null : _close)),
        ]),
      ),
    );
  }
}

/// The modal's left half: a team photo with three floating name chips.
class _InvitePhotoPanel extends StatelessWidget {
  const _InvitePhotoPanel();

  static const _photo =
      'https://images.pexels.com/photos/29267512/pexels-photo-29267512.jpeg?auto=compress&cs=tinysrgb&w=800';

  @override
  Widget build(BuildContext context) {
    Widget fallback(BuildContext _, Object _, StackTrace? _) =>
        const DecoratedBox(decoration: BoxDecoration(color: Tw.gray300));
    Widget chip(String url, String name, Color color, {bool reverse = false}) {
      final avatar = Container(
        width: 56,
        height: 56,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Tw.white, width: 3),
          boxShadow: Tw.shadowLg,
        ),
        child: Image.network(url, fit: BoxFit.cover, errorBuilder: fallback),
      );
      final label = Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6), boxShadow: Tw.shadowMd),
        child: Text(name, style: twText(12, weight: FontWeight.w600, color: Tw.white)),
      );
      final children = [avatar, const SizedBox(width: 8), label];
      return Row(mainAxisSize: MainAxisSize.min, children: reverse ? children.reversed.toList() : children);
    }

    return Stack(fit: StackFit.expand, children: [
      Image.network(_photo, fit: BoxFit.cover, errorBuilder: fallback, semanticLabel: 'Team working together'.tr),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [Color(0x66000000), Color(0x00000000), Color(0x00000000)],
          ),
        ),
      ),
      Positioned(
        top: 40,
        left: 32,
        child: chip('https://images.pexels.com/photos/30767572/pexels-photo-30767572.jpeg?auto=compress&cs=tinysrgb&w=200',
            'Ahmed', Tw.primary600),
      ),
      Positioned(
        right: 32,
        top: 0,
        bottom: 0,
        child: Center(
          child: chip(
              'https://images.pexels.com/photos/30004322/pexels-photo-30004322.jpeg?auto=compress&cs=tinysrgb&w=200',
              'Dewi',
              Tw.emerald500,
              reverse: true),
        ),
      ),
      Positioned(
        bottom: 40,
        left: 48,
        child: chip('https://images.pexels.com/photos/29852895/pexels-photo-29852895.jpeg?auto=compress&cs=tinysrgb&w=200',
            'Malia', Tw.amber500),
      ),
    ]);
  }
}

/// MAX_USES_OPTIONS.
const _maxUsesOptions = ['1', '5', '10', '25', '50', /*tr*/ 'Unlimited'];

/// CreateInviteLinkModal. Pops true once a link is created.
class _CreateInviteLinkDialog extends StatefulWidget {
  const _CreateInviteLinkDialog({required this.api, required this.workspaceId, required this.workspaceName});

  final WorkspaceApi api;
  final String workspaceId;
  final String? workspaceName;

  @override
  State<_CreateInviteLinkDialog> createState() => _CreateInviteLinkDialogState();
}

class _CreateInviteLinkDialogState extends State<_CreateInviteLinkDialog> {
  String _role = 'Member';
  String _maxUses = '10';
  bool _loading = false;

  Future<void> _create() async {
    setState(() => _loading = true);
    _setBusy(context, true);
    try {
      final result = await widget.api.createInviteLink(widget.workspaceId,
          role: _role, maxUses: _maxUses == 'Unlimited' ? null : int.parse(_maxUses));
      if (!mounted) return;
      showToast(context, result.message ?? 'Invite link created'.tr);
      _setBusy(context, false);
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      showToast(context, e.message, error: true);
      _setBusy(context, false);
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = WsTone(context);
    final label = twText(14, weight: FontWeight.w600, color: t.strong);
    return Transform.translate(
      offset: const Offset(0, -30),
      child: Container(
        width: 448,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: t.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: t.border),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('Create invite link'.tr, style: twText(20, weight: FontWeight.w600, color: t.strong))),
            WsCloseButton(onTap: _loading ? null : () => Navigator.of(context).pop()),
          ]),
          const SizedBox(height: 20),
          if (widget.workspaceName != null) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: t.dark ? Tw.darkBorder : Tw.gray100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(widget.workspaceName!,
                    style: twText(14, color: t.dark ? Tw.gray300 : Tw.gray700)),
              ),
            ),
            const SizedBox(height: 20),
          ],
          Text('Role'.tr, style: label),
          const SizedBox(height: 8),
          KeyedSubtree(
            key: const ValueKey('link-role'),
            child: TwSelect(
              value: _role,
              options: const ['Member', 'Admin'],
              labelOf: _roleLabel,
              enabled: !_loading,
              onChanged: (r) => setState(() => _role = r),
            ),
          ),
          const SizedBox(height: 20),
          Text('Maximum uses'.tr, style: label),
          const SizedBox(height: 8),
          KeyedSubtree(
            key: const ValueKey('link-max-uses'),
            child: TwSelect(
              value: _maxUses,
              options: _maxUsesOptions,
              labelOf: (o) => o == 'Unlimited' ? o.tr : '{count} uses'.trf({'count': o}),
              enabled: !_loading,
              onChanged: (o) => setState(() => _maxUses = o),
            ),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: t.dark ? Tw.amber900.withValues(alpha: .1) : Tw.amber50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: t.dark ? Tw.amber900.withValues(alpha: .3) : Tw.amber200),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(LucideIcons.triangleAlert, size: 16, color: t.dark ? Tw.amber400 : Tw.amber700),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Anyone with this link can join your workspace and access its data. Only share it with people you trust.'.tr,
                  style: twText(14, color: t.dark ? Tw.amber400 : Tw.amber700),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 24),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            TwButton(
              onTap: _loading ? null : () => Navigator.of(context).pop(),
              hoverColor: t.dark ? Tw.darkBorder : Tw.gray100,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Text('Cancel'.tr,
                  style: twText(14, weight: FontWeight.w500, color: t.dark ? Tw.gray300 : Tw.gray700)),
            ),
            const SizedBox(width: 8),
            WsPrimaryButton(label: 'Create'.tr, busy: _loading, onTap: _create),
          ]),
        ]),
      ),
    );
  }
}

/// ManageInviteLinksModal: copy or remove each link. Pops 'create' for
/// "Create Invite Link".
class _ManageInviteLinksDialog extends StatefulWidget {
  const _ManageInviteLinksDialog({required this.api, required this.workspaceId, required this.invites});

  final WorkspaceApi api;
  final String workspaceId;
  final _InvitesModel invites;

  @override
  State<_ManageInviteLinksDialog> createState() => _ManageInviteLinksDialogState();
}

class _ManageInviteLinksDialogState extends State<_ManageInviteLinksDialog> {
  Object? _deletingId;
  Object? _copiedId;
  Timer? _copiedTimer;

  @override
  void dispose() {
    _copiedTimer?.cancel();
    super.dispose();
  }

  /// `invite.url || origin + /invite/{token}`; the desktop app has no origin,
  /// so links point at the web app, where the invite page lives.
  String _linkUrl(WorkspaceInvite invite) => invite.url ?? '${AppConfig.webAppUrl}/invite/${invite.token}';

  Future<void> _copy(WorkspaceInvite invite) async {
    try {
      await Clipboard.setData(ClipboardData(text: _linkUrl(invite)));
      if (!mounted) return;
      setState(() => _copiedId = invite.id);
      _copiedTimer?.cancel();
      _copiedTimer = Timer(const Duration(milliseconds: 1500), () {
        if (mounted) setState(() => _copiedId = null);
      });
    } catch (_) {
      if (mounted) showToast(context, 'Could not copy link.'.tr, error: true);
    }
  }

  Future<void> _delete(WorkspaceInvite invite) async {
    setState(() => _deletingId = invite.id);
    try {
      final message = await widget.api.deleteInvite(widget.workspaceId, invite.id);
      widget.invites.remove(invite.id);
      if (mounted) showToast(context, message ?? 'Invite link removed'.tr);
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _deletingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = WsTone(context);
    return Transform.translate(
      offset: const Offset(0, -30),
      child: Container(
        width: 512,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: t.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: t.border),
        ),
        child: ListenableBuilder(
          listenable: widget.invites,
          builder: (context, _) {
            final links = widget.invites.linkInvites;
            return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text('Invite links'.tr, style: twText(24, weight: FontWeight.w700, color: t.strong))),
                WsCloseButton(onTap: () => Navigator.of(context).pop()),
              ]),
              const SizedBox(height: 4),
              Text('Create and manage invite links for this workspace.'.tr, style: twText(14, color: t.muted)),
              const SizedBox(height: 20),
              if (widget.invites.loading)
                WsLoading('Loading invite links...'.tr, vertical: 40)
              else if (links.isEmpty)
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 16),
                  decoration: BoxDecoration(
                    color: t.dark ? Tw.darkBg : Tw.gray50,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: t.card,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: t.border),
                      ),
                      child: const Icon(LucideIcons.link2, size: 24, color: Tw.gray400),
                    ),
                    const SizedBox(height: 16),
                    Text('No invite links yet'.tr, style: twText(16, weight: FontWeight.w600, color: t.strong)),
                    const SizedBox(height: 4),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 320),
                      child: Text('Create an invite link to easily share access to this workspace.'.tr,
                          textAlign: TextAlign.center, style: twText(14, color: t.muted)),
                    ),
                    const SizedBox(height: 20),
                  ]),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(bottom: 20),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 288),
                    child: SingleChildScrollView(
                      child: Column(children: [
                        for (final (i, invite) in links.indexed) ...[
                          if (i > 0) const SizedBox(height: 8),
                          _linkRow(t, invite),
                        ],
                      ]),
                    ),
                  ),
                ),
              WsPrimaryButton(
                label: 'Create Invite Link'.tr,
                icon: LucideIcons.link2,
                expand: true,
                weight: FontWeight.w600,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                onTap: () => Navigator.of(context).pop('create'),
              ),
            ]);
          },
        ),
      ),
    );
  }

  Widget _linkRow(WsTone t, WorkspaceInvite invite) {
    final copied = _copiedId != null && '$_copiedId' == '${invite.id}';
    final deleting = _deletingId != null && '$_deletingId' == '${invite.id}';
    return Container(
      key: ValueKey('link-${invite.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: t.border)),
      child: Row(children: [
        const Icon(LucideIcons.link2, size: 16, color: Tw.gray400),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_linkUrl(invite),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: twText(14, color: t.strong)),
            Text(
                capitalizeWords('{role} · {used}/{max} uses'
                    .trf({'role': _roleLabel(invite.role), 'used': invite.usesCount ?? 0, 'max': invite.maxUses ?? '∞'})),
                style: twText(12, color: t.faint)),
          ]),
        ),
        const SizedBox(width: 12),
        Hoverable(
          onTap: () => _copy(invite),
          tooltip: copied ? 'Copied'.tr : 'Copy link'.tr,
          builder: (hover) => Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: hover ? t.hover : null, borderRadius: BorderRadius.circular(6)),
            child: copied
                ? const Icon(LucideIcons.circleCheck, size: 16, color: Color(0xFF22C55E))
                : const Icon(LucideIcons.copy, size: 16, color: Tw.gray500),
          ),
        ),
        Hoverable(
          onTap: deleting ? null : () => _delete(invite),
          tooltip: 'Remove invite link'.tr,
          builder: (hover) => Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: hover ? (t.dark ? Tw.red900.withValues(alpha: .1) : Tw.red50) : null,
              borderRadius: BorderRadius.circular(6),
            ),
            child: deleting
                ? const SpinIcon(size: 16, color: Tw.red500)
                : const Icon(LucideIcons.trash2, size: 16, color: Tw.red500),
          ),
        ),
      ]),
    );
  }
}
