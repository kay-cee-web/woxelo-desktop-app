import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/navigation/app_links.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/widgets/avatar.dart';
import '../../core/widgets/form_widgets.dart';
import '../../core/widgets/hoverable.dart';
import '../../core/widgets/popover.dart';
import '../auth/auth_controller.dart';
import 'create_workspace_dialog.dart';
import 'data/shell_data.dart';
import 'sidebar.dart' show kTopBarHeight;

/// Header.jsx: menu toggle and workspace switcher on the left; live chat,
/// announcements and the profile menu on the right.
class AppHeader extends ConsumerWidget {
  const AppHeader({super.key, required this.onToggleSidebar});

  final VoidCallback onToggleSidebar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = context.isDark;
    // Phones: tighter gutters so the icons stay on screen; the switcher shrinks.
    final phone = MediaQuery.sizeOf(context).width < 640;
    return Container(
      height: kTopBarHeight,
      padding: EdgeInsets.symmetric(horizontal: phone ? 8 : 24),
      decoration: BoxDecoration(
        color: dark ? AppColors.darkPage : Colors.white,
        border: Border(bottom: BorderSide(color: dark ? AppColors.darkBorder : AppColors.topBarBorder)),
      ),
      child: Row(
        children: [
          // p-2, Menu w-5 gray-600, hover:scale-110.
          HoverScale(
            scale: 1.1,
            tooltip: 'Toggle sidebar (Ctrl+B)'.tr,
            onTap: onToggleSidebar,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Icon(LucideIcons.menu, size: 20, color: dark ? AppColors.gray300 : AppColors.gray600),
            ),
          ),
          SizedBox(width: phone ? 4 : 24),
          const Expanded(child: Align(alignment: Alignment.centerLeft, child: _WorkspaceSwitcher())),
          const _LiveChatPeek(),
          SizedBox(width: phone ? 2 : 8),
          const _Announcements(),
          SizedBox(width: phone ? 4 : 8),
          const _ProfileMenu(),
        ],
      ),
    );
  }
}

// ── Workspace switcher + WorkspaceDropdown.jsx ───────────────────────────────

class _WorkspaceSwitcher extends ConsumerWidget {
  const _WorkspaceSwitcher();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = context.isDark;
    final state = ref.watch(workspacesProvider);
    final active = state.value?.active;

    // hasNoWorkspaces: a loaded, empty list for someone signed in. They must
    // make one before anything else works.
    final none = state.hasValue && !state.isLoading && !state.hasError && state.value!.list.isEmpty;
    if (none && ref.watch(authControllerProvider).value != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) showCreateWorkspaceDialog(context, dismissible: false);
      });
    }

    return Popover(
      panel: (context, close) => _WorkspaceDropdown(close: close),
      anchor: (context, toggle, open) => Hoverable(
        onTap: toggle,
        // pl-2 pr-2.5 py-1.5 rounded-lg border gray-200 gap-2
        builder: (hover) => Container(
          padding: const EdgeInsets.fromLTRB(8, 6, 10, 6),
          decoration: BoxDecoration(
            color: hover ? (dark ? AppColors.darkBorder : AppColors.gray50) : null,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: dark ? AppColors.darkBorder : AppColors.gray200),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            _WorkspaceIcon(icon: active?.icon),
            const SizedBox(width: 8),
            Flexible(
              child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 140),
              child: Text(active?.name ?? 'Select workspace'.tr,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w500, color: dark ? Colors.white : AppColors.gray900)),
            ),
            ),
            const SizedBox(width: 8),
            AnimatedRotation(
              turns: open ? 0.5 : 0,
              duration: const Duration(milliseconds: 200),
              child: Icon(LucideIcons.chevronDown, size: 16, color: dark ? AppColors.gray400 : AppColors.gray500),
            ),
          ]),
        ),
      ),
    );
  }
}

/// w-6 h-6 rounded-md bg-gray-100, Building2 w-3.5 gray-500.
class _WorkspaceIcon extends StatelessWidget {
  const _WorkspaceIcon({this.icon});

