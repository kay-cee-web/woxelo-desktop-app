import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/i18n/i18n.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/form_widgets.dart' show showToast;
import '../../../../core/widgets/hoverable.dart';
import '../../../../core/widgets/popover.dart';
import '../../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, TwButton, twText;
import 'collaborators_api.dart';
import 'collaborators_controller.dart';

/// Opens InviteCollaboratorModal. Mounted only while open, so every open
/// starts from a clean form. The backdrop does not close it (as on the web):
/// only ✕, "Maybe later" and Esc do, and none of them while sending.
Future<void> showInviteCollaboratorDialog(BuildContext context) => showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 120),
      pageBuilder: (context, _, _) => SafeArea(child: const InviteCollaboratorDialog()),
      transitionBuilder: (context, animation, _, child) => FadeTransition(opacity: animation, child: child),
    );

/// collaborators/InviteCollaboratorModal.jsx: an email address, a role and
/// "Send invitation" — the Workspace page's invite, same copy and payload:
/// POST /workspaces/{workspace}/invite/email { email, role (lowercased) }.
class InviteCollaboratorDialog extends ConsumerStatefulWidget {
  const InviteCollaboratorDialog({super.key});

  @override
  ConsumerState<InviteCollaboratorDialog> createState() => _InviteCollaboratorDialogState();
}

class _InviteCollaboratorDialogState extends ConsumerState<InviteCollaboratorDialog> {
  final _email = TextEditingController();
  String _role = defaultCollaboratorRole;

  static const _photo =
      'https://images.pexels.com/photos/29267512/pexels-photo-29267512.jpeg?auto=compress&cs=tinysrgb&w=800';

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _email.dispose();
    super.dispose();
  }

  bool get _inviting => ref.read(collaboratorsProvider).isInviting;

  // Esc closes, as everywhere else — not while sending.
  bool _onKey(KeyEvent event) {
    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape && !_inviting) {
      _close();
      return true;
    }
    return false;
  }

  void _close() {
    if (_inviting || !mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _submit() async {
    if (_inviting) return;
    // Toasts outlive the dialog: aim them at the navigator, not this route.
    final toastContext = Navigator.of(context).context;
    final invalid = validateCollaboratorEmail(_email.text);
    if (invalid.isNotEmpty) {
      showToast(toastContext, invalid, error: true);
      return;
    }
    final address = _email.text.trim();
    final result = await ref.read(collaboratorsProvider.notifier).invite(email: address, role: _role);
    if (!toastContext.mounted) return;
    if (result.success) {
      showToast(toastContext, result.message ?? 'Invite sent to {email}'.trf({'email': address}));
      if (mounted) {
        _email.clear();
        Navigator.of(context).pop();
      }
      return;
    }
    showToast(toastContext, result.error ?? 'Could not send invite.'.tr, error: true);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(collaboratorsProvider);
    final inviting = state.isInviting;
    final dark = context.isDark;
    final window = MediaQuery.sizeOf(context);
    // `md:` — the photo column and the larger padding from 768px up.
    final twoColumns = window.width >= 768;

    final form = Padding(
      padding: EdgeInsets.all(twoColumns ? 40 : 32),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Invite people to your workspace'.tr,
            style: twText(24, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900, lineHeight: 33)),
        const SizedBox(height: 4),
        if (state.workspaceName.isNotEmpty) ...[
          Text(state.workspaceName, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
          const SizedBox(height: 24),
        ],
        Row(children: [
          Expanded(
            child: Text('Email address'.tr,
                style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
          ),
          _RoleSelect(value: _role, enabled: !inviting, onChanged: (r) => setState(() => _role = r)),
        ]),
        const SizedBox(height: 8),
        TextField(
          controller: _email,
          autofocus: true,
          enabled: !inviting,
          keyboardType: TextInputType.emailAddress,
          onSubmitted: (_) => _submit(),
          style: twText(16, color: dark ? Tw.white : Tw.gray900),
          cursorColor: Tw.primary600,
          decoration: InputDecoration(
            isDense: true,
            hintText: 'teammate@company.com',
            hintStyle: twText(16, color: Tw.gray400),
            filled: true,
            fillColor: dark ? AppColors.darkPage : Tw.white,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            border: _border(dark ? AppColors.darkBorder : Tw.gray200),
            enabledBorder: _border(dark ? AppColors.darkBorder : Tw.gray200),
            disabledBorder: _border((dark ? AppColors.darkBorder : Tw.gray200).withValues(alpha: .6)),
            focusedBorder: _border(Tw.primary500, width: 2),
          ),
        ),
        const SizedBox(height: 24),
        Wrap(spacing: 12, runSpacing: 8, children: [
          TwButton(
            onTap: inviting ? null : _submit,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            color: Tw.primary600,
            hoverColor: Tw.primary700,
            disabledOpacity: .6,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (inviting) ...[
                const SpinIcon(size: 16, color: Tw.white),
                const SizedBox(width: 8),
              ],
              Text('Send invitation'.tr, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
            ]),
          ),
          TwButton(
            onTap: inviting ? null : _close,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            hoverColor: dark ? AppColors.darkBorder : Tw.gray100,
            disabledOpacity: .6,
            child: Text('Maybe later'.tr,
                style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray600)),
          ),
        ]),
      ]),
    );

    final card = Container(
      constraints: const BoxConstraints(maxWidth: 768),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark ? AppColors.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
        boxShadow: Tw.shadowXl,
      ),
      child: Stack(children: [
        LayoutBuilder(builder: (context, box) {
          if (!twoColumns) return form;
          final half = box.maxWidth / 2;
          // The photo fills its column to the form's height.
          return Stack(children: [
            Row(children: [SizedBox(width: half), SizedBox(width: half, child: form)]),
            Positioned(left: 0, top: 0, bottom: 0, width: half, child: const _Photo(url: _photo)),
          ]);
        }),
        Positioned(
          top: 16,
          right: 16,
          child: Opacity(
            opacity: inviting ? .6 : 1,
            child: Hoverable(
              tooltip: 'Close'.tr,
              onTap: inviting ? null : _close,
              builder: (h) => Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: dark
                      ? AppColors.darkPage.withValues(alpha: h ? 1 : .9)
                      : Tw.white.withValues(alpha: h ? 1 : .9),
                  border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
                ),
                child: Icon(LucideIcons.x, size: 16, color: dark ? Tw.gray400 : Tw.gray500),
              ),
            ),
          ),
        ),
      ]),
    );

    return Material(
      type: MaterialType.transparency,
      child: Stack(children: [
        const Positioned.fill(child: ColoredBox(color: Color(0x66000000))),
        Positioned.fill(
          child: Center(
            child: SingleChildScrollView(
              // The heavier bottom gutter lifts the card 30px above centre.
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 76),
              child: card,
            ),
          ),
        ),
      ]),
    );
  }

  static OutlineInputBorder _border(Color color, {double width = 1}) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: color, width: width),
      );
}

