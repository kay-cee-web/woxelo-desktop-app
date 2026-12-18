import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/navigation/app_links.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/avatar.dart';
import '../../core/widgets/popover.dart';
import '../../core/widgets/woxelo_logo.dart';
import '../auth/auth_controller.dart';
import '../autopilot/sidebar_autopilot.dart';
import 'data/shell_data.dart';
import 'nav_registry.dart';
import 'package_flags.dart';

/// TOP_BAR_HEIGHT (h-[82px]): the logo block and the header share it, so
/// their bottom borders run as one line.
const kTopBarHeight = 82.0;

/// w-64.
const kSidebarWidth = 256.0;

/// SIDEBAR_FOOTER_HEIGHT (h-[73px]).
const _footerHeight = 73.0;

/// The web Sidebar.jsx, class for class.
class Sidebar extends ConsumerStatefulWidget {
  const Sidebar({super.key, required this.location});

  final String location;

  @override
  ConsumerState<Sidebar> createState() => _SidebarState();
}

class _SidebarState extends ConsumerState<Sidebar> {
  /// openMenuKey / openSubMenuKey: one top-level group and one nested group open at a time.
  String? _openMenu;
  String? _openSubMenu;

  /// showAutoPilot: the rail shows the Autopilot view. Arriving on an
  /// Autopilot route turns it on; leaving does not turn it off — Back does.
  late bool _showAutopilot = _onAutopilotRoute;

  bool get _onAutopilotRoute => widget.location.startsWith('/auto-pilot');

  @override
  void initState() {
    super.initState();
    _syncOpenGroups();
  }

  @override
  void didUpdateWidget(Sidebar old) {
    super.didUpdateWidget(old);
    if (old.location != widget.location) {
      _syncOpenGroups();
      if (_onAutopilotRoute) {
        _showAutopilot = true;
      } else if (MediaQuery.sizeOf(context).width < 1024) {
        // Narrow screens: the bottom tabs leave Autopilot without its Back
        // button, so the menu follows the page instead of staying flipped.
        _showAutopilot = false;
      }
    }
  }

  /// closeAutoPilot: back to the menu, and off Autopilot's own pages.
  void _closeAutopilot() {
    setState(() => _showAutopilot = false);
    if (_onAutopilotRoute) context.go('/');
  }

  /// Auto-open the parent (and nested parent) of the current page.
  void _syncOpenGroups() {
    final flags = ref.read(packageFlagsProvider).value ?? PackageFlags.none;
    for (final item in sidebarItems(canCreateTemplate: flags.canCreateTemplate)) {
      if (!item.isGroup) continue;
      for (final sub in item.children) {
        if (sub.isGroup && sub.matches(widget.location)) {
          _openMenu = item.label;
          _openSubMenu = sub.label;
        } else if (sub.matches(widget.location)) {
          _openMenu = item.label;
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final dark = context.isDark;
    final flags = ref.watch(packageFlagsProvider).value ?? PackageFlags.none;
    final items = sidebarItems(canCreateTemplate: flags.canCreateTemplate);

    return CustomPaint(
      foregroundPainter: _DashedRightBorder(dark ? AppColors.darkBorder : AppColors.lightBorder),
      child: Container(
        width: kSidebarWidth,
        color: dark ? AppColors.darkPage : Colors.white,
        child: Column(
          children: [
            // Logo block: h-[82px] px-6, border-b TOP_BAR_BORDER, logo w-28.
            _Hoverable(
              onTap: () => context.go('/'),
              builder: (hover) => Container(
                height: kTopBarHeight,
                padding: const EdgeInsets.symmetric(horizontal: 24),
                alignment: Alignment.centerLeft,
                decoration: BoxDecoration(
                  color: hover ? (dark ? const Color(0x801F2937) : AppColors.gray50) : null,
                  border: Border(bottom: BorderSide(color: dark ? AppColors.darkBorder : AppColors.topBarBorder)),
                ),
                child: const SizedBox(width: 112, child: WoxeloLogo(height: 32)),
              ),
            ),

            // Nav: pt-6 pb-2, px-4 — or the Autopilot view in its place.
            if (_showAutopilot)
              Expanded(
                child: SidebarAutopilot(location: widget.location, onBack: _closeAutopilot),
              )
            else
              Expanded(
                child: ScrollConfiguration(
                  behavior: const _NoScrollbar(),
                  child: ListView(
                    padding: const EdgeInsets.only(top: 24, bottom: 8),
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Column(children: [for (final item in items) _topItem(item)]),
                      ),
                      // Autopilot, set apart by a rule: mt-3 pt-3 border-t.
                      Container(
                        margin: const EdgeInsets.only(top: 12),
                        padding: const EdgeInsets.only(top: 12),
                        decoration: BoxDecoration(
                          border: Border(top: BorderSide(color: p.border)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              child: _TopRow(
                                icon: LucideIcons.sparkles,
                                label: 'Autopilot'.tr,
                                active: false,
                                trailing: _chevron(false, context),
                                onTap: () {
                                  setState(() => _showAutopilot = true);
                                  context.go('/auto-pilot');
                                },
                              ),
                            ),
                            const SizedBox(height: 2),
                            const _RecentDesigns(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // Plan + tokens: px-4 pb-3.
            const Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 12), child: _PlanStatusCard()),
            const _ProfileFooter(),
          ],
        ),
      ),
    );
  }

  static Widget _chevron(bool open, BuildContext context, {bool active = false}) => Icon(
    open ? LucideIcons.chevronDown : LucideIcons.chevronRight,
    size: 16,
    color: active ? context.palette.activeNavFg : AppColors.gray400,
  );

  Widget _topItem(NavItem item) {
    final active = item.matches(widget.location);
    if (!item.isGroup) {
      return _TopRow(
        icon: item.icon!,
        label: item.label.tr,
        tag: item.tag?.tr,
        active: active,
        onTap: () => context.go(item.path!),
      );
    }
    final open = _openMenu == item.label;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TopRow(
          icon: item.icon!,
          label: item.label.tr,
          active: active,
          trailing: _chevron(open, context, active: active),
          onTap: () => setState(() => _openMenu = open ? null : item.label),
        ),
        _Collapse(
          open: open,
          // border-l-2 border-gray-200 ml-5
          child: Container(
            margin: const EdgeInsets.only(left: 20),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: context.isDark ? AppColors.gray700 : AppColors.gray200, width: 2)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final sub in item.children) _subItem(sub)],
            ),
          ),
        ),
      ],
    );
  }