  final String? icon;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      width: 24,
      height: 24,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark ? AppColors.darkBorder : AppColors.gray100,
        borderRadius: BorderRadius.circular(6),
      ),
      child: icon != null
          ? Image.network(icon!, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox())
          : Icon(LucideIcons.building2, size: 14, color: dark ? AppColors.gray400 : AppColors.gray500),
    );
  }
}

class _WorkspaceDropdown extends ConsumerWidget {
  const _WorkspaceDropdown({required this.close});

  final VoidCallback close;

  Future<void> _select(BuildContext context, WidgetRef ref, Workspace w) async {
    close();
    try {
      await ref.read(workspacesProvider.notifier).switchTo(w);
      if (context.mounted) showToast(context, 'Switched to {name}'.trf({'name': w.name}));
    } on ApiException {
      if (context.mounted) showToast(context, 'Could not switch workspace.'.tr, error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = context.isDark;
    final state = ref.watch(workspacesProvider);
    final muted = dark ? AppColors.gray400 : AppColors.gray500;

    Widget body() => state.when(
          loading: () => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(children: [
              SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: muted)),
              const SizedBox(width: 8),
              Text('Loading workspaces...'.tr, style: TextStyle(fontSize: 14, color: muted)),
            ]),
          ),
          error: (e, _) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Failed to load workspaces.'.tr, style: const TextStyle(fontSize: 14, color: AppColors.red500)),
              const SizedBox(height: 6),
              GestureDetector(
                onTap: () => ref.invalidate(workspacesProvider),
                child: Text('Try again'.tr,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: dark ? AppColors.primary400 : AppColors.primary)),
              ),
            ]),
          ),
          data: (s) => s.list.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Text('No workspaces found.'.tr, style: TextStyle(fontSize: 14, color: muted)),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final w in s.list)
                      _WorkspaceRow(
                        workspace: w,
                        active: s.active?.id == w.id,
                        first: s.firstId == w.id,
                        onSelect: () => _select(context, ref, w),
                        onSettings: () {
                          close();
                          AppLinks.open(context, '/workspace/${w.id}');
                        },
                      ),
                  ],
                ),
        );

    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 240, maxWidth: 320, maxHeight: 320),
      child: PopoverCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(children: [
                  Expanded(
                    child: Text('WORKSPACES'.tr,
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.3,
                            color: dark ? AppColors.gray500 : AppColors.gray400)),
                  ),
                  Hoverable(
                    tooltip: 'Create workspace'.tr,
                    onTap: () {
                      // The dropdown goes away; the dialog belongs to the page.
                      final page = Navigator.of(context, rootNavigator: true).context;
                      close();
                      showCreateWorkspaceDialog(page);
                    },
                    builder: (hover) => Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: hover ? (dark ? AppColors.darkBorder : AppColors.gray100) : null,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Icon(LucideIcons.plus, size: 16, color: muted),
                    ),
                  ),
                ]),
              ),
              body(),
            ],
          ),
        ),
      ),
    );
  }
}

class _WorkspaceRow extends StatelessWidget {
  const _WorkspaceRow({
    required this.workspace,
    required this.active,
    required this.first,
    required this.onSelect,
    required this.onSettings,
  });

