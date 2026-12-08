import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/i18n/i18n.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/avatar.dart';
import '../../../../core/widgets/hoverable.dart';
import '../../../auth/auth_controller.dart';
import '../../../projects/widgets/react_project_card.dart' show DashedBorderPainter, Tw, twText;
import 'collaborators_controller.dart';
import 'invite_collaborator_dialog.dart';

/// collaborators/ProjectCollaborators.jsx: the stacked avatars and the dashed
/// "+" every builder toolbar shows. Workspace-scoped, so nothing is passed
/// in; the "+" opens InviteCollaboratorModal.
class ProjectCollaborators extends ConsumerWidget {
  const ProjectCollaborators({super.key});

  /// Past this many faces the rest collapse into a "+N" chip.
  static const maxVisible = 3;

  static const _size = 32.0;

  /// `-space-x-2`.
  static const _step = _size - 8;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(collaboratorsProvider);
    final user = ref.watch(authControllerProvider).value;
    final people = collaboratorPeople(state, user);
    final visible = people.take(maxVisible).toList();
    final overflow = people.length - visible.length;
    final dark = context.isDark;
    final ring = dark ? AppColors.darkCard : Tw.white;

    // The ring (`ring-2`) is a 2px halo that separates overlapping faces.
    Widget ringed(Widget child) => DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: ring, spreadRadius: 2)],
          ),
          child: child,
        );

    final items = <Widget>[
      for (final person in visible)
        ringed(Avatar(
          key: ValueKey('collaborator-${person.id}'),
          name: person.name,
          email: person.email,
          imageUrl: person.avatar,
          size: AvatarSize.sm,
        )),
      if (overflow > 0)
        Tooltip(
          message: people.skip(maxVisible).map((p) => p.name).join(', '),
          child: ringed(Container(
            width: _size,
            height: _size,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, color: dark ? Tw.gray700 : Tw.gray200),
            child: Text('+$overflow',
                style: twText(12, weight: FontWeight.w600, color: dark ? Tw.gray200 : Tw.gray600)),
          )),
        ),
      // Last, so it laps the face before it the way the faces lap each other.
      Semantics(
        label: 'Add a collaborator'.tr,
        button: true,
        child: Hoverable(
          tooltip: 'Add a collaborator'.tr,
          onTap: () => showInviteCollaboratorDialog(context),
          builder: (h) => ringed(Container(
            width: _size,
            height: _size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: h ? (dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50) : (dark ? AppColors.darkCard : Tw.white),
            ),
            child: CustomPaint(
              painter: DashedBorderPainter(
                color: h ? Tw.primary500 : (dark ? Tw.gray600 : Tw.gray300),
                radius: _size / 2,
                strokeWidth: 1,
                dash: 3,
                gap: 2,
              ),
              child: Center(
                child: Icon(LucideIcons.plus,
                    size: 16, color: h ? (dark ? Tw.primary400 : Tw.primary600) : (dark ? Tw.gray400 : Tw.gray500)),
              ),
            ),
          )),
        ),
      ),
    ];

    return Align(
      alignment: Alignment.centerLeft,
      child: SizedBox(
        width: _size + _step * (items.length - 1),
        height: _size,
        child: Stack(clipBehavior: Clip.none, children: [
          for (var i = 0; i < items.length; i++) Positioned(left: _step * i, top: 0, child: items[i]),
        ]),
      ),
    );
  }
}
