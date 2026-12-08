import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/pagination.dart';
import '../../../core/widgets/ui_kit.dart';

/// (components)/content-collection/* — the shared list for courses, blog
/// posts, real-estate listings, products and their categories. A page maps
/// its records to [ContentItem]s and hands them over; search, the grid/list
/// switch, pagination and the empty and loading states live here.

enum ChipTone { neutral, brand, success, warning, danger, info, purple }

class ContentChip {
  const ContentChip(this.label, [this.tone = ChipTone.neutral]);
  final String label;
  final ChipTone tone;
}

class ContentMeta {
  const ContentMeta(this.label, [this.icon]);
  final String label;
  final IconData? icon;
}

class ContentPrice {
  const ContentPrice(this.value, [this.original]);
  final String value;
  final String? original;
}

class ContentAction {
  const ContentAction({
    required this.label,
    required this.icon,
    required this.onTap,
    this.danger = false,
    this.busy = false,
  });
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool danger;
  final bool busy;
}

class ContentItem {
  const ContentItem({
    required this.id,
    required this.title,
    this.subtitle,
    this.excerpt,
    this.category,
    this.image,
    this.placeholderIcon,
    this.icon,
    this.status,
    this.badges = const [],
    this.chips = const [],
    this.meta = const [],
    this.price,
    this.date,
    this.actions = const [],
    this.raw,
  });

  final Object id;
  final String title;
  final String? subtitle;
  final String? excerpt;
  final String? category;
  final String? image;
  final IconData? placeholderIcon;

  /// Compact cards show this in the accent tile instead of the monogram.
  final IconData? icon;
  final String? status;
  final List<ContentChip> badges;
  final List<ContentChip> chips;
  final List<ContentMeta> meta;
  final ContentPrice? price;
  final String? date;
  final List<ContentAction> actions;

  /// The page's own record, handed back to onOpen.
  final Object? raw;
}

class ContentFilter {
  const ContentFilter({required this.key, required this.options, required this.value, required this.onChanged});
  final String key;
  final List<FilterOption> options;
  final String value;
  final ValueChanged<String> onChanged;
}

enum ContentVariant { media, compact }

class ContentCollection extends StatefulWidget {
  const ContentCollection({
    super.key,
    required this.items,
    this.loading = false,
    this.filters = const [],
    required this.emptyState,
    this.onClearFilters,
    this.onOpen,
    this.searchPlaceholder = /*tr*/ 'Search…',
    this.perPage = 8,
    this.defaultView = CollectionView.grid,
    this.variant = ContentVariant.media,
    this.toolbarExtra,
    this.cardBuilder,
    this.skeletonBuilder,
  });

  final List<ContentItem> items;
  final bool loading;
  final List<ContentFilter> filters;
  final EmptyState emptyState;
  final VoidCallback? onClearFilters;
  final ValueChanged<ContentItem>? onOpen;
  final String searchPlaceholder;
  final int perPage;
  final CollectionView defaultView;
  final ContentVariant variant;
  final Widget? toolbarExtra;

  /// The web's `card` prop: a custom grid card in place of the built-in one.
  final Widget Function(ContentItem item)? cardBuilder;

  /// The web's `cardSkeleton`: the grid's loading tile when [cardBuilder] is set.
  final WidgetBuilder? skeletonBuilder;

  @override
  State<ContentCollection> createState() => _ContentCollectionState();
}

class _ContentCollectionState extends State<ContentCollection> {
  late CollectionView _view = widget.defaultView;
  String _query = '';
  int _page = 1;

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final searched = q.isEmpty
        ? widget.items
        : widget.items
              .where(
                (i) => [
                  i.title,
                  i.subtitle,
                  i.excerpt,
                  i.category,
                ].whereType<String>().any((f) => f.toLowerCase().contains(q)),
              )
              .toList();
    final lastPage = ((searched.length + widget.perPage - 1) ~/ widget.perPage).clamp(1, 1 << 30);
    final page = _page.clamp(1, lastPage);
    final visible = searched.skip((page - 1) * widget.perPage).take(widget.perPage).toList();
    final filtered =
        q.isNotEmpty || widget.filters.any((f) => f.options.isNotEmpty && f.value != f.options.first.value);
    final dark = context.isDark;