  final Workspace workspace;
  final bool active;
  final bool first;
  final VoidCallback onSelect;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final accent = dark ? AppColors.primary400 : AppColors.primary;
    return Hoverable(
      onTap: onSelect,
      builder: (hover) => Container(
        color: active
            ? (dark ? const Color(0x331D1D67) : AppColors.primary50)
            : (hover ? (dark ? AppColors.darkBorder : AppColors.gray50) : null),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              child: Row(children: [
                _WorkspaceIcon(icon: workspace.icon),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(workspace.name,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: active ? accent : (dark ? Colors.white : AppColors.gray900))),
                ),
                if (first) ...[
                  const SizedBox(width: 4),
                  Tooltip(
                    message: 'Your first workspace'.tr,
                    child: Icon(LucideIcons.badgeCheck, size: 14, color: dark ? AppColors.primary400 : AppColors.primary500),
                  ),
                ],
                const Spacer(),
                if (active) Icon(LucideIcons.check, size: 16, color: accent),
              ]),
            ),
          ),
          // Settings cog, shown on row hover (opacity-0 group-hover:opacity-100).
          AnimatedOpacity(
            opacity: hover || kTouchUi ? 1 : 0,
            duration: const Duration(milliseconds: 150),
            child: Hoverable(
              tooltip: '{name} settings'.trf({'name': workspace.name}),
              onTap: onSettings,
              builder: (h) => Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: h ? (dark ? AppColors.darkCard : AppColors.gray200) : null,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(LucideIcons.settings, size: 14, color: dark ? AppColors.gray400 : AppColors.gray500),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

// ── Live chat (LiveChatPeek.jsx) ─────────────────────────────────────────────

const _chatSvg = '''
<svg width="22" height="22" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg">
<path d="M4 5.5A2.5 2.5 0 0 1 6.5 3h11A2.5 2.5 0 0 1 20 5.5v8a2.5 2.5 0 0 1-2.5 2.5H10l-4.2 3.6c-.5.4-1.3.1-1.3-.6V16A2.5 2.5 0 0 1 4 13.5v-8Z" fill="currentColor"/>
<circle cx="8.5" cy="9.5" r="1.2" fill="#fff"/><circle cx="12" cy="9.5" r="1.2" fill="#fff"/><circle cx="15.5" cy="9.5" r="1.2" fill="#fff"/>
</svg>''';

const _bellSvg = '''
<svg viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg">
<path d="M19.3399 14.49L18.3399 12.83C18.1299 12.46 17.9399 11.76 17.9399 11.35V8.82C17.9399 6.47 16.5599 4.44 14.5699 3.49C14.0499 2.57 13.0899 2 11.9899 2C10.8999 2 9.91994 2.59 9.39994 3.52C7.44994 4.49 6.09994 6.5 6.09994 8.82V11.35C6.09994 11.76 5.90994 12.46 5.69994 12.82L4.68994 14.49C4.28994 15.16 4.19994 15.9 4.44994 16.58C4.68994 17.25 5.25994 17.77 5.99994 18.02C7.93994 18.68 9.97994 19 12.0199 19C14.0599 19 16.0999 18.68 18.0399 18.03C18.7399 17.8 19.2799 17.27 19.5399 16.58C19.7999 15.89 19.7299 15.13 19.3399 14.49Z" fill="currentColor"/>
<path d="M14.8297 20.01C14.4097 21.17 13.2997 22 11.9997 22C11.2097 22 10.4297 21.68 9.87969 21.11C9.55969 20.81 9.31969 20.41 9.17969 20C9.30969 20.02 9.43969 20.03 9.57969 20.05C9.80969 20.08 10.0497 20.11 10.2897 20.13C10.8597 20.18 11.4397 20.21 12.0197 20.21C12.5897 20.21 13.1597 20.18 13.7197 20.13C13.9297 20.11 14.1397 20.1 14.3397 20.07C14.4997 20.05 14.6597 20.03 14.8297 20.01Z" fill="currentColor"/>
</svg>''';

/// The small count badge: h-5 min-w-[20px] rounded-full primary-600, text-[11px] bold, border-2 white.
class _Badge extends StatelessWidget {
  const _Badge(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
        height: 20,
        constraints: const BoxConstraints(minWidth: 20),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: context.isDark ? AppColors.darkCard : Colors.white, width: 2),
        ),
        child: Text(text,
            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700, height: 1)),
      );
}

class _LiveChatPeek extends ConsumerWidget {
  const _LiveChatPeek();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = context.isDark;
    final stats = ref.watch(liveChatPeekProvider);
    final unread = stats.unread;

    return Popover(
      targetAnchor: Alignment.bottomRight,
      followerAnchor: Alignment.topRight,
      onOpenChanged: (open) {
        if (open) ref.read(liveChatPeekProvider.notifier).poll();
      },
      panel: (context, close) => _LiveChatPanel(close: close),
      anchor: (context, toggle, open) => HoverScale(
        onTap: toggle,
        tooltip: 'Live chat'.tr,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned(
              left: 2,
              top: 2,
              child: Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: dark ? const Color(0x331D1D67) : AppColors.primary50,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SvgPicture.string(
                  _chatSvg,
                  width: 22,
                  height: 22,
                  colorFilter: null,
                  theme: SvgTheme(currentColor: dark ? AppColors.primary400 : AppColors.primary),
                ),
              ),
            ),
            if (stats.error != null)
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: AppColors.red500,
                    shape: BoxShape.circle,
                    border: Border.all(color: dark ? AppColors.darkCard : Colors.white, width: 2),
                  ),
                ),
              ),
            if (unread > 0) Positioned(right: -2, top: 0, child: _Badge(unread > 99 ? '99+' : '$unread')),
          ]),
        ),
      ),
    );
  }
}

