import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_exception.dart';
import '../../core/widgets/form_widgets.dart' show showToast;
import '../../core/widgets/hoverable.dart';
import '../../core/widgets/ui_kit.dart';
import '../content/widgets/content_collection.dart';
import '../projects/widgets/react_project_card.dart' show SpinIcon, Tw, twText;
import '../shell/page_frame.dart';
import '../../core/theme/app_colors.dart';
import 'autopilot_home_screen.dart' show confirmDeleteAutopilot, newAutopilotPath;
import 'autopilot_store.dart';
import 'autopilot_widgets.dart';

/// auto-pilot/all/page.jsx: every autopilot in the workspace, searchable,
/// sortable by recent or A–Z, twelve to a page.
class AllAutopilotsScreen extends ConsumerStatefulWidget {
  const AllAutopilotsScreen({super.key});

  @override
  ConsumerState<AllAutopilotsScreen> createState() => _AllAutopilotsScreenState();
}

class _AllAutopilotsScreenState extends ConsumerState<AllAutopilotsScreen> {
  bool _creating = false;
  String _sort = 'recent';
  Object? _deletingId;

  Future<void> _create() async {
    if (_creating) return;
    setState(() => _creating = true);
    try {
      final agent = await ref.read(autopilotsProvider.notifier).create();
      if (mounted) context.go(newAutopilotPath(agent));
    } on ApiException catch (e) {
      if (!mounted) return;
      showToast(context, e.message, error: true);
      setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final state = ref.watch(autopilotsProvider);
    final agents = [...state.agents];
    if (_sort == 'name') agents.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final byId = {for (final a in agents) a.id: a};

    // The Autopilot layout has no footer (defaultFooter={false}).
    return PageFrame(
      footer: false,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'All Autopilots'.tr,
                    style: twText(
                      30,
                      weight: FontWeight.w700,
                      color: dark ? Tw.white : Tw.gray900,
                      lineHeight: 36,
                    ).copyWith(letterSpacing: -.75),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Create and manage all autopilots in your workspace.'.tr,
                    style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray400 : Tw.gray800),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Opacity(
              opacity: _creating ? .6 : 1,
              child: Hoverable(
                onTap: _creating ? null : _create,
                builder: (h) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: h && !_creating ? const Color(0xFF15155A) : Tw.primary700,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: Tw.shadowLg,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _creating
                          ? const SpinIcon(size: 20, color: Tw.white)
                          : const Icon(LucideIcons.plus, size: 20, color: Tw.white),
                      const SizedBox(width: 8),
                      Text(
                        _creating ? 'Creating…'.tr : 'Create autopilot'.tr,
                        style: twText(14, weight: FontWeight.w600, color: Tw.white),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 32),
        // The toast says what went wrong; this stays with a way to retry, so a
        // failed load is never mistaken for "no autopilots yet".
        if (state.error != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: dark ? Tw.red900.withValues(alpha: .2) : Tw.red50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: dark ? Tw.red900.withValues(alpha: .5) : Tw.red200),
            ),
            child: Row(
              children: [
                Icon(LucideIcons.circleAlert, size: 16, color: dark ? Tw.red300 : Tw.red700),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Your autopilots could not be loaded.'.tr,
                    style: twText(14, color: dark ? Tw.red300 : Tw.red700),
                  ),
                ),
                Hoverable(
                  onTap: () => ref.read(autopilotsProvider.notifier).load(),
                  builder: (_) => Text(
                    'Retry'.tr,
                    style: twText(
                      14,
                      weight: FontWeight.w600,
                      color: dark ? Tw.red300 : Tw.red700,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],
        ContentCollection(
          variant: ContentVariant.compact,
          loading: state.loading && !state.loaded,
          perPage: 12,
          searchPlaceholder: 'Search autopilots…'.tr,
          items: [for (final a in agents) ContentItem(id: a.id, title: a.name, excerpt: a.lastMsg, date: a.lastActive)],
          cardBuilder: (item) {
            final a = byId[item.id]!;
            return AutopilotCard(
              agent: a,
              onOpen: () => context.go('/auto-pilot/${a.slug}'),
              deleting: _deletingId == a.id,
              onDelete: () => confirmDeleteAutopilot(
                context,
                ref,
                a,
                onBusy: (b) => mounted ? setState(() => _deletingId = b ? a.id : null) : null,
              ),
            );
          },
          skeletonBuilder: (_) => const AutopilotCardSkeleton(),
          onOpen: (item) => context.go('/auto-pilot/${byId[item.id]!.slug}'),
          toolbarExtra: FilterPills(
            options: [
              FilterOption(value: 'recent', label: 'Recent'.tr),
              FilterOption(value: 'name', label: 'A–Z'.tr),
            ],
            value: _sort,
            onChanged: (v) => setState(() => _sort = v),
          ),
          emptyState: EmptyState(
            icon: LucideIcons.bot,
            title: 'No autopilots yet'.tr,
            description: 'An autopilot is a chat that builds with you and remembers the thread. Start one and it will show up here.'.tr,
            action: EmptyAction(label: 'Create autopilot'.tr, icon: LucideIcons.plus, onTap: _create),
          ),
        ),
        const SizedBox(height: 40),
      ],
    );
  }
}
