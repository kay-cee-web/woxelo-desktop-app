import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../i18n/i18n.dart';
import '../navigation/app_links.dart';
import '../theme/app_colors.dart';
import 'hoverable.dart';

/// Ports of the web's (components)/ui/* primitives and Breadcrumb.jsx, shared
/// by the list screens.

// ── SearchField.jsx ──────────────────────────────────────────────────────────

class SearchField extends StatefulWidget {
  const SearchField({super.key, required this.value, required this.onChanged, this.placeholder, this.focusNode});

  final String value;
  final ValueChanged<String> onChanged;

  /// Defaults to "Search…", translated.
  final String? placeholder;
  final FocusNode? focusNode;

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  late final _controller = TextEditingController(text: widget.value);
  late final FocusNode _focus = widget.focusNode ?? FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void didUpdateWidget(SearchField old) {
    super.didUpdateWidget(old);
    if (widget.value != _controller.text) _controller.text = widget.value;
  }

  @override
  void dispose() {
    _controller.dispose();
    if (widget.focusNode == null) _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final focused = _focus.hasFocus;
    // rounded-full border py-2.5 pl-10 pr-9 text-sm; focus: primary-500 border + ring-2 primary-500/20.
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      height: 42,
      decoration: BoxDecoration(
        color: dark ? AppColors.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: focused ? AppColors.primary500 : (dark ? AppColors.darkBorder : AppColors.gray200)),
        boxShadow: focused ? [BoxShadow(color: AppColors.primary500.withValues(alpha: .2), spreadRadius: 2)] : null,
      ),
      child: Row(children: [
        const SizedBox(width: 14),
        Icon(LucideIcons.search, size: 16, color: dark ? AppColors.gray500 : AppColors.gray400),
        const SizedBox(width: 10),
        Expanded(
          child: TextField(
            controller: _controller,
            focusNode: _focus,
            onChanged: (v) {
              widget.onChanged(v);
              setState(() {});
            },
            style: TextStyle(fontSize: 14, color: dark ? Colors.white : AppColors.gray900),
            decoration: InputDecoration(
              isCollapsed: true, contentPadding: EdgeInsets.zero,
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              hintText: widget.placeholder ?? 'Search…'.tr,
              hintStyle: TextStyle(fontSize: 14, color: dark ? AppColors.gray500 : AppColors.gray400),
            ),
          ),
        ),
        if (_controller.text.isNotEmpty)
          Hoverable(
            tooltip: 'Clear search'.tr,
            onTap: () {
              _controller.clear();
              widget.onChanged('');
              setState(() {});
            },
            builder: (hover) => Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: hover ? (dark ? AppColors.darkPage : AppColors.gray100) : null,
              ),
              child: Icon(LucideIcons.x,
                  size: 14,
                  color: hover ? (dark ? AppColors.gray300 : AppColors.gray600) : AppColors.gray400),
            ),
          ),
        const SizedBox(width: 10),
      ]),
    );
  }
}

// ── FilterPills.jsx ──────────────────────────────────────────────────────────

class FilterOption {
  const FilterOption({required this.value, required this.label, this.count});

  final String value;
  final String label;
  final int? count;
}

class FilterPills extends StatelessWidget {
  const FilterPills({super.key, required this.options, required this.value, required this.onChanged});

  final List<FilterOption> options;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    if (options.isEmpty) return const SizedBox.shrink();
    final dark = context.isDark;
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final o in options)
        Hoverable(
          onTap: () => onChanged(o.value),
          builder: (hover) {
            final active = o.value == value;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: active
                    ? AppColors.primary
                    : hover
                        ? (dark ? AppColors.darkBorder : AppColors.gray200)
                        : (dark ? AppColors.darkPage : AppColors.gray100),
                borderRadius: BorderRadius.circular(999),
                boxShadow: active ? const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))] : null,
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(o.label,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: active ? Colors.white : (dark ? AppColors.gray400 : AppColors.gray600))),
                if (o.count != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: active ? Colors.white.withValues(alpha: .2) : (dark ? AppColors.darkCard : Colors.white),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text('${o.count}',
                        style: TextStyle(
                            fontSize: 11,
                            height: 1,
                            fontWeight: FontWeight.w600,
                            color: active ? Colors.white : (dark ? AppColors.gray400 : AppColors.gray500))),
                  ),
                ],
              ]),
            );
          },
        ),
    ]);
  }
}

// ── ViewToggle.jsx ───────────────────────────────────────────────────────────

enum CollectionView { grid, list }

class ViewToggle extends StatelessWidget {
  const ViewToggle({super.key, required this.value, required this.onChanged});

