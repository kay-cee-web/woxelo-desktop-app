import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/form_widgets.dart' show showToast;
import '../../core/widgets/hoverable.dart';
import '../home/catalog/catalog_section.dart' show SectionSwitchBand;
import '../projects/widgets/react_project_card.dart' show SpinIcon, Tw, showConfirmDialog, twText;
import '../shell/page_frame.dart' show pageInset;
import 'autopilot_api.dart';
import 'autopilot_store.dart';
import 'autopilot_widgets.dart';
import 'instructions_catalog.dart';

/// Where a newly created autopilot opens: its chat, flagged new, with what
/// the chat page needs before the list has caught up (and, from a template,
/// the instruction staged in the composer).
String newAutopilotPath(Autopilot agent, {String? prompt}) => Uri(
  path: '/auto-pilot/${agent.slug}',
  queryParameters: {
    'new': '1',
    'id': '${agent.id}',
    'name': agent.name,
    'colorIdx': '${colorIndexFor(agent.id)}',
    'prompt': ?prompt,
  },
).toString();

/// Asks, then deletes (useAutopilotDelete). The store drops it from every list.
Future<void> confirmDeleteAutopilot(
  BuildContext context,
  WidgetRef ref,
  Autopilot agent, {
  ValueChanged<bool>? onBusy,
}) async {
  await showConfirmDialog(
    context,
    title: 'Delete this autopilot?'.tr,
    message: '"{name}" and its conversation will be permanently removed. This cannot be undone.'.trf({'name': agent.name}),
    confirmLabel: 'Delete'.tr,
    onConfirm: () async {
      onBusy?.call(true);
      try {
        final message = await ref.read(autopilotsProvider.notifier).delete(agent.id);
        if (context.mounted) showToast(context, message ?? '{name} was deleted.'.trf({'name': agent.name}));
      } on ApiException catch (e) {
        if (context.mounted) showToast(context, e.message, error: true);
      } finally {
        onBusy?.call(false);
      }
    },
  );
}

/// (SidebarPages)/auto-pilot/page.jsx: "Pick up where you left off", then
/// the Templates / Recent Autopilots band. The web's Apps tab is switched off
/// (it only ever showed sample data), so it is not carried over.
class AutopilotHomeScreen extends ConsumerStatefulWidget {
  const AutopilotHomeScreen({super.key});

  @override
  ConsumerState<AutopilotHomeScreen> createState() => _AutopilotHomeScreenState();
}

class _AutopilotHomeScreenState extends ConsumerState<AutopilotHomeScreen> {
  bool _creating = false;
  String? _instructionBusy;
  String _section = 'instructions';
  Object? _deletingId;

  static const _sections = [(id: 'instructions', label: /*tr*/ 'Templates'), (id: 'recent', label: /*tr*/ 'Recent Autopilots')];

  /// POST /autopilots, then open it. Always a new autopilot, even from a
  /// template: an instruction is the start of a new job.
  Future<void> _create({Instruction? instruction}) async {
    if (_creating || _instructionBusy != null) return;
    setState(() => instruction == null ? _creating = true : _instructionBusy = instruction.id);
    try {
      final agent = await ref.read(autopilotsProvider.notifier).create();
      if (mounted) context.go(newAutopilotPath(agent, prompt: instruction?.prompt.tr));
    } on ApiException catch (e) {
      if (!mounted) return;
      showToast(context, e.message, error: true);
      setState(() {
        _creating = false;
        _instructionBusy = null;
      });
    }
  }

  void _open(Autopilot a) => context.go('/auto-pilot/${a.slug}');

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final agents = ref.watch(autopilotsProvider).agents;
    final mostRecent = agents.firstOrNull;
    final others = agents.skip(1).toList();