  Widget _subItem(NavItem sub) {
    final dark = context.isDark;
    final active = sub.matches(widget.location);
    if (!sub.isGroup) {
      return _SubRow(icon: sub.icon, label: sub.label.tr, active: active, onTap: () => context.go(sub.path!));
    }
    final open = _openSubMenu == sub.label;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SubRow(
          icon: sub.icon,
          label: sub.label.tr,
          active: active,
          trailing: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Icon(open ? LucideIcons.chevronDown : LucideIcons.chevronRight, size: 14, color: AppColors.gray400),
          ),
          onTap: () => setState(() => _openSubMenu = open ? null : sub.label),
        ),
        _Collapse(
          open: open,
          // border-l-2 border-gray-100 ml-9
          child: Container(
            margin: const EdgeInsets.only(left: 36),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: dark ? AppColors.gray700 : AppColors.gray100, width: 2)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final leaf in sub.children)
                  _LeafRow(
                    label: leaf.label.tr,
                    active: leaf.matches(widget.location),
                    onTap: () => context.go(leaf.path!),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Mouse-hover aware tap target; desktop rows react to the pointer like the web's `hover:` classes.
class _Hoverable extends StatefulWidget {
  const _Hoverable({required this.builder, required this.onTap});

  final Widget Function(bool hover) builder;
  final VoidCallback onTap;

  @override
  State<_Hoverable> createState() => _HoverableState();
}

class _HoverableState extends State<_Hoverable> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    onEnter: (_) => setState(() => _hover = true),
    onExit: (_) => setState(() => _hover = false),
    child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: widget.onTap, child: widget.builder(_hover)),
  );
}

/// Top-level row: px-4 py-3 rounded-lg gap-2; icon w-5 gray-600; text-sm font-semibold gray-700.
/// Active: bg-primary-50, primary-600, font-bold.
class _TopRow extends StatelessWidget {
  const _TopRow({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    this.tag,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final String? tag;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final fg = active
        ? (dark ? AppColors.primary400 : AppColors.primary)
        : (dark ? AppColors.gray300 : AppColors.gray700);
    final iconColor = active ? fg : (dark ? AppColors.gray400 : AppColors.gray600);
    return _Hoverable(
      onTap: onTap,
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: active
              ? (dark ? AppColors.gray800 : AppColors.primary50)
              : (hover ? (dark ? const Color(0x801F2937) : AppColors.gray50) : Colors.transparent),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: iconColor),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  height: 20 / 14,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                  color: fg,
                ),
              ),
            ),
            if (tag != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: dark ? AppColors.gray800 : AppColors.gray100,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  tag!,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: dark ? AppColors.gray300 : AppColors.gray600,
                  ),
                ),
              ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// Sub-item: py-2 pl-6 text-[14px] gap-3 font-medium gray-600; active primary-700,