    final Widget body;
    if (widget.loading) {
      body = widget.skeletonBuilder != null && _view == CollectionView.grid
          ? ContentGrid(children: [for (var i = 0; i < widget.perPage; i++) widget.skeletonBuilder!(context)])
          : _Skeleton(view: _view, count: widget.perPage, compact: widget.variant == ContentVariant.compact);
    } else if (searched.isEmpty) {
      body = filtered
          ? EmptyState(
              search: true,
              icon: LucideIcons.searchX,
              title: 'No matches'.tr,
              description:
                  'Nothing here fits the current search and filters. Try a different term or widen the filters.'.tr,
              secondaryAction: widget.onClearFilters == null
                  ? null
                  : EmptyAction(
                      label: 'Clear filters'.tr,
                      onTap: () {
                        setState(() => _query = '');
                        widget.onClearFilters!();
                      },
                    ),
            )
          : widget.emptyState;
    } else if (_view == CollectionView.grid) {
      body = ContentGrid(
        children: [
          for (final item in visible)
            widget.cardBuilder != null
                ? KeyedSubtree(key: ValueKey(item.id), child: widget.cardBuilder!(item))
                : widget.variant == ContentVariant.compact
                ? CompactCard(key: ValueKey(item.id), item: item, onOpen: widget.onOpen)
                : ContentCard(key: ValueKey(item.id), item: item, onOpen: widget.onOpen),
        ],
      );
    } else {
      body = Column(
        children: [
          for (final item in visible)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: ContentRow(
                key: ValueKey(item.id),
                item: item,
                onOpen: widget.onOpen,
                compact: widget.variant == ContentVariant.compact,
              ),
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Toolbar: search left (max-w-xs), filters + extra + view toggle right.
        Padding(
          padding: const EdgeInsets.only(bottom: 40),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 12,
            spacing: 12,
            children: [
              SizedBox(
                width: 320,
                child: SearchField(
                  value: _query,
                  placeholder: widget.searchPlaceholder.tr,
                  onChanged: (v) => setState(() {
                    _query = v;
                    _page = 1;
                  }),
                ),
              ),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final f in widget.filters)
                    FilterPills(
                      options: f.options,
                      value: f.value,
                      onChanged: (v) {
                        f.onChanged(v);
                        setState(() => _page = 1);
                      },
                    ),
                  ?widget.toolbarExtra,
                  ViewToggle(value: _view, onChanged: (v) => setState(() => _view = v)),
                ],
              ),
            ],
          ),
        ),
        body,
        if (!widget.loading && lastPage > 1)
          Padding(
            padding: const EdgeInsets.only(top: 28),
            child: Row(
              children: [
                Text(
                  'Page {page} of {lastPage}'.trf({'page': page, 'lastPage': lastPage}),
                  style: TextStyle(fontSize: 12, color: dark ? AppColors.gray500 : AppColors.gray400),
                ),
                const Spacer(),
                Pagination(
                  page: page,
                  lastPage: lastPage,
                  onChange: (p) => setState(() => _page = p),
                  primaryAccent: true,
                  topMargin: 0,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// `grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4 gap-6`, measured
/// on the content column: three a row on a normal window, four on a wide one.
class ContentGrid extends StatelessWidget {
  const ContentGrid({super.key, required this.children, this.gap = 24});

  final List<Widget> children;
  final double gap;

  static int columnsFor(double width) => width >= 1216 ? 4 : (width >= 720 ? 3 : (width >= 440 ? 2 : 1));

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final columns = columnsFor(box.maxWidth);
      final rows = <Widget>[];
      for (var i = 0; i < children.length; i += columns) {
        if (rows.isNotEmpty) rows.add(SizedBox(height: gap));
        rows.add(
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var c = 0; c < columns; c++) ...[
                  if (c > 0) SizedBox(width: gap),
                  Expanded(child: i + c < children.length ? children[i + c] : const SizedBox()),
                ],
              ],
            ),
          ),
        );
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
    },
  );
}

// ── Chip.jsx / StatusBadge.jsx ───────────────────────────────────────────────

