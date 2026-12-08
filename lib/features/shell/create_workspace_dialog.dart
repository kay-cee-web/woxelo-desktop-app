import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/form_widgets.dart' show showToast;
import '../auth/auth_controller.dart';
import '../projects/widgets/react_project_card.dart'
    show SpinIcon, Tw, TwButton, WoxeloDialogBusy, showWoxeloDialog, twInputDecoration, twText;
import 'data/shell_data.dart';

const _photo = 'https://assets.woxelo.com/images/136/woxelo-file-1785327561-6a69efc9bf365.webp';

bool _open = false;

/// CreateWorkspaceModal.jsx. With [dismissible] false (the person has no
/// workspace at all) nothing closes it but creating one.
Future<void> showCreateWorkspaceDialog(BuildContext context, {bool dismissible = true}) async {
  if (_open) return;
  _open = true;
  try {
    final name = await showWoxeloDialog<String>(
      context,
      builder: (_) => CreateWorkspaceDialog(dismissible: dismissible),
    );
    if (name != null && context.mounted) showToast(context, '{name} created'.trf({'name': name}));
  } finally {
    _open = false;
  }
}

class CreateWorkspaceDialog extends ConsumerStatefulWidget {
  const CreateWorkspaceDialog({super.key, this.dismissible = true});

  final bool dismissible;

  @override
  ConsumerState<CreateWorkspaceDialog> createState() => _CreateWorkspaceDialogState();
}

class _CreateWorkspaceDialogState extends ConsumerState<CreateWorkspaceDialog> {
  final _name = TextEditingController();
  final _description = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.dismissible) _lock(true);
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  /// Backdrop clicks and Esc do nothing while locked.
  void _lock(bool on) {
    final busy = WoxeloDialogBusy.of(context);
    if (busy == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) busy.value = on;
    });
  }

  Future<void> _submit() async {
    if (_loading) return;
    final name = _name.text.trim();
    final description = _description.text.trim();
    if (name.isEmpty || description.isEmpty) {
      setState(() => _error = name.isEmpty ? 'Workspace name is required.'.tr : 'Workspace description is required.'.tr);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    _lock(true);
    try {
      final created = await ref.read(workspacesProvider.notifier).create(name, description);
      if (mounted) Navigator.of(context).pop(created.name);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
      _lock(!widget.dismissible);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Signed out underneath it: the sign-in page must not be stuck behind this.
    ref.listen(authControllerProvider, (_, next) {
      if (!next.isLoading && next.value == null) Navigator.of(context).pop();
    });
    final dark = context.isDark;
    final wide = MediaQuery.sizeOf(context).width >= 768;
    final label = twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900);
    final muted = dark ? Tw.gray400 : Tw.gray500;

    final form = SingleChildScrollView(
      padding: EdgeInsets.all(wide ? 40 : 32),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text('Create Workspace'.tr, style: twText(24, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
        const SizedBox(height: 4),
        Text(
          widget.dismissible
              ? 'Group your sites, campaigns, and team under one workspace.'.tr
              : 'You need at least one workspace to continue. Create one below to get started.'.tr,
          style: twText(14, color: muted),
        ),
        const SizedBox(height: 24),
        Text('Workspace name'.tr, style: label),
        const SizedBox(height: 8),
        TextField(
          controller: _name,
          autofocus: true,
          enabled: !_loading,
          onSubmitted: (_) => unawaited(_submit()),
          style: twText(16, color: dark ? Tw.white : Tw.gray900),
          decoration: twInputDecoration(context, hint: 'e.g. Acme Inc'.tr),
        ),
        const SizedBox(height: 20),
        Text('Description'.tr, style: label),
        const SizedBox(height: 8),
        TextField(
          controller: _description,
          enabled: !_loading,
          minLines: 3,
          maxLines: 5,
          style: twText(16, color: dark ? Tw.white : Tw.gray900),
          decoration: twInputDecoration(context, hint: 'Describe your workspace...'.tr),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: twText(14, color: const Color(0xFFEF4444))),
        ],
        const SizedBox(height: 24),
        TwButton(
          onTap: _loading ? null : () => unawaited(_submit()),
          disabledOpacity: .6,
          color: Tw.primary600,
          hoverColor: Tw.primary700,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (_loading) ...[const SpinIcon(size: 16, color: Tw.white), const SizedBox(width: 8)],
            Text('Create Workspace'.tr, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
          ]),
        ),
        const SizedBox(height: 12),
        Text("You'll be able to change these details later.".tr,
            textAlign: TextAlign.center, style: twText(12, color: dark ? Tw.gray500 : Tw.gray400)),
        if (widget.dismissible) ...[
          const SizedBox(height: 8),
          TwButton(
            onTap: _loading ? null : () => Navigator.of(context).pop(),
            padding: const EdgeInsets.all(8),
            alignment: Alignment.center,
            child: Text('Cancel'.tr, style: twText(14, weight: FontWeight.w500, color: muted)),
          ),
        ],
      ]),
    );

    return Material(
      color: dark ? AppColors.darkCard : Tw.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray200),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: wide ? 768 : 480, maxHeight: MediaQuery.sizeOf(context).height - 32),
        child: Stack(children: [
          // The photo takes the form's height.
          if (wide)
            Positioned(
              top: 0,
              bottom: 0,
              left: 0,
              width: 384,
              child: Semantics(
                label: 'Team collaborating in a modern workspace'.tr,
                image: true,
                child: Image.network(
                  _photo,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => ColoredBox(color: dark ? AppColors.darkPage : Tw.gray100),
                ),
              ),
            ),
          Padding(padding: EdgeInsets.only(left: wide ? 384 : 0), child: form),
          if (widget.dismissible)
            Positioned(
              top: 16,
              right: 16,
              child: TwButton(
                onTap: _loading ? null : () => Navigator.of(context).pop(),
                tooltip: 'Close'.tr,
                radius: 999,
                color: dark ? AppColors.darkPage : Tw.white,
                border: dark ? AppColors.darkBorder : Tw.gray200,
                padding: const EdgeInsets.all(6),
                child: Icon(LucideIcons.x, size: 16, color: muted),
              ),
            ),
        ]),
      ),
    );
  }
}