class _LiveChatPanel extends ConsumerWidget {
  const _LiveChatPanel({required this.close});

  final VoidCallback close;

  static const _tones = [
    (Color(0xFFDCFCE7), Color(0xFF15803D)),
    (Color(0xFFDBEAFE), Color(0xFF1D4ED8)),
    (Color(0xFFFFEDD5), Color(0xFFC2410C)),
    (Color(0xFFF3E8FF), Color(0xFF7E22CE)),
  ];

  static String _ago(DateTime? t) {
    if (t == null) return '';
    final s = DateTime.now().difference(t).inSeconds.clamp(0, 1 << 31);
    if (s < 60) return 'now'.tr;
    if (s < 3600) return '{n}m'.trf({'n': s ~/ 60});
    if (s < 86400) return '{n}h'.trf({'n': s ~/ 3600});
    return '{n}d'.trf({'n': s ~/ 86400});
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = context.isDark;
    final stats = ref.watch(liveChatPeekProvider);
    final unread = stats.unread;
    final muted = dark ? AppColors.gray400 : AppColors.gray500;

    void go(String path) {
      close();
      AppLinks.open(context, path);
    }

    return PopoverCard(
      width: 380,
      radius: 16,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Blue gradient head.
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF1447E6), Color(0xFF0F37B8)],
              ),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: AppColors.green400,
                          shape: BoxShape.circle,
                          boxShadow: [BoxShadow(color: AppColors.green400.withValues(alpha: 0.25), spreadRadius: 3)],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text('LIVE CHAT'.tr,
                          style: const TextStyle(
                              color: Color(0xE6FFFFFF), fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.1)),
                    ]),
                    const SizedBox(height: 4),
                    Text(
                      unread == 1
                          ? '1 new message'.tr
                          : unread > 0
                              ? '{n} new messages'.trf({'n': unread})
                              : 'No new messages'.tr,
                      style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800),
                    ),
                  ]),
                ),
                Hoverable(
                  onTap: close,
                  builder: (h) => Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: h ? 0.25 : 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(LucideIcons.x, size: 16, color: Colors.white),
                  ),
                ),
              ]),
              const SizedBox(height: 14),
              Row(children: [
                for (final (i, (n, label)) in [
                  (stats.open, 'Open chats'.tr),
                  (stats.unread, 'Unread'.tr),
                  (stats.total, 'Messages'.tr),
                ].indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('$n',
                            style: const TextStyle(
                                color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800, height: 1.25)),
                        Text(label, style: const TextStyle(color: Color(0xD9FFFFFF), fontSize: 11)),
                      ]),
                    ),
                  ),
                ],
              ]),
            ]),
          ),
          if (stats.error != null)
            Container(
              margin: const EdgeInsets.all(8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: dark ? const Color(0x337F1D1D) : const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: dark ? const Color(0x807F1D1D) : const Color(0xFFFECACA)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Could not load live chat'.tr,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: dark ? const Color(0xFFF87171) : const Color(0xFFB91C1C))),
                const SizedBox(height: 2),
                Text(stats.error!,
                    style: TextStyle(fontSize: 12, color: dark ? const Color(0xFFFCA5A5) : const Color(0xE6B91C1C))),
              ]),
            ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 340),
            child: stats.latest.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    child: Text('No messages yet'.tr, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: muted)),
                  )
                : ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(8),
                    children: [
                      for (final m in stats.latest)
                        Hoverable(
                          onTap: () => go('/livechat/messages/${m.livechatId}'),
                          builder: (hover) {
                            final (bg, fg) = _tones[m.livechatId % _tones.length];
                            return Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: hover ? (dark ? AppColors.darkBorder : AppColors.gray50) : null,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                      color: dark ? fg.withValues(alpha: 0.3) : bg, shape: BoxShape.circle),
                                  child: Text(m.initials,
                                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: fg)),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Row(children: [
                                      Expanded(
                                        child: Text(m.visitorName,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w700,
                                                color: dark ? Colors.white : AppColors.gray900)),
                                      ),
                                      Text(_ago(m.createdAt),
                                          style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: dark ? AppColors.primary400 : AppColors.primary)),
                                    ]),
                                    const SizedBox(height: 2),
                                    Text(m.preview,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 13, color: dark ? AppColors.gray300 : AppColors.gray700)),
                                    if (m.websiteUrl != null) ...[
                                      const SizedBox(height: 4),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: dark ? AppColors.darkBorder : AppColors.gray100,
                                          borderRadius: BorderRadius.circular(99),
                                        ),
                                        child: Text(m.websiteUrl!,
                                            style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: dark ? AppColors.gray300 : AppColors.gray600)),
                                      ),
                                    ],
                                  ]),
                                ),
                              ]),
                            );
                          },
                        ),
                    ],
                  ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: dark ? AppColors.darkBorder : AppColors.gray100)),
            ),
            child: Hoverable(
              onTap: () => go('/livechat'),
              builder: (hover) => Container(
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: hover ? AppColors.primary700 : AppColors.primary,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('Open live chat inbox'.tr,
                      style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700)),
                  const SizedBox(width: 8),
                  const Icon(LucideIcons.arrowRight, size: 16, color: Colors.white),
                ]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Announcements (bell + NotificationDropdown.jsx) ──────────────────────────