  final CollectionView value;
  final ValueChanged<CollectionView> onChanged;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: dark ? AppColors.darkPage : AppColors.gray100,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: dark ? AppColors.darkBorder : AppColors.gray200),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (final (view, icon, title) in [
          (CollectionView.grid, LucideIcons.layoutGrid, 'Grid view'.tr),
          (CollectionView.list, LucideIcons.rows3, 'List view'.tr),
        ]) ...[
          if (view == CollectionView.list) const SizedBox(width: 4),
          Hoverable(
            tooltip: title,
            onTap: () => onChanged(view),
            builder: (hover) {
              final active = value == view;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: active ? (dark ? AppColors.darkCard : Colors.white) : null,
                  shape: BoxShape.circle,
                  boxShadow: active ? const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))] : null,
                ),
                child: Icon(icon,
                    size: 16,
                    color: active
                        ? (dark ? AppColors.primary400 : AppColors.primary)
                        : hover
                            ? (dark ? AppColors.gray300 : AppColors.gray700)
                            : AppColors.gray500),
              );
            },
          ),
        ],
      ]),
    );
  }
}

// ── EmptyState.jsx ───────────────────────────────────────────────────────────

class EmptyAction {
  const EmptyAction({required this.label, required this.onTap, this.icon});

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    this.icon,
    this.description,
    this.search = false,
    this.action,
    this.secondaryAction,
  });

  final IconData? icon;
  final String title;
  final String? description;

  /// variant="search": a grey icon tile instead of the brand-tinted one.
  final bool search;
  final EmptyAction? action;
  final EmptyAction? secondaryAction;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final borderColor = dark ? AppColors.darkBorder : AppColors.gray200;
    return CustomPaint(
      painter: _DashedRRect(color: borderColor),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 64),
        decoration: BoxDecoration(
          color: dark ? AppColors.darkCard.withValues(alpha: .4) : AppColors.gray50.withValues(alpha: .6),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(children: [
          if (icon != null) ...[
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: search ? (dark ? AppColors.darkPage : AppColors.gray100) : null,
                gradient: search
                    ? null
                    : LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: dark
                            ? [AppColors.primary700.withValues(alpha: .3), AppColors.primary700.withValues(alpha: .1)]
                            : const [AppColors.primary50, AppColors.primary100],
                      ),
                boxShadow: search
                    ? null
                    : [BoxShadow(color: AppColors.primary500.withValues(alpha: .1), blurRadius: 24)],
              ),
              child: Icon(icon,
                  size: 28,
                  color: search
                      ? (dark ? AppColors.gray500 : AppColors.gray400)
                      : (dark ? AppColors.primary400 : AppColors.primary)),
            ),
            const SizedBox(height: 20),
          ],
          Text(title,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: dark ? Colors.white : AppColors.gray900)),
          if (description != null) ...[
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 384),
              child: Text(description!,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, height: 1.6, color: dark ? AppColors.gray400 : AppColors.gray500)),
            ),
          ],
          if (action != null || secondaryAction != null) ...[
            const SizedBox(height: 24),
            Wrap(spacing: 12, runSpacing: 12, alignment: WrapAlignment.center, children: [
              if (action != null)
                Hoverable(
                  onTap: action!.onTap,
                  builder: (hover) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                    decoration: BoxDecoration(
                      color: hover ? AppColors.primary700 : AppColors.primary,
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))],
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (action!.icon != null) ...[
                        Icon(action!.icon, size: 16, color: Colors.white),
                        const SizedBox(width: 8),
                      ],
                      Text(action!.label,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white)),
                    ]),
                  ),
                ),
              if (secondaryAction != null)
                Hoverable(
                  onTap: secondaryAction!.onTap,
                  builder: (hover) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                    decoration: BoxDecoration(
                      color: hover ? (dark ? AppColors.darkCard : Colors.white) : null,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: borderColor),
                    ),
                    child: Text(secondaryAction!.label,
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w600, color: dark ? AppColors.gray300 : AppColors.gray700)),
                  ),
                ),
            ]),
          ],
        ]),
      ),
    );
  }
}

class _DashedRRect extends CustomPainter {
  const _DashedRRect({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(16)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 9) {
        canvas.drawPath(metric.extractPath(d, d + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedRRect old) => old.color != color;
}

// ── Breadcrumb.jsx ───────────────────────────────────────────────────────────

class Crumb {
  const Crumb(this.label, [this.path]);

  final String label;

  /// Web path; null for plain text. Opens in-app when native, else on the web.
  final String? path;
}

class Breadcrumb extends StatelessWidget {
  const Breadcrumb({super.key, required this.items});

  /// The trail without "Home", which is always first.
  final List<Crumb> items;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final crumbs = [Crumb('Home'.tr, '/'), ...items];
    final base = dark ? AppColors.gray400 : AppColors.gray600;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
        for (final (i, c) in crumbs.indexed) ...[
          if (i == 0) ...[Icon(LucideIcons.house, size: 12, color: base), const SizedBox(width: 4)],
          if (i == crumbs.length - 1 || c.path == null)
            Text(c.label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: i == crumbs.length - 1 ? FontWeight.w500 : FontWeight.w600,
                  color: i == crumbs.length - 1 ? (dark ? Colors.white : AppColors.gray900) : base,
                ))
          else
            Hoverable(
              onTap: () => c.path == '/' ? context.go('/') : AppLinks.open(context, c.path!),
              builder: (hover) => Text(c.label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: hover ? (dark ? AppColors.primary400 : AppColors.primary700) : base,
                  )),
            ),
          if (i < crumbs.length - 1)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Icon(LucideIcons.chevronRight, size: 16, color: base),
            ),
        ],
      ]),
    );
  }
}
