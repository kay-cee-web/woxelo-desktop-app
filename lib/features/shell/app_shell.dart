import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import 'connect_ai_banner.dart';
import 'data/shell_data.dart' show liveChatPeekProvider;
import 'header.dart';
import 'sidebar.dart';

/// Phones and narrow tablets: the most-used sections one tap away, with Menu
/// opening the full sidebar for everything else.
class _BottomTabs extends ConsumerWidget {
  const _BottomTabs({required this.location, required this.onMenu});

  final String location;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = context.isDark;
    final unread = ref.watch(liveChatPeekProvider).unread;
    final active = dark ? AppColors.primary400 : AppColors.primary;
    final idle = dark ? AppColors.gray400 : AppColors.gray500;

    bool on(String path) => path == '/' ? location == '/' : location.startsWith(path);

    Widget tab(IconData icon, String label, VoidCallback onTap, {bool selected = false, int badge = 0}) => Expanded(
          child: Semantics(
            button: true,
            selected: selected,
            label: label,
            child: InkResponse(
              onTap: onTap,
              containedInkWell: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Badge(
                    isLabelVisible: badge > 0,
                    label: Text(badge > 99 ? '99+' : '$badge'),
                    backgroundColor: AppColors.primary,
                    child: Icon(icon, size: 22, color: selected ? active : idle),
                  ),
                  const SizedBox(height: 4),
                  Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                          color: selected ? active : idle)),
                ]),
              ),
            ),
          ),
        );

    return Material(
      color: dark ? AppColors.darkPage : Colors.white,
      child: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: dark ? AppColors.darkBorder : AppColors.gray200)),
        ),
        // Clear of the gesture bar / 3-button navigation.
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        child: Row(children: [
          tab(LucideIcons.house, 'Home'.tr, () => context.go('/'), selected: on('/')),
          tab(LucideIcons.folderKanban, 'Projects'.tr, () => context.go('/react-projects'),
              selected: on('/react-projects') || on('/all-projects')),
          tab(LucideIcons.bot, 'Autopilot'.tr, () => context.go('/auto-pilot'), selected: on('/auto-pilot')),
          tab(LucideIcons.messageCircle, 'Live Chat'.tr, () => context.go('/livechat'),
              selected: on('/livechat'), badge: unread),
          tab(LucideIcons.menu, 'Menu'.tr, onMenu),
        ]),
      ),
    );
  }
}

class _ToggleSidebarIntent extends Intent {
  const _ToggleSidebarIntent();
}

/// DashboardLayout: the AI banner across the top, the sidebar under it, and
/// the header above the routed page. The page supplies its own padding and
/// footer through PageFrame, as each web page wraps itself in the layout.
///
/// Desktop additions: Ctrl/Cmd+B toggles the sidebar, and it collapses on its
/// own below the web's `lg` breakpoint (1024 px).
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  /// Docked sidebar on wide windows (web `lg:ml-64`).
  bool _sidebarOpen = true;

  /// Below `lg` the web Sidebar is a fixed overlay over the page with a
  /// `bg-black/50` backdrop; it starts closed and closes after navigating.
  bool _overlayOpen = false;

  bool get _narrow => MediaQuery.sizeOf(context).width < 1024;

  void _toggle() => setState(() {
        if (_narrow) {
          _overlayOpen = !_overlayOpen;
        } else {
          _sidebarOpen = !_sidebarOpen;
        }
      });

  @override
  void didUpdateWidget(AppShell old) {
    super.didUpdateWidget(old);
    // Sidebar.jsx handleNavigation: `if (window.innerWidth < 1024) setIsOpen(false)`.
    if (old.location != widget.location && _overlayOpen) _overlayOpen = false;
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.keyB, control: true): _ToggleSidebarIntent(),
        SingleActivator(LogicalKeyboardKey.keyB, meta: true): _ToggleSidebarIntent(),
      },
      child: Actions(
        actions: {_ToggleSidebarIntent: CallbackAction<_ToggleSidebarIntent>(onInvoke: (_) => _toggle())},
        child: Focus(
          autofocus: true,
          child: Scaffold(
            // APP_SURFACE: bg-gray-50 dark:bg-dark-bg.
            backgroundColor: dark ? AppColors.darkPage : AppColors.gray50,
            body: SafeArea(
              bottom: false,
              child: Column(children: [
              ConnectAiBanner(location: widget.location),
              Expanded(
                child: LayoutBuilder(builder: (context, box) {
                  if (box.maxWidth < 1024) {
                    return PopScope(
                      // Android back: closes the open menu first, then returns
                      // to Home, and only leaves the app from Home.
                      canPop: !_overlayOpen && widget.location == '/',
                      onPopInvokedWithResult: (didPop, _) {
                        if (didPop) return;
                        if (_overlayOpen) {
                          setState(() => _overlayOpen = false);
                        } else if (widget.location != '/') {
                          context.go('/');
                        }
                      },
                      child: Stack(children: [
                        Column(children: [
                          AppHeader(onToggleSidebar: _toggle),
                          Expanded(child: widget.child),
                          _BottomTabs(location: widget.location, onMenu: _toggle),
                        ]),
                        // fixed inset-0 bg-black/50 z-30 lg:hidden
                        IgnorePointer(
                          ignoring: !_overlayOpen,
                          child: GestureDetector(
                            onTap: () => setState(() => _overlayOpen = false),
                            child: AnimatedOpacity(
                              opacity: _overlayOpen ? 1 : 0,
                              duration: const Duration(milliseconds: 300),
                              child: const ColoredBox(color: Color(0x80000000), child: SizedBox.expand()),
                            ),
                          ),
                        ),
                        // fixed left-0 w-64 transition-transform duration-300, -translate-x-full when closed
                        AnimatedPositioned(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeInOut,
                          top: 0,
                          bottom: 0,
                          left: _overlayOpen ? 0 : -kSidebarWidth,
                          width: kSidebarWidth,
                          child: Material(
                            elevation: _overlayOpen ? 16 : 0,
                            child: Sidebar(location: widget.location),
                          ),
                        ),
                      ]),
                    );
                  }
                  final showSidebar = _sidebarOpen;
                  return Row(children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeInOut,
                      width: showSidebar ? kSidebarWidth : 0,
                      child: ClipRect(
                        child: OverflowBox(
                          alignment: Alignment.centerRight,
                          minWidth: kSidebarWidth,
                          maxWidth: kSidebarWidth,
                          child: Sidebar(location: widget.location),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Column(children: [
                        AppHeader(onToggleSidebar: _toggle),
                        Expanded(child: widget.child),
                      ]),
                    ),
                  ]);
                }),
              ),
            ]),
            ),
          ),
        ),
      ),
    );
  }
}