class _Announcements extends ConsumerStatefulWidget {
  const _Announcements();

  @override
  ConsumerState<_Announcements> createState() => _AnnouncementsState();
}

class _AnnouncementsState extends ConsumerState<_Announcements> {
  /// The web badge starts at 0 and takes the list length once the panel loads it.
  bool _opened = false;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final count = _opened ? (ref.watch(announcementsProvider).value?.length ?? 0) : 0;
    return Popover(
      targetAnchor: Alignment.bottomRight,
      followerAnchor: Alignment.topRight,
      offset: const Offset(80, 8),
      onOpenChanged: (open) {
        if (open && !_opened) setState(() => _opened = true);
      },
      panel: (context, close) => _AnnouncementsPanel(close: close),
      anchor: (context, toggle, open) => HoverScale(
        onTap: toggle,
        tooltip: 'Announcements'.tr,
        child: SizedBox(
          width: 42,
          height: 42,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned(
              left: 1,
              top: 1,
              child: SizedBox(
                width: 40,
                height: 40,
                child: Center(
                  child: SvgPicture.string(_bellSvg,
                      width: 24, height: 24, theme: SvgTheme(currentColor: dark ? Colors.white : AppColors.gray900)),
                ),
              ),
            ),
            Positioned(right: -1, top: -1, child: SizedBox(width: 20, child: _Badge('$count'))),
          ]),
        ),
      ),
    );
  }
}

class _AnnouncementsPanel extends ConsumerWidget {
  const _AnnouncementsPanel({required this.close});

  final VoidCallback close;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = context.isDark;
    final list = ref.watch(announcementsProvider);
    final border = dark ? AppColors.darkBorder : AppColors.gray200;
    final strong = dark ? Colors.white : AppColors.gray900;
    final body = dark ? AppColors.gray400 : AppColors.gray600;
    final height = MediaQuery.sizeOf(context).height - kTopBarHeight - 16;