/// bg-primary-50/50, font-semibold.
class _SubRow extends StatelessWidget {
  const _SubRow({required this.label, required this.active, required this.onTap, this.icon, this.trailing});

  final IconData? icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return _Hoverable(
      onTap: onTap,
      builder: (hover) {
        final fg = active
            ? (dark ? AppColors.primary400 : AppColors.primary)
            : hover
            ? (dark ? AppColors.primary400 : AppColors.primary)
            : (dark ? AppColors.gray400 : AppColors.gray600);
        return Container(
          padding: const EdgeInsets.only(left: 24, top: 8, bottom: 8),
          decoration: BoxDecoration(
            color: active
                ? (dark ? AppColors.gray700 : const Color(0x80F0F4FD))
                : (hover ? (dark ? const Color(0x4D1F2937) : AppColors.gray50) : null),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            children: [
              if (icon != null) ...[Icon(icon, size: 14, color: fg), const SizedBox(width: 12)],
              Expanded(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, fontWeight: active ? FontWeight.w600 : FontWeight.w500, color: fg),
                ),
              ),
              ?trailing,
            ],
          ),
        );
      },
    );
  }
}

/// Sub-sub item: py-2 pl-4 text-[13px] gray-500.
class _LeafRow extends StatelessWidget {
  const _LeafRow({required this.label, required this.active, required this.onTap});

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return _Hoverable(
      onTap: onTap,
      builder: (hover) => Container(
        padding: const EdgeInsets.only(left: 16, top: 8, bottom: 8),
        color: active
            ? (dark ? AppColors.gray800 : const Color(0x80F0F4FD))
            : (hover ? (dark ? const Color(0x4D1F2937) : AppColors.gray50) : null),
        child: Text(
          label,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            color: active || hover
                ? (dark ? AppColors.primary400 : AppColors.primary)
                : (dark ? AppColors.gray400 : AppColors.gray500),
          ),
        ),
      ),
    );
  }
}

/// max-h / opacity transition of the web sub-menus.
class _Collapse extends StatelessWidget {
  const _Collapse({required this.open, required this.child});

  final bool open;
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: AnimatedSize(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
      alignment: Alignment.topCenter,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 300),
        opacity: open ? 1 : 0,
        child: open ? child : const SizedBox(width: double.infinity),
      ),
    ),
  );
}

/// SidebarRecentDesigns.jsx: px-5, a collapsible "RECENT DESIGNS" header and up to 3 rows.
class _RecentDesigns extends ConsumerStatefulWidget {
  const _RecentDesigns();

  @override
  ConsumerState<_RecentDesigns> createState() => _RecentDesignsState();
}

class _RecentDesignsState extends ConsumerState<_RecentDesigns> {
  bool _open = true;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final recent = ref.watch(recentDesignsProvider);
    final muted = dark ? AppColors.gray500 : AppColors.gray400;

