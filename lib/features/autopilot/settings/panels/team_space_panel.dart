import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/i18n.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../projects/widgets/react_project_card.dart' show Tw, twText;
import '../../../shell/data/shell_data.dart';
import '../hover_flyout.dart';
import '../settings_panel.dart';
import '../team/project_collaborators.dart';

/// team-space/TeamSpacePanel.jsx: who is in the workspace, and the way to
/// add someone. It renders the builders' own collaborator cluster, so the
/// faces, the "+" and the invite are the same as in the editor.
///
/// The name comes from the active workspace (WorkspaceContext), not the
/// cluster's hook, so opening this does not repeat its reads.
class TeamSpacePanel extends ConsumerWidget {
  const TeamSpacePanel({super.key, required this.args});

  final SettingsPanelArgs args;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspaceName = ref.watch(workspacesProvider).value?.active?.name;
    final dark = context.isDark;
    final body = twText(14, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 22.75);
    return FlyoutPanel(
      title: 'Team Space'.tr,
      subtitle: workspaceName != null && workspaceName.isNotEmpty
          ? 'Everyone with access to {workspace}'.trf({'workspace': workspaceName})
          : 'Everyone with access to this workspace'.tr,
      onClose: args.onClose,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const ProjectCollaborators(),
        const SizedBox(height: 16),
        // The cluster shows members only: say where an accepted invite goes.
        Text.rich(
          TextSpan(style: body, children: [
            // One sentence for translators; the + keeps its own style.
            for (final (i, part) in 'Use {plus} to invite someone by email. They join the workspace — and appear here — once they accept.'
                .tr
                .split('{plus}')
                .indexed) ...[
              if (i > 0)
                TextSpan(
                  text: '+',
                  style: body.copyWith(fontWeight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray700),
                ),
              TextSpan(text: part),
            ],
          ]),
        ),
      ]),
    );
  }
}