    Widget skeleton() => Container(
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(border: Border.all(color: border), borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final w in [0.25, 0.75, 1.0, 0.83])
              FractionallySizedBox(
                widthFactor: w,
                child: Container(
                  height: 12,
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                      color: dark ? AppColors.darkPage : AppColors.gray200, borderRadius: BorderRadius.circular(4)),
                ),
              ),
            Container(
              height: 128,
              decoration: BoxDecoration(
                  color: dark ? AppColors.darkPage : AppColors.gray200, borderRadius: BorderRadius.circular(8)),
            ),
          ]),
        );

    return PopoverCard(
      width: 480,
      child: SizedBox(
        height: height,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(children: [
              Expanded(
                child: Text("What's new announcement?".tr,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: strong)),
              ),
              Hoverable(
                onTap: close,
                builder: (h) => Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                      shape: BoxShape.circle, color: h ? (dark ? AppColors.darkPage : AppColors.gray100) : null),
                  child: Icon(LucideIcons.x, size: 20, color: body),
                ),
              ),
            ]),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text('Today'.tr, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: strong)),
                const SizedBox(height: 16),
                ...list.when(
                  loading: () => [skeleton(), skeleton(), skeleton()],
                  error: (e, _) => [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Text('Failed to load announcements'.tr,
                          textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: body)),
                    ),
                  ],
                  data: (items) => items.isEmpty
                      ? [
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 32),
                            child: Text('No announcements yet.'.tr,
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 14, color: dark ? AppColors.gray400 : AppColors.gray500)),
                          ),
                        ]
                      : [
                          for (final n in items)
                            Hoverable(
                              builder: (hover) => Container(
                                margin: const EdgeInsets.only(bottom: 16),
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: hover ? (dark ? AppColors.darkPage : AppColors.gray50) : null,
                                  border: Border.all(color: border),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                  Row(children: [
                                    Text('${n['time'] ?? ''}', style: TextStyle(fontSize: 14, color: body)),
                                    const SizedBox(width: 8),
                                    Container(
                                        width: 8,
                                        height: 8,
                                        decoration:
                                            const BoxDecoration(color: AppColors.orange400, shape: BoxShape.circle)),
                                  ]),
                                  const SizedBox(height: 12),
                                  Text('${n['title'] ?? ''}',
                                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: strong)),
                                  const SizedBox(height: 12),
                                  Text('${n['description'] ?? ''}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 14, color: body)),
                                  if (n['image'] is String && (n['image'] as String).isNotEmpty) ...[
                                    const SizedBox(height: 16),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: Image.network(n['image'] as String,
                                          fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox()),
                                    ),
                                  ],
                                ]),
                              ),
                            ),
                        ],
                ),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

// ── Profile (avatar + ProfileDropdown.jsx) ───────────────────────────────────

class _ProfileMenu extends ConsumerWidget {
  const _ProfileMenu();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).value;
    return Popover(
      targetAnchor: Alignment.bottomRight,
      followerAnchor: Alignment.topRight,
      offset: const Offset(24, 20),
      panel: (context, close) => _ProfilePanel(close: close),
      anchor: (context, toggle, open) => HoverScale(
        scale: 1.1,
        onTap: toggle,
        tooltip: 'Profile'.tr,
        child: Avatar(name: user?.name, email: user?.email, imageUrl: user?.profilePic, size: AvatarSize.sm, shadow: true),
      ),
    );
  }
}

class _ProfilePanel extends ConsumerStatefulWidget {
  const _ProfilePanel({required this.close});

  final VoidCallback close;

  @override
  ConsumerState<_ProfilePanel> createState() => _ProfilePanelState();
}

class _ProfilePanelState extends ConsumerState<_ProfilePanel> {
  bool _notifications = false;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final user = ref.watch(authControllerProvider).value;
    final workspace = ref.watch(workspacesProvider).value?.active;
    final strong = dark ? Colors.white : AppColors.gray900;
    final border = dark ? AppColors.darkBorder : AppColors.gray200;

    final manage = [
      (LucideIcons.user, 'Account Settings'.tr, '/settings'),
      (LucideIcons.users, 'Team Members'.tr, workspace == null ? null : '/workspace/${workspace.id}?tab=team-members'),
      (LucideIcons.headphones, 'Community and Support'.tr, '/community-and-support'),
    ];