    Widget message(String text) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Text(text, style: TextStyle(fontSize: 14, color: muted)),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // SidebarCollapsible header: px-3 pb-1.5 pt-1, text-[10px] semibold uppercase tracking-widest.
          _Hoverable(
            onTap: () {
              setState(() => _open = !_open);
              if (_open) ref.invalidate(recentDesignsProvider);
            },
            builder: (hover) {
              final c = hover ? (dark ? AppColors.gray300 : AppColors.gray600) : muted;
              return Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'RECENT DESIGNS'.tr,
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, letterSpacing: 1, color: c),
                      ),
                    ),
                    AnimatedRotation(
                      turns: _open ? 0.25 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: Icon(LucideIcons.chevronRight, size: 12, color: c),
                    ),
                  ],
                ),
              );
            },
          ),
          if (_open)
            recent.when(
              loading: () => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 1.6, color: muted)),
                    const SizedBox(width: 8),
                    Text('Loading…'.tr, style: TextStyle(fontSize: 14, color: muted)),
                  ],
                ),
              ),
              error: (e, _) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Could not load recent projects.'.tr,
                      style: TextStyle(fontSize: 14, color: dark ? AppColors.gray400 : AppColors.gray500),
                    ),
                    const SizedBox(height: 4),
                    GestureDetector(
                      onTap: () => ref.invalidate(recentDesignsProvider),
                      child: Text(
                        'Try again'.tr,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: dark ? AppColors.primary400 : AppColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              data: (rows) => rows.isEmpty
                  ? message('Nothing here yet.'.tr)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final row in rows)
                          Tooltip(
                            message: row.name,
                            child: _Hoverable(
                              onTap: () => AppLinks.open(context, row.webPath),
                              // SidebarNavItem: px-3 py-2 rounded-lg text-sm gap-2.5; icon w-4 gray-400.
                              builder: (hover) => Container(
                                margin: const EdgeInsets.only(bottom: 2),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(
                                  color: hover ? (dark ? const Color(0x801F2937) : AppColors.gray50) : null,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      row.isMobile
                                          ? LucideIcons.smartphone
                                          : row.type == 'legal_page'
                                          ? LucideIcons.scale
                                          : row.type == 'react_funnel'
                                          ? LucideIcons.funnel
                                          : LucideIcons.globe,
                                      size: 16,
                                      color: AppColors.gray400,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        row.name,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 14,
                                          color: hover
                                              ? (dark ? Colors.white : AppColors.gray900)
                                              : (dark ? AppColors.gray400 : AppColors.gray600),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
        ],
      ),
    );
  }
}

/// PlanStatusCard.jsx.
class _PlanStatusCard extends ConsumerWidget {
  const _PlanStatusCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = context.isDark;
    final p = context.palette;
    final user = ref.watch(authControllerProvider).value;
    final tokens = ref.watch(tokenBalanceProvider).value;
    final hasPlan = user?.packageName?.isNotEmpty ?? false;
    // 'Free' stays English for the check; the shown name is translated.
    final isFree = (hasPlan ? user!.packageName! : 'Free').toLowerCase().contains('free');
    final plan = hasPlan ? user!.packageName! : 'Free'.tr;
    final strong = dark ? AppColors.gray200 : AppColors.gray800;
    final muted = dark ? AppColors.gray400 : AppColors.gray500;

    return Tooltip(
      message: "You're on the {plan} plan — view plans and billing".trf({'plan': plan}),
      child: _Hoverable(
        onTap: () => context.go('/settings/plans-billing'),
        builder: (hover) => Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: hover ? (dark ? const Color(0x801F2937) : AppColors.gray50) : null,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: p.border),
          ),
          child: user == null
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(width: 96, height: 14, decoration: _skeleton(dark, strong: true)),
                    const SizedBox(height: 8),
                    Container(width: 128, height: 10, decoration: _skeleton(dark)),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        if (isFree) ...[
                          Icon(LucideIcons.sparkles, size: 14, color: dark ? AppColors.primary400 : AppColors.primary),
                          const SizedBox(width: 6),
                        ],
                        Expanded(
                          child: Text(
                            isFree ? 'Upgrade your plan'.tr : '{plan} plan'.trf({'plan': plan}),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: strong),
                          ),
                        ),
                        const Icon(LucideIcons.chevronRight, size: 14, color: AppColors.gray400),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isFree ? 'On {plan} — get more out of your apps'.trf({'plan': plan}) : 'Manage plan and billing'.tr,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                    if (tokens != null)
                      Container(
                        margin: const EdgeInsets.only(top: 8),
                        padding: const EdgeInsets.only(top: 8),
                        decoration: BoxDecoration(
                          border: Border(top: BorderSide(color: p.border)),
                        ),
                        child: Row(
                          children: [
                            const Icon(LucideIcons.coins, size: 14, color: AppColors.amber500),
                            const SizedBox(width: 6),
                            Text(
                              NumberFormat.decimalPattern('en_US').format(tokens),
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: strong),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'AI tokens left'.tr,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, color: muted),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }

  static BoxDecoration _skeleton(bool dark, {bool strong = false}) => BoxDecoration(
    color: strong ? (dark ? AppColors.gray700 : AppColors.gray200) : (dark ? AppColors.gray800 : AppColors.gray100),
    borderRadius: BorderRadius.circular(4),
  );
}