(Color, Color) _chipColors(ChipTone tone, {required bool solid, required bool dark}) {
  if (solid) {
    return switch (tone) {
      ChipTone.neutral =>
        dark ? (const Color(0xB3000000), AppColors.gray100) : (const Color(0xE6FFFFFF), AppColors.gray800),
      ChipTone.brand => (AppColors.primary.withValues(alpha: .9), Colors.white),
      ChipTone.success => (const Color(0xE610B981), Colors.white),
      ChipTone.warning => (const Color(0xE6FBBF24), const Color(0xFF451A03)),
      ChipTone.danger => (const Color(0xE6EF4444), Colors.white),
      ChipTone.info => (const Color(0xE63B82F6), Colors.white),
      ChipTone.purple => (const Color(0xE6A855F7), Colors.white),
    };
  }
  return switch (tone) {
    ChipTone.neutral => dark ? (AppColors.darkPage, AppColors.gray300) : (AppColors.gray100, AppColors.gray600),
    ChipTone.brand =>
      dark ? (const Color(0x4D1D1D67), AppColors.primary300) : (AppColors.primary50, AppColors.primary700),
    ChipTone.success =>
      dark ? (const Color(0x4D064E3B), const Color(0xFF6EE7B7)) : (const Color(0xFFECFDF5), const Color(0xFF047857)),
    ChipTone.warning =>
      dark ? (const Color(0x4D78350F), const Color(0xFFFCD34D)) : (const Color(0xFFFFFBEB), const Color(0xFFB45309)),
    ChipTone.danger =>
      dark ? (const Color(0x4D7F1D1D), const Color(0xFFFCA5A5)) : (const Color(0xFFFEF2F2), const Color(0xFFDC2626)),
    ChipTone.info =>
      dark ? (const Color(0x4D1E3A8A), const Color(0xFF93C5FD)) : (const Color(0xFFEFF6FF), const Color(0xFF1D4ED8)),
    ChipTone.purple =>
      dark ? (const Color(0x4D581C87), const Color(0xFFD8B4FE)) : (const Color(0xFFFAF5FF), const Color(0xFF7E22CE)),
  };
}

class ContentChipView extends StatelessWidget {
  const ContentChipView(this.chip, {super.key, this.solid = false});

  final ContentChip chip;
  final bool solid;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = _chipColors(chip.tone, solid: solid, dark: context.isDark);
    final label = chip.label.isEmpty ? '' : chip.label[0].toUpperCase() + chip.label.substring(1);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg),
      ),
    );
  }
}

class ContentStatusBadge extends StatelessWidget {
  const ContentStatusBadge(this.status, {super.key, this.dot = false});

  final String status;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final key = status.toLowerCase();
    final (
      Color pillBg,
      Color pillFg,
      Color dotColor,
      Color textColor,
    ) = key.contains('publish') || key == 'active' || key == 'live'
        ? (
            dark ? const Color(0x66064E3B) : const Color(0xFFD1FAE5),
            dark ? const Color(0xFF6EE7B7) : const Color(0xFF047857),
            const Color(0xFF10B981),
            dark ? const Color(0xFF34D399) : const Color(0xFF059669),
          )
        : key.contains('draft')
        ? (
            dark ? const Color(0x6678350F) : const Color(0xFFFEF3C7),
            dark ? const Color(0xFFFCD34D) : const Color(0xFFB45309),
            const Color(0xFFF59E0B),
            dark ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
          )
        : (
            dark ? AppColors.gray800 : AppColors.gray100,
            dark ? AppColors.gray300 : AppColors.gray600,
            AppColors.gray400,
            dark ? AppColors.gray400 : AppColors.gray500,
          );
    if (dot) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              status.tr,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: textColor),
            ),
          ),
        ],
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: pillBg, borderRadius: BorderRadius.circular(999)),
      child: Text(
        status.tr,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: pillFg),
      ),
    );
  }
}

// ── ContentCard.jsx helpers ──────────────────────────────────────────────────

class MetaRow extends StatelessWidget {
  const MetaRow({super.key, required this.meta});

  final List<ContentMeta> meta;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Wrap(
      spacing: 16,
      runSpacing: 6,
      children: [
        for (final m in meta)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (m.icon != null) ...[
                Icon(m.icon, size: 14, color: dark ? AppColors.gray500 : AppColors.gray400),
                const SizedBox(width: 6),
              ],
              Text(m.label, style: TextStyle(fontSize: 12, color: dark ? AppColors.gray400 : AppColors.gray500)),
            ],
          ),
      ],
    );
  }
}

class PriceView extends StatelessWidget {
  const PriceView(this.price, {super.key});

  final ContentPrice price;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          price.value,
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: dark ? Colors.white : AppColors.gray900),
        ),
        if (price.original != null) ...[
          const SizedBox(width: 6),
          Text(
            price.original!,
            style: TextStyle(
              fontSize: 12,
              decoration: TextDecoration.lineThrough,
              color: dark ? AppColors.gray500 : AppColors.gray400,
            ),
          ),
        ],
      ],
    );
  }
}

class CardActions extends StatelessWidget {
  const CardActions({super.key, required this.actions});