/// The left column: a team photo with three floating face chips.
class _Photo extends StatelessWidget {
  const _Photo({required this.url});

  final String url;

  static const _faces = (
    ahmed: 'https://images.pexels.com/photos/30767572/pexels-photo-30767572.jpeg?auto=compress&cs=tinysrgb&w=200',
    dewi: 'https://images.pexels.com/photos/30004322/pexels-photo-30004322.jpeg?auto=compress&cs=tinysrgb&w=200',
    malia: 'https://images.pexels.com/photos/29852895/pexels-photo-29852895.jpeg?auto=compress&cs=tinysrgb&w=200',
  );

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Semantics(
      image: true,
      label: 'Team working together'.tr,
      child: Stack(fit: StackFit.expand, children: [
        ColoredBox(color: dark ? Tw.gray800 : Tw.gray200),
        Image.network(url, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink()),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [Color(0x66000000), Color(0x00000000), Color(0x00000000)],
              stops: [0, .5, 1],
            ),
          ),
        ),
        Positioned(top: 40, left: 32, child: _FaceChip(url: _faces.ahmed, name: 'Ahmed', color: Tw.primary600)),
        Positioned(
          top: 0,
          bottom: 0,
          right: 32,
          child: Center(child: _FaceChip(url: _faces.dewi, name: 'Dewi', color: Tw.emerald500, reverse: true)),
        ),
        Positioned(bottom: 40, left: 48, child: _FaceChip(url: _faces.malia, name: 'Malia', color: Tw.amber500)),
      ]),
    );
  }
}

class _FaceChip extends StatelessWidget {
  const _FaceChip({required this.url, required this.name, required this.color, this.reverse = false});

  final String url;
  final String name;
  final Color color;
  final bool reverse;

  @override
  Widget build(BuildContext context) {
    final face = Container(
      width: 56,
      height: 56,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Tw.gray300,
        border: Border.all(color: Tw.white, width: 3),
        boxShadow: Tw.shadowLg,
      ),
      child: ClipOval(child: Image.network(url, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink())),
    );
    final label = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6), boxShadow: Tw.shadowMd),
      child: Text(name, style: twText(12, weight: FontWeight.w600, color: Tw.white)),
    );
    final children = [face, const SizedBox(width: 8), label];
    return Row(mainAxisSize: MainAxisSize.min, children: reverse ? children.reversed.toList() : children);
  }
}

/// The small `<select aria-label="Role">` beside the label.
class _RoleSelect extends StatelessWidget {
  const _RoleSelect({required this.value, required this.enabled, required this.onChanged});

  final String value;
  final bool enabled;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final fg = dark ? Tw.gray300 : Tw.gray700;
    return Semantics(
      label: 'Role'.tr,
      child: Popover(
        offset: const Offset(0, 4),
        targetAnchor: Alignment.bottomRight,
        followerAnchor: Alignment.topRight,
        anchor: (context, toggle, open) => Opacity(
          opacity: enabled ? 1 : .6,
          child: Hoverable(
            onTap: enabled ? toggle : null,
            builder: (_) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: open ? Tw.primary500 : (dark ? AppColors.darkBorder : Tw.gray200)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(value.tr, style: twText(12, weight: FontWeight.w500, color: fg)),
                const SizedBox(width: 4),
                Icon(LucideIcons.chevronDown, size: 12, color: fg),
              ]),
            ),
          ),
        ),
        panel: (context, close) => PopoverCard(
          width: 120,
          radius: 8,
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final role in collaboratorRoles)
              TwButton(
                onTap: () {
                  close();
                  onChanged(role);
                },
                radius: 0,
                color: role == value ? (dark ? Tw.gray800 : Tw.gray100) : null,
                hoverColor: dark ? Tw.gray800 : Tw.gray100,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Text(role.tr, style: twText(12, weight: FontWeight.w500, color: fg)),
              ),
          ]),
        ),
      ),
    );
  }
}
