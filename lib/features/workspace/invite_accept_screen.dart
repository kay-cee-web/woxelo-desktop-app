import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/form_widgets.dart';
import '../projects/widgets/react_project_card.dart' show Tw, twText;
import '../shell/data/shell_data.dart';
import 'workspace_api.dart';
import 'workspace_widgets.dart';

/// How long the "You've joined …" toast shows before moving on.
const inviteRedirectDelay = Duration(milliseconds: 1500);

/// (SidebarPages)/invite/[token]/page.jsx — route `/invite/:token`.
///
/// Checks the invite (GET /invite/{token}), shows which workspace and role it
/// is for, and accepts it (POST /invite/{token}/accept), then opens the
/// joined workspace. The web page has no decline action: leaving the page
/// is declining. Drawn as a centred card with no frame of its own, since the
/// web renders it with the sidebar, header and footer closed.
class InviteAcceptScreen extends ConsumerStatefulWidget {
  const InviteAcceptScreen({super.key, required this.token});

  /// The `[token]` route param.
  final String token;

  @override
  ConsumerState<InviteAcceptScreen> createState() => _InviteAcceptScreenState();
}

class _InviteAcceptScreenState extends ConsumerState<InviteAcceptScreen> {
  InvitePreview? _invite;
  bool _loading = true;
  String? _error;
  bool _accepting = false;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  @override
  void didUpdateWidget(covariant InviteAcceptScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.token != widget.token) _fetch();
  }

  Future<void> _fetch() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      _invite = await ref.read(workspaceApiProvider).fetchInvite(widget.token);
    } on ApiException {
      _error = 'This invite link is invalid or has expired.'.tr;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _go(String path) => GoRouter.maybeOf(context)?.go(path);

  Future<void> _accept() async {
    setState(() => _accepting = true);
    try {
      final result = await ref.read(workspaceApiProvider).acceptInvite(widget.token);
      // The switcher lists the joined workspace without a reload.
      ref.invalidate(workspacesProvider);
      if (!mounted) return;
      final name = _invite?.workspaceName;
      showToast(
          context,
          name != null
              ? "You've joined {workspace}! Redirecting...".trf({'workspace': name})
              : "You've joined the workspace! Redirecting...".tr);
      final id = result.workspaceId;
      Future.delayed(inviteRedirectDelay, () {
        if (mounted) _go(id != null && '$id'.isNotEmpty ? '/workspace/$id' : '/');
      });
    } on ApiException {
      if (!mounted) return;
      setState(() => _error = 'Could not accept this invite. It may have already been used or expired.'.tr);
      showToast(context, 'Could not accept this invite.'.tr, error: true);
    } finally {
      if (mounted) setState(() => _accepting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = WsTone(context);
    final Widget body;
    if (_loading) {
      body = WsLoading('Checking invite...'.tr);
    } else if (_error != null) {
      body = _Card(children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: t.dark ? Tw.red900.withValues(alpha: .2) : Tw.red50,
          ),
          child: const Icon(LucideIcons.triangleAlert, size: 24, color: Tw.red500),
        ),
        const SizedBox(height: 16),
        Text('Invite unavailable'.tr,
            textAlign: TextAlign.center, style: twText(16, weight: FontWeight.w600, color: t.strong)),
        const SizedBox(height: 4),
        Text(_error!, textAlign: TextAlign.center, style: twText(14, color: t.muted)),
        const SizedBox(height: 24),
        WsPrimaryButton(label: 'Go to Dashboard'.tr, onTap: () => _go('/')),
      ]);
    } else {
      body = _Card(children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: t.dark ? Tw.darkBorder : Tw.gray100,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(LucideIcons.building2, size: 24, color: t.muted),
        ),
        const SizedBox(height: 16),
        Text(
            _invite?.workspaceName != null
                ? 'Join {workspace}'.trf({'workspace': _invite!.workspaceName})
                : 'Join this workspace'.tr,
            textAlign: TextAlign.center, style: twText(18, weight: FontWeight.w600, color: t.strong)),
        const SizedBox(height: 4),
        // `capitalize` on the web, so every word starts upper-case.
        Text(
            capitalizeWords(_invite?.role != null
                ? "You've been invited as {role}.".trf({'role': _invite!.role})
                : "You've been invited as a member.".tr),
            textAlign: TextAlign.center, style: twText(14, color: t.muted)),
        const SizedBox(height: 24),
        WsPrimaryButton(
          label: 'Accept Invite'.tr,
          icon: LucideIcons.circleCheck,
          busy: _accepting,
          expand: true,
          onTap: _accept,
        ),
      ]);
    }
    return ColoredBox(
      color: t.dark ? AppColors.darkPage : AppColors.lightPage,
      child: Center(
        child: SingleChildScrollView(padding: const EdgeInsets.symmetric(horizontal: 16), child: body),
      ),
    );
  }
}

/// `w-full max-w-sm rounded-2xl border p-8 text-center`.
class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        width: 384,
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: WsTone(context).border),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: children),
      );
}