  final List<ContentAction> actions;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, a) in actions.indexed) ...[
          if (i > 0) const SizedBox(width: 4),
          Hoverable(
            tooltip: a.label,
            onTap: a.busy ? null : a.onTap,
            builder: (hover) {
              final Color bg;
              final Color fg;
              if (!hover || a.busy) {
                bg = Colors.transparent;
                fg = AppColors.gray400;
              } else if (a.danger) {
                bg = dark ? const Color(0x337F1D1D) : const Color(0xFFFEF2F2);
                fg = dark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
              } else {
                bg = dark ? const Color(0x331D1D67) : AppColors.primary50;
                fg = dark ? AppColors.primary400 : AppColors.primary;
              }
              return Opacity(
                opacity: a.busy ? .4 : 1,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
                  child: a.busy
                      ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
                      : Icon(a.icon, size: 16, color: fg),
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}

/// `group hover:-translate-y-1 hover:border-primary-200 hover:shadow-lg` card shell.
class _LiftCard extends StatelessWidget {
  const _LiftCard({required this.builder, this.onTap});

  final Widget Function(bool hover) builder;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: onTap,
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(0, hover ? -4 : 0, 0),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: dark ? AppColors.darkCard : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: hover
                ? (dark ? const Color(0x991D1D67) : AppColors.primary200)
                : (dark ? AppColors.darkBorder : AppColors.gray200),
          ),
          boxShadow: hover
              ? const [
                  BoxShadow(color: Color(0x0D1D1D67), blurRadius: 15, offset: Offset(0, 10), spreadRadius: -3),
                  BoxShadow(color: Color(0x0D1D1D67), blurRadius: 6, offset: Offset(0, 4), spreadRadius: -4),
                ]
              : null,
        ),
        child: builder(hover),
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text, {required this.hover, this.maxLines = 2, this.size = 15});

  final String text;
  final bool hover;
  final int maxLines;
  final double size;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Text(
      text,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: size,
        height: 1.375,
        fontWeight: FontWeight.w600,
        color: hover ? (dark ? AppColors.primary400 : AppColors.primary) : (dark ? Colors.white : AppColors.gray900),
      ),
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover({required this.item, required this.hover, this.iconSize = 28});

  final ContentItem item;
  final bool hover;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final placeholder = Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark ? const [AppColors.darkPage, AppColors.darkCard] : const [AppColors.gray50, AppColors.gray100],
        ),
      ),
      alignment: Alignment.center,
      child: Icon(
        item.placeholderIcon ?? LucideIcons.imageOff,
        size: iconSize,
        color: dark ? AppColors.gray600 : AppColors.gray300,
      ),
    );
    if (item.image == null || item.image!.isEmpty) return placeholder;
    return AnimatedScale(
      scale: hover ? 1.05 : 1,
      duration: const Duration(milliseconds: 500),
      child: CachedNetworkImage(
        imageUrl: item.image!,
        fit: BoxFit.cover,
        placeholder: (_, _) => placeholder,
        errorWidget: (_, _, _) => placeholder,
      ),
    );
  }
}

/// ContentCard.jsx: 16:10 cover with badges over a scrim, then the body.
class ContentCard extends StatelessWidget {
  const ContentCard({super.key, required this.item, this.onOpen});

  final ContentItem item;
  final ValueChanged<ContentItem>? onOpen;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return _LiftCard(
      onTap: onOpen == null ? null : () => onOpen!(item),
      builder: (hover) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 16 / 10,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(
                  color: dark ? AppColors.darkPage : AppColors.gray100,
                  child: ClipRect(
                    child: _Cover(item: item, hover: hover),
                  ),
                ),
                const Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: 80,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x59000000), Color(0x00000000)],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 12,
                  right: 12,
                  top: 12,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (item.status != null) ContentStatusBadge(item.status!),
                      const Spacer(),
                      if (item.badges.isNotEmpty)
                        Flexible(
                          child: Wrap(
                            alignment: WrapAlignment.end,
                            spacing: 6,
                            runSpacing: 6,
                            children: [for (final b in item.badges) ContentChipView(b, solid: true)],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (item.category != null) ...[
                    Text(
                      item.category!.toUpperCase(),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: .55,
                        color: dark ? AppColors.primary400 : AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  _Title(item.title, hover: hover),
                  if (item.subtitle != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      item.subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: dark ? AppColors.gray500 : AppColors.gray400),
                    ),
                  ],
                  if (item.chips.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(spacing: 6, runSpacing: 6, children: [for (final c in item.chips) ContentChipView(c)]),
                  ],
                  if (item.excerpt != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      item.excerpt!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, height: 1.6, color: dark ? AppColors.gray400 : AppColors.gray500),
                    ),
                  ],
                  if (item.meta.isNotEmpty) ...[const SizedBox(height: 12), MetaRow(meta: item.meta)],
                  const Spacer(),
                  Container(
                    margin: const EdgeInsets.only(top: 16),
                    padding: const EdgeInsets.only(top: 16),
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: dark ? AppColors.darkBorder : AppColors.gray100)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (item.price != null) PriceView(item.price!),
                              if (item.date != null)
                                Text(
                                  item.date!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 12, color: dark ? AppColors.gray500 : AppColors.gray400),
                                ),
                            ],
                          ),
                        ),
                        if (item.actions.isNotEmpty) CardActions(actions: item.actions),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// CompactCard.jsx: monogram or icon tile, title, status dot, excerpt, chips.
