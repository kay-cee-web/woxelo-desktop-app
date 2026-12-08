import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import 'hoverable.dart';

/// ui/Pagination.jsx (themeMode "class"): prev, a window of five pages with
/// the first and last pinned behind ellipses, next.
class Pagination extends StatelessWidget {
  const Pagination({
    super.key,
    required this.page,
    required this.lastPage,
    required this.onChange,
    this.primaryAccent = false,
    this.disabled = false,
    this.topMargin = 48,
  });

  /// The web's default `className="mt-12"`; 0 where the caller spaces it.
  final double topMargin;

  final int page;
  final int lastPage;
  final ValueChanged<int> onChange;

  /// accent="primary": the current page is brand blue rather than black.
  final bool primaryAccent;
  final bool disabled;

  static const _maxVisible = 5;

  List<int> _window() {
    var start = (page - _maxVisible ~/ 2).clamp(1, lastPage);
    final end = (start + _maxVisible - 1).clamp(1, lastPage);
    if (end - start < _maxVisible - 1) start = (end - _maxVisible + 1).clamp(1, lastPage);
    return [for (var p = start; p <= end; p++) p];
  }

  @override
  Widget build(BuildContext context) {
    if (lastPage <= 1) return const SizedBox.shrink();
    final dark = context.isDark;
    final pages = _window();

    void go(int next) {
      if (next < 1 || next > lastPage || disabled) return;
      onChange(next);
    }

    Widget box({required Widget child, required VoidCallback? onTap, bool active = false, bool icon = false}) => Hoverable(
          onTap: onTap,
          builder: (hover) {
            final enabled = onTap != null;
            final Color bg;
            final Color fg;
            if (active) {
              bg = primaryAccent ? AppColors.primary : (dark ? Colors.white : Colors.black);
              fg = primaryAccent ? Colors.white : (dark ? Colors.black : Colors.white);
            } else {
              bg = hover && enabled
                  ? (dark ? AppColors.darkBorder : AppColors.gray200)
                  : (dark ? AppColors.darkPage : AppColors.gray100);
              fg = dark ? AppColors.gray300 : AppColors.gray700;
            }
            return Opacity(
              opacity: enabled || active ? 1 : .5,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: icon ? const EdgeInsets.all(8) : const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
                child: IconTheme(
                  data: IconThemeData(color: fg, size: 20),
                  child: DefaultTextStyle.merge(style: TextStyle(color: fg, fontSize: 16, height: 1.5), child: child),
                ),
              ),
            );
          },
        );

    final ellipsis = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Text('...', style: TextStyle(color: context.palette.text)),
    );

    return Padding(
      padding: EdgeInsets.only(top: topMargin),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          box(icon: true, onTap: page == 1 || disabled ? null : () => go(page - 1), child: const Icon(LucideIcons.chevronLeft)),
          if (pages.first > 1) ...[
            box(onTap: () => go(1), child: const Text('1')),
            if (pages.first > 2) ellipsis,
          ],
          for (final p in pages) box(onTap: () => go(p), active: p == page, child: Text('$p')),
          if (pages.last < lastPage) ...[
            if (pages.last < lastPage - 1) ellipsis,
            box(onTap: () => go(lastPage), child: Text('$lastPage')),
          ],
          box(icon: true, onTap: page == lastPage || disabled ? null : () => go(page + 1), child: const Icon(LucideIcons.chevronRight)),
        ],
      ),
    );
  }
}