    return PopoverCard(
      width: 360,
      radius: 4,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Profile'.tr, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: strong)),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.only(bottom: 24),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: border))),
              child: Row(children: [
                Avatar(name: user?.name, email: user?.email, imageUrl: user?.profilePic, shadow: true),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Flexible(
                        child: Text((user?.name.isNotEmpty ?? false) ? user!.name : 'User'.tr,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: strong)),
                      ),
                      const SizedBox(width: 8),
                      const Icon(LucideIcons.hand, size: 16, color: AppColors.amber500),
                    ]),
                    Text(user?.email ?? 'user@example.com',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: dark ? AppColors.primary400 : AppColors.primary)),
                  ]),
                ),
              ]),
            ),
            // Notification toggle.
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: dark ? AppColors.darkPage : null,
                  border: Border.all(color: dark ? AppColors.gray700 : AppColors.gray200),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(children: [
                  Icon(LucideIcons.bell, size: 20, color: dark ? AppColors.gray300 : AppColors.gray700),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('Notification'.tr,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: strong)),
                  ),
                  Hoverable(
                    onTap: () {
                      setState(() => _notifications = !_notifications);
                      showToast(context,
                          _notifications ? 'Notifications enabled successfully!'.tr : 'Notifications disabled successfully!'.tr);
                    },
                    builder: (_) => AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      width: 40,
                      height: 24,
                      decoration: BoxDecoration(
                        color: _notifications ? AppColors.primary : Colors.transparent,
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(
                            color: _notifications ? AppColors.primary : (dark ? AppColors.gray600 : AppColors.gray300)),
                      ),
                      child: AnimatedAlign(
                        duration: const Duration(milliseconds: 300),
                        alignment: _notifications ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          width: 16,
                          height: 16,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          decoration: const BoxDecoration(color: AppColors.gray300, shape: BoxShape.circle),
                        ),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
            Text('Theme'.tr, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: strong)),
            const SizedBox(height: 12),
            const ThemeSegmentedControl(),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Profile Settings'.tr, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: strong)),
                const SizedBox(height: 12),
                for (final (icon, label, path) in manage)
                  Hoverable(
                    onTap: () {
                      widget.close();
                      if (path != null) AppLinks.open(context, path);
                    },
                    builder: (hover) => Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: hover ? (dark ? AppColors.darkPage : AppColors.gray100) : null,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(children: [
                        Icon(icon, size: 16, color: dark ? AppColors.gray300 : AppColors.gray700),
                        const SizedBox(width: 12),
                        Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: strong)),
                      ]),
                    ),
                  ),
              ]),
            ),
          ]),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: border))),
          child: Hoverable(
            onTap: () {
              widget.close();
              ref.read(authControllerProvider.notifier).logout();
            },
            builder: (hover) => Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: hover ? AppColors.primary700 : AppColors.primary,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Icon(LucideIcons.logOut, size: 20, color: Colors.white),
                const SizedBox(width: 8),
                Text('Logout'.tr, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 16)),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

/// theme/ThemeSegmentedControl.jsx.
class ThemeSegmentedControl extends ConsumerWidget {
  const ThemeSegmentedControl({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = context.isDark;
    final mode = ref.watch(themeModeProvider);
    const choices = [
      (ThemeMode.light, /*tr*/ 'Light', LucideIcons.sun, /*tr*/ 'Always use the light theme'),
      (ThemeMode.dark, /*tr*/ 'Dark', LucideIcons.moon, /*tr*/ 'Always use the dark theme'),
      (ThemeMode.system, /*tr*/ 'System', LucideIcons.monitor, /*tr*/ 'Match your device setting'),
    ];
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: dark ? AppColors.darkPage : AppColors.gray100,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? AppColors.darkBorder : AppColors.gray200),
      ),
      child: Row(children: [
        for (final (i, (value, label, icon, description)) in choices.indexed) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            child: Hoverable(
              tooltip: description.tr,
              onTap: () => ref.read(themeModeProvider.notifier).set(value),
              builder: (hover) {
                final active = mode == value;
                final fg = active
                    ? (dark ? AppColors.primary400 : AppColors.primary)
                    : hover
                        ? (dark ? Colors.white : AppColors.gray900)
                        : (dark ? AppColors.gray400 : AppColors.gray600);
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  decoration: BoxDecoration(
                    color: active
                        ? (dark ? AppColors.darkCard : Colors.white)
                        : (hover ? (dark ? const Color(0x991B232D) : const Color(0x99FFFFFF)) : null),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                        color: active ? (dark ? AppColors.darkBorder : AppColors.gray200) : Colors.transparent),
                    boxShadow: active ? const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))] : null,
                  ),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(icon, size: 14, color: fg),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(label.tr,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg)),
                    ),
                  ]),
                );
              },
            ),
          ),
        ],
      ]),
    );
  }
}