const _accents = [
  ((AppColors.primary50, AppColors.primary700), (Color(0x4D1D1D67), AppColors.primary300)),
  ((Color(0xFFECFDF5), Color(0xFF047857)), (Color(0x4D064E3B), Color(0xFF6EE7B7))),
  ((Color(0xFFFFFBEB), Color(0xFFB45309)), (Color(0x4D78350F), Color(0xFFFCD34D))),
  ((Color(0xFFFAF5FF), Color(0xFF7E22CE)), (Color(0x4D581C87), Color(0xFFD8B4FE))),
  ((Color(0xFFEFF6FF), Color(0xFF1D4ED8)), (Color(0x4D1E3A8A), Color(0xFF93C5FD))),
  ((Color(0xFFFFF1F2), Color(0xFFBE123C)), (Color(0x4D881337), Color(0xFFFDA4AF))),
];

(Color, Color) accentFor(String text, bool dark) {
  final sum = text.codeUnits.fold<int>(0, (a, b) => a + b);
  final (light, darkPair) = _accents[sum % _accents.length];
  return dark ? darkPair : light;
}

String monogram(String text) {
  final words = text.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2);
  final s = words.map((w) => w[0]).join().toUpperCase();
  return s.isEmpty ? '?' : s;
}

class CompactCard extends StatelessWidget {
  const CompactCard({super.key, required this.item, this.onOpen});

  final ContentItem item;
  final ValueChanged<ContentItem>? onOpen;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final (bg, fg) = accentFor(item.title, dark);
    return _LiftCard(
      onTap: onOpen == null ? null : () => onOpen!(item),
      builder: (hover) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
                  child: item.icon != null
                      ? Icon(item.icon, size: 20, color: fg)
                      : Text(
                          monogram(item.title),
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: fg),
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Title(item.title, hover: hover, maxLines: 1),
                      if (item.subtitle != null)
                        Text(
                          item.subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: dark ? AppColors.gray500 : AppColors.gray400),
                        ),
                    ],
                  ),
                ),
                if (item.status != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4, left: 8),
                    child: ContentStatusBadge(item.status!, dot: true),
                  ),
              ],
            ),
            if (item.excerpt != null) ...[
              const SizedBox(height: 16),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40),
                child: Text(
                  item.excerpt!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, height: 1.6, color: dark ? AppColors.gray400 : AppColors.gray500),
                ),
              ),
            ],
            if (item.chips.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 6, runSpacing: 6, children: [for (final c in item.chips) ContentChipView(c)]),
            ],
            if (item.meta.isNotEmpty) ...[const SizedBox(height: 12), MetaRow(meta: item.meta)],
            const Spacer(),
            Container(
              margin: const EdgeInsets.only(top: 16),
              padding: const EdgeInsets.only(top: 16),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: dark ? AppColors.darkBorder : AppColors.gray100)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      item.date ?? '',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: dark ? AppColors.gray500 : AppColors.gray400),
                    ),
                  ),
                  if (item.actions.isNotEmpty) CardActions(actions: item.actions),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// ContentRow.jsx: the list-view line.
class ContentRow extends StatelessWidget {
  const ContentRow({super.key, required this.item, this.onOpen, this.compact = false});

