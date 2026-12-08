import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import 'connect_ai_banner.dart';
import 'header.dart';
import 'sidebar.dart';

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
  bool _sidebarOpen = true;

  void _toggle() => setState(() => _sidebarOpen = !_sidebarOpen);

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
            body: Column(children: [
              ConnectAiBanner(location: widget.location),
              Expanded(
                child: LayoutBuilder(builder: (context, box) {
                  final showSidebar = _sidebarOpen && box.maxWidth >= 1024;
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
    );
  }
}