/// The profile row pinned at the bottom (h-[73px] px-8 border-t) and its pop-up menu.
class _ProfileFooter extends ConsumerWidget {
  const _ProfileFooter();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = context.isDark;
    final user = ref.watch(authControllerProvider).value;
    final workspace = ref.watch(workspacesProvider).value?.active;

    final menu = [
      (LucideIcons.userCog, 'My Account'.tr, '/settings'),
      (LucideIcons.image, 'Gallery'.tr, '/gallery'),
      if (workspace != null) (LucideIcons.users, 'Team Members'.tr, '/workspace/${workspace.id}?tab=team-members'),
      (LucideIcons.shoppingBag, 'Resell'.tr, '/resell'),
      (LucideIcons.wallet, 'Plans and Billing'.tr, '/settings?tab=plans-billing'),
      (LucideIcons.video, 'Tutorial Videos'.tr, '/tutorial-videos'),
      (LucideIcons.headphones, 'Community and Support'.tr, '/community-and-support'),
    ];

    return Popover(
      // absolute bottom-full left-4 right-4: the menu sits on top of the row.
      targetAnchor: Alignment.topCenter,
      followerAnchor: Alignment.bottomCenter,
      offset: Offset.zero,
      panel: (context, close) => SizedBox(
        width: kSidebarWidth - 32,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: dark ? AppColors.gray800 : AppColors.gray50,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: dark ? AppColors.gray700 : AppColors.gray200),
            boxShadow: const [
              BoxShadow(color: Color(0x1A000000), blurRadius: 15, offset: Offset(0, 10), spreadRadius: -3),
            ],
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (icon, label, path) in menu)
                  _MenuRow(
                    icon: icon,
                    label: label,
                    onTap: () {
                      close();
                      AppLinks.open(context, path);
                    },
                  ),
                Divider(height: 9, color: dark ? AppColors.gray700 : AppColors.gray200),
                _MenuRow(
                  icon: LucideIcons.logOut,
                  label: 'Logout'.tr,
                  danger: true,
                  onTap: () {
                    close();
                    ref.read(authControllerProvider.notifier).logout();
                  },
                ),
              ],
            ),
          ),
        ),
      ),
      anchor: (context, toggle, open) => Container(
        height: _footerHeight,
        padding: const EdgeInsets.symmetric(horizontal: 32),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: dark ? AppColors.gray700 : AppColors.gray200)),
        ),
        child: Row(
          children: [
            Avatar(name: user?.name, email: user?.email, imageUrl: user?.profilePic),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    (user?.name.isNotEmpty ?? false) ? user!.name : 'User'.tr,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: dark ? Colors.white : AppColors.gray900,
                    ),
                  ),
                  Text(
                    user?.email ?? 'user@example.com',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: dark ? AppColors.primary400 : AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
            _Hoverable(
              onTap: toggle,
              builder: (hover) => Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: hover ? (dark ? AppColors.gray700 : AppColors.gray100) : null,
                ),
                child: AnimatedRotation(
                  turns: open ? 0.5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: Icon(LucideIcons.chevronDown, size: 16, color: dark ? AppColors.gray400 : AppColors.gray500),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label, required this.onTap, this.danger = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return _Hoverable(
      onTap: onTap,
      builder: (hover) {
        final hoverFg = danger
            ? (dark ? const Color(0xFFF87171) : const Color(0xFFDC2626))
            : (dark ? AppColors.primary400 : AppColors.primary);
        final fg = hover ? hoverFg : (dark ? AppColors.gray300 : AppColors.gray700);
        return Container(
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: hover
                ? (danger
                      ? (dark ? const Color(0x337F1D1D) : const Color(0xFFFEF2F2))
                      : (dark ? const Color(0x331D1D67) : AppColors.primary50))
                : null,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(icon, size: 16, color: fg),
              SizedBox(width: danger ? 8 : 12),
              Text(label, style: TextStyle(fontSize: 14, color: fg)),
            ],
          ),
        );
      },
    );
  }
}

/// The sidebar's `border-dashed border-r`.
class _DashedRightBorder extends CustomPainter {
  const _DashedRightBorder(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    final x = size.width - 0.5;
    for (var y = 0.0; y < size.height; y += 6) {
      canvas.drawLine(Offset(x, y), Offset(x, y + 3), paint);
    }
  }

  @override
  bool shouldRepaint(_DashedRightBorder old) => old.color != color;
}

class _NoScrollbar extends ScrollBehavior {
  const _NoScrollbar();

  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails details) => child;
}