  final ContentItem item;
  final ValueChanged<ContentItem>? onOpen;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: onOpen == null ? null : () => onOpen!(item),
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: dark ? AppColors.darkCard : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: hover
                ? (dark ? const Color(0x991D1D67) : AppColors.primary200)
                : (dark ? AppColors.darkBorder : AppColors.gray200),
          ),
          boxShadow: hover ? const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))] : null,
        ),
        child: LayoutBuilder(
          builder: (context, box) {
            final w = box.maxWidth;
            return Row(
              children: [
                if (compact)
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: dark ? const Color(0x4D1D1D67) : AppColors.primary50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      monogram(item.title),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: dark ? AppColors.primary300 : AppColors.primary700,
                      ),
                    ),
                  )
                else
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      width: 80,
                      height: 56,
                      child: ColoredBox(
                        color: dark ? AppColors.darkPage : AppColors.gray100,
                        child: _Cover(item: item, hover: false, iconSize: 20),
                      ),
                    ),
                  ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(child: _Title(item.title, hover: hover, maxLines: 1, size: 14)),
                          for (final b in item.badges) ...[const SizedBox(width: 8), ContentChipView(b)],
                        ],
                      ),
                      if (item.subtitle != null || item.excerpt != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          item.subtitle ?? item.excerpt!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: dark ? AppColors.gray400 : AppColors.gray500),
                        ),
                      ],
                    ],
                  ),
                ),
                if (item.price != null && w >= 700) ...[
                  const SizedBox(width: 16),
                  SizedBox(width: 112, child: PriceView(item.price!)),
                ],
                if (item.status != null && w >= 420) ...[
                  const SizedBox(width: 16),
                  SizedBox(width: 112, child: ContentStatusBadge(item.status!, dot: true)),
                ],
                if (w >= 560) ...[
                  const SizedBox(width: 16),
                  SizedBox(
                    width: 112,
                    child: Text(
                      item.date ?? '',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: dark ? AppColors.gray500 : AppColors.gray400),
                    ),
                  ),
                ],
                if (item.actions.isNotEmpty) ...[const SizedBox(width: 16), CardActions(actions: item.actions)],
              ],
            );
          },
        ),
      ),
    );
  }
}

// ── ContentSkeleton.jsx ──────────────────────────────────────────────────────

/// `animate-pulse`: opacity 1 → .5 → 1 every 2 s.
class Pulse extends StatefulWidget {
  const Pulse({super.key, required this.child});

  final Widget child;

  @override
  State<Pulse> createState() => _PulseState();
}

class _PulseState extends State<Pulse> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, child) {
      final t = _c.value;
      final o = t < .5 ? 1 - t : t;
      return Opacity(opacity: o, child: child);
    },
    child: widget.child,
  );
}

class _Skeleton extends StatelessWidget {
  const _Skeleton({required this.view, required this.count, required this.compact});

  final CollectionView view;
  final int count;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final strong = dark ? AppColors.darkPage : AppColors.gray200;
    final soft = dark ? AppColors.darkPage.withValues(alpha: .6) : AppColors.gray100;
    final faint = dark ? AppColors.darkPage.withValues(alpha: .4) : AppColors.gray50;
    final card = BoxDecoration(
      color: dark ? AppColors.darkCard : Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: dark ? AppColors.darkBorder : AppColors.gray200),
    );
    Widget bar(double f, double h, Color c) => FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: f,
      child: Container(
        height: h,
        decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(4)),
      ),
    );

    if (view == CollectionView.list) {
      return Pulse(
        child: Column(
          children: [
            for (var i = 0; i < count; i++)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: card.copyWith(borderRadius: BorderRadius.circular(12)),
                child: Row(
                  children: [
                    Container(
                      width: compact ? 44 : 80,
                      height: compact ? 44 : 56,
                      decoration: BoxDecoration(color: strong, borderRadius: BorderRadius.circular(8)),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [bar(1 / 3, 14, strong), const SizedBox(height: 8), bar(2 / 3, 12, soft)],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    }
    return Pulse(
      child: ContentGrid(
        children: [
          for (var i = 0; i < count; i++)
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: card,
              child: compact
                  ? Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(color: strong, borderRadius: BorderRadius.circular(12)),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [bar(2 / 3, 14, strong), const SizedBox(height: 8), bar(1 / 3, 10, soft)],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          bar(1, 12, soft),
                          const SizedBox(height: 8),
                          bar(.8, 12, soft),
                          const SizedBox(height: 16),
                          bar(1, 32, faint),
                        ],
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AspectRatio(
                          aspectRatio: 16 / 10,
                          child: ColoredBox(color: strong),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              bar(.8, 14, strong),
                              const SizedBox(height: 12),
                              bar(1, 12, soft),
                              const SizedBox(height: 12),
                              bar(2 / 3, 12, soft),
                              const SizedBox(height: 12),
                              bar(1, 32, faint),
                            ],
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