    return LayoutBuilder(
      builder: (context, box) {
        // HERO_FILL_TO_FOOTER_LINE: the hero ends on the sidebar's profile-row
        // line (73px above the bottom), where the band below opens.
        final fill = (box.maxHeight - 73).clamp(0.0, double.infinity);
        return Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: dark
                      ? null
                      : LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            const Color(0xFFEFF6FF).withValues(alpha: .8),
                            const Color(0xFFEEF2FF).withValues(alpha: .3),
                            const Color(0xFFFFF1F2).withValues(alpha: .4),
                          ],
                        ),
                  color: dark ? AppColors.darkPage : null,
                ),
              ),
            ),
            SingleChildScrollView(
              // No horizontal inset here: the band runs its rules edge to edge and
              // applies the page inset itself; the hero and grids pad their own.
              padding: const EdgeInsets.only(bottom: 48),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(minHeight: fill),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(pageInset(context), 48, pageInset(context), 0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Pick up where you left off'.tr,
                            textAlign: TextAlign.center,
                            style: twText(
                              30,
                              weight: FontWeight.w700,
                              color: dark ? Tw.white : Tw.gray900,
                              lineHeight: 36,
                            ).copyWith(letterSpacing: -.75),
                          ),
                          const SizedBox(height: 32),
                          if (mostRecent != null) ...[
                            _RecentCard(agent: mostRecent, onContinue: () => _open(mostRecent)),
                            const SizedBox(height: 12),
                            Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(text: 'Or '.tr),
                                  WidgetSpan(
                                    alignment: PlaceholderAlignment.baseline,
                                    baseline: TextBaseline.alphabetic,
                                    child: Opacity(
                                      opacity: _creating ? .6 : 1,
                                      child: Hoverable(
                                        onTap: _creating ? null : _create,
                                        builder: (h) => Text(
                                          _creating ? 'Creating…'.tr : 'Create a new autopilot'.tr,
                                          style: twText(
                                            14,
                                            color: Tw.primary600,
                                            decoration: h ? TextDecoration.underline : null,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              textAlign: TextAlign.center,
                              style: twText(14, color: dark ? AppColors.darkText : Tw.gray400),
                            ),
                          ] else if (!ref.watch(autopilotsProvider).loaded && ref.watch(autopilotsProvider).error == null)
                            // Still loading: not "no autopilots yet".
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 48),
                              child: Center(child: SpinIcon(size: 28, color: Tw.primary600)),
                            )
                          else
                            _EmptyHero(creating: _creating, onCreate: _create),
                        ],
                      ),
                    ),
                  ),
                  SectionSwitchBand(
                    tabs: [for (final s in _sections) (id: s.id, label: s.label.tr)],
                    active: _section,
                    onChange: (id) => setState(() => _section = id),
                    actions: [
                      if (_section == 'instructions')
                        _GradientButton(
                          label: _creating ? 'Creating…'.tr : 'New Template'.tr,
                          icon: LucideIcons.plus,
                          busy: _creating,
                          onTap: _creating ? null : _create,
                        )
                      else
                        _GradientButton(
                          label: 'View all'.tr,
                          trailing: LucideIcons.chevronRight,
                          onTap: () => context.go('/auto-pilot/all'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 40),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: pageInset(context)),
                    child: _section == 'instructions'
                        ? InstructionsSection(
                            busyId: _instructionBusy,
                            onSelect: (i) => _create(instruction: i),
                          )
                        : _recent(dark, mostRecent, others),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _recent(bool dark, Autopilot? mostRecent, List<Autopilot> others) => others.isNotEmpty
      ? _AgentGrid(
          children: [
            for (final a in others)
              AutopilotCard(
                key: ValueKey(a.id),
                agent: a,
                onOpen: () => _open(a),
                deleting: _deletingId == a.id,
                onDelete: () => confirmDeleteAutopilot(
                  context,
                  ref,
                  a,
                  onBusy: (b) => mounted ? setState(() => _deletingId = b ? a.id : null) : null,
                ),
              ),
          ],
        )
      : Padding(
          // One autopilot means this grid is legitimately empty: say so.
          padding: const EdgeInsets.symmetric(vertical: 48),
          child: Text(
            mostRecent != null
                ? "{name} is your only autopilot so far — it's the one above.".trf({'name': mostRecent.name})
                : 'No autopilots yet.'.tr,
            textAlign: TextAlign.center,
            style: twText(14, color: dark ? AppColors.darkText : Tw.gray400),
          ),
        );
}

/// grid-cols-1 md:2 lg:3 xl:4 gap-6.
class _AgentGrid extends StatelessWidget {
  const _AgentGrid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final cols = w >= 1280
        ? 4
        : w >= 1024
        ? 3
        : w >= 768
        ? 2
        : 1;
    return Column(
      children: [
        for (var r = 0; r < children.length; r += cols) ...[
          if (r > 0) const SizedBox(height: 24),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var c = 0; c < cols; c++) ...[
                if (c > 0) const SizedBox(width: 24),
                Expanded(child: r + c < children.length ? children[r + c] : const SizedBox()),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _RecentCard extends StatelessWidget {
  const _RecentCard({required this.agent, required this.onContinue});

  final Autopilot agent;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final card = dark ? AppColors.darkCard : Tw.white;
    final border = dark ? AppColors.darkBorder : AppColors.lightBorder;
    Widget bubble(String text, {int? maxLines}) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AgentAvatar.of(agent, size: AgentAvatarSize.sm),
        const SizedBox(width: 10),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                agent.name,
                style: twText(10, weight: FontWeight.w500, color: dark ? AppColors.darkText : Tw.gray400),
              ),
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 448),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: card,
                    border: Border.all(color: border),
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(2),
                      topRight: Radius.circular(12),
                      bottomLeft: Radius.circular(12),
                      bottomRight: Radius.circular(12),
                    ),
                  ),
                  child: Text(
                    text,
                    maxLines: maxLines,
                    overflow: maxLines == null ? null : TextOverflow.ellipsis,
                    style: twText(12, color: dark ? AppColors.darkBold : Tw.gray600, lineHeight: 19.5),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 768),
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                child: Row(
                  children: [
                    AgentAvatar.of(agent),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            agent.name,
                            style: twText(14, weight: FontWeight.w600, color: dark ? AppColors.darkBold : Tw.gray900),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Icon(LucideIcons.clock, size: 11, color: dark ? AppColors.darkText : Tw.gray400),
                              const SizedBox(width: 4),
                              Text(agent.lastActive, style: twText(12, color: dark ? AppColors.darkText : Tw.gray400)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                margin: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: dark ? AppColors.darkPage : AppColors.lightPage,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    bubble('Now let me package it all up:'.tr),
                    const SizedBox(height: 12),
                    // The web draws an empty bubble when there is no last message.
                    if (agent.lastMsg.isNotEmpty) bubble(agent.lastMsg, maxLines: 3),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                child: Center(
                  child: Hoverable(
                    onTap: onContinue,
                    builder: (h) => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: dark ? AppColors.darkBold.withValues(alpha: h ? .9 : 1) : (h ? Tw.gray800 : Tw.gray900),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              'Continue with {name}'.trf({'name': agent.name}),
                              overflow: TextOverflow.ellipsis,
                              style: twText(14, weight: FontWeight.w600, color: dark ? AppColors.darkPage : Tw.white),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(LucideIcons.arrowRight, size: 15, color: dark ? AppColors.darkPage : Tw.white),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyHero extends StatelessWidget {
  const _EmptyHero({required this.creating, required this.onCreate});

  final bool creating;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 768),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
          decoration: BoxDecoration(
            color: dark ? AppColors.darkCard : Tw.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: dark ? AppColors.darkBorder : AppColors.lightBorder),
          ),
          child: Column(
            children: [
              Text(
                'No autopilots yet. An autopilot is a chat that builds with you and remembers the thread.'.tr,
                textAlign: TextAlign.center,
                style: twText(14, color: dark ? AppColors.darkText : Tw.gray500),
              ),
              const SizedBox(height: 20),
              Opacity(
                opacity: creating ? .6 : 1,
                child: Hoverable(
                  onTap: creating ? null : onCreate,
                  builder: (h) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: dark ? AppColors.darkBold : (h && !creating ? Tw.gray800 : Tw.gray900),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            creating ? 'Creating…'.tr : 'Create autopilot'.tr,
                            style: twText(14, weight: FontWeight.w600, color: dark ? AppColors.darkPage : Tw.white),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(LucideIcons.arrowRight, size: 15, color: dark ? AppColors.darkPage : Tw.white),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The band's action: from-primary-600 to-primary-500, scales up on hover.
class _GradientButton extends StatelessWidget {
  const _GradientButton({required this.label, required this.onTap, this.icon, this.trailing, this.busy = false});

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final IconData? trailing;
  final bool busy;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: onTap == null ? .6 : 1,
    child: Hoverable(
      onTap: onTap,
      builder: (h) => AnimatedScale(
        scale: h && onTap != null ? 1.05 : 1,
        duration: const Duration(milliseconds: 150),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Tw.primary600, Tw.primary500]),
            borderRadius: BorderRadius.circular(8),
            boxShadow: h ? Tw.shadowLg : Tw.shadowMd,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (busy)
                const Padding(
                  padding: EdgeInsets.only(right: 6),
                  child: SpinIcon(size: 12, color: Tw.white),
                )
              else if (icon != null)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Icon(icon, size: 12, color: Tw.white),
                ),
              Text(
                label,
                style: twText(12, weight: FontWeight.w600, color: Tw.white),
              ),
              if (trailing != null) ...[const SizedBox(width: 4), Icon(trailing, size: 12, color: Tw.white)],
            ],
          ),
        ),
      ),
    ),
  );
}
