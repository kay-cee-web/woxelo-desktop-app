import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/pagination.dart';
import '../../../core/widgets/popover.dart';
import '../../../core/widgets/tw_breakpoints.dart';
import '../../content/blog/blog_html.dart' show stripHtml;
import '../../projects/widgets/react_project_card.dart' show Tw, twText;
import 'email_api.dart';
import 'email_widgets.dart';

/// (components)/Overview/DataTable.jsx as the Email Marketing pages use it:
/// client-side search, filters, sort and pagination over [data]; a grid view
/// (the default) of DefaultGridCard and a list view with row checkboxes and
/// the "⋯" row-actions menu.

class EmailColumn {
  const EmailColumn({required this.key, required this.label, this.sortable = false, this.render});

  final String key;
  final String label;
  final bool sortable;
  final Widget Function(EmailRow row)? render;
}

class EmailRowAction {
  const EmailRowAction(this.label, this.onTap, {this.labelOf, this.hidden});

  final String label;
  final void Function(EmailRow row) onTap;

  /// DataTable's `label: (row) => …`: a per-row label.
  final String Function(EmailRow row)? labelOf;

  /// DataTable's `hidden: (row) => …`: leaves the action out for that row.
  final bool Function(EmailRow row)? hidden;

  String labelFor(EmailRow row) => labelOf?.call(row) ?? label;
  bool shownFor(EmailRow row) => !(hidden?.call(row) ?? false);
}

class EmailTableFilter {
  const EmailTableFilter({required this.key, required this.label, required this.options});

  final String key;
  final String label;

  /// (label, value).
  final List<(String, String)> options;
}

enum _View { grid, list }

class EmailDataTable extends StatefulWidget {
  const EmailDataTable({
    super.key,
    required this.columns,
    required this.data,
    this.title = '',
    this.filters = const [],
    this.rowActions = const [],
    this.onSelectionChange,
    this.shouldHaveHeader = true,
    this.listByDefault = false,
    this.showViewToggle = true,
  });

  final List<EmailColumn> columns;

  /// Selection resets whenever this list is replaced (the web's `[data]`
  /// effect), so pass the same instance across rebuilds.
  final List<EmailRow> data;
  final String title;
  final List<EmailTableFilter> filters;
  final List<EmailRowAction> rowActions;

  /// Ids of the checked rows (falsy ids dropped).
  final ValueChanged<List<Object>>? onSelectionChange;
  final bool shouldHaveHeader;

  /// `defaultView="list"`: open in the table view instead of the grid.
  final bool listByDefault;

  /// `showViewToggle={false}`: no grid/list switch (the page has its own).
  final bool showViewToggle;

  @override
  State<EmailDataTable> createState() => _EmailDataTableState();
}

class _EmailDataTableState extends State<EmailDataTable> {
  static const _perPageOptions = [5, 10, 25, 50];

  int _page = 1;
  int _perPage = 10;
  final _search = TextEditingController();
  String? _sortKey;
  bool _asc = true;
  List<int> _selected = [];
  final Map<String, String?> _activeFilters = {};
  late _View _view = widget.listByDefault ? _View.list : _View.grid;
  int? _hoverRow;

  @override
  void initState() {
    super.initState();
    _notifyLater(const []);
  }

  @override
  void didUpdateWidget(EmailDataTable old) {
    super.didUpdateWidget(old);
    if (!identical(old.data, widget.data)) {
      _selected = [];
      _notifyLater(const []);
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _notifyLater(List<Object> ids) {
    if (widget.onSelectionChange == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onSelectionChange?.call(ids);
    });
  }

  // ── Data pipeline ──────────────────────────────────────────────────────────

  List<EmailRow> get _filtered {
    var rows = [...widget.data];
    final term = _search.text.toLowerCase();
    if (term.isNotEmpty) {
      rows = rows
          .where((row) => widget.columns.any((c) {
                final v = row[c.key];
                return v != null && jsToString(v).toLowerCase().contains(term);
              }))
          .toList();
    }
    _activeFilters.forEach((key, value) {
      if (value != null && value.isNotEmpty) {
        // `row[filterKey] === filterValue`
        rows = rows.where((row) => row[key] is String && row[key] == value).toList();
      }
    });
    return rows;
  }

  /// `a < b` / `a > b` the way JS compares mixed values.
  static int _compare(Object? a, Object? b) {
    if (a == null || b == null) return 0;
    if (a is num && b is num) return a.compareTo(b);
    if (a is String && b is String) return a.compareTo(b);
    final na = a is num ? a : num.tryParse('$a');
    final nb = b is num ? b : num.tryParse('$b');
    if (na == null || nb == null) return 0;
    return na.compareTo(nb);
  }

  List<EmailRow> _sorted(List<EmailRow> rows) {
    final key = _sortKey;
    if (key == null) return rows;
    final indexed = rows.indexed.toList();
    indexed.sort((x, y) {
      final c = _compare(x.$2[key], y.$2[key]);
      if (c != 0) return _asc ? c : -c;
      return x.$1.compareTo(y.$1); // stable, like Array.prototype.sort
    });
    return [for (final e in indexed) e.$2];
  }

  void _sort(String key) => setState(() {
        _asc = !(_sortKey == key && _asc);
        _sortKey = key;
      });

  List<Object> _idsOf(List<EmailRow> page, Iterable<int> indices) => [
        for (final i in indices)
          if (i < page.length && jsTruthy(page[i]['id'])) page[i]['id'] as Object,
      ];

  void _selectAll(bool checked, List<EmailRow> page) {
    setState(() => _selected = checked ? [for (var i = 0; i < page.length; i++) i] : []);
    widget.onSelectionChange?.call(checked ? _idsOf(page, _selected) : const []);
  }

  void _selectRow(int index, List<EmailRow> page) {
    setState(() => _selected = _selected.contains(index) ? _selected.where((i) => i != index).toList() : [..._selected, index]);
    widget.onSelectionChange?.call(_idsOf(page, _selected));
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final border = dark ? Tw.darkBorder : Tw.gray200;
    final sorted = _sorted(_filtered);
    final start = (_page - 1) * _perPage;
    final page = start >= sorted.length ? <EmailRow>[] : sorted.sublist(start, (start + _perPage).clamp(0, sorted.length));
    final totalPages = (sorted.length / _perPage).ceil();

    return EmailTableBox(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.shouldHaveHeader)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: border))),
            child: Row(children: [
              Expanded(
                child: Text(widget.title, style: twText(16, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
              ),
              if (widget.showViewToggle) _viewToggle(dark),
            ]),
          ),
        if (widget.filters.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: border))),
            child: Wrap(spacing: 12, runSpacing: 12, children: [for (final f in widget.filters) _FilterDropdown(
              filter: f,
              onPick: (v) => setState(() => _activeFilters[f.key] = v),
            )]),
          ),
        // Controls bar
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: border))),
          child: Row(children: [
            EmailSelect(
              value: '$_perPage',
              width: 72,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              radius: 6,
              darkBorder: Tw.darkBorder,
              darkBg: Tw.darkBg,
              ringWidth: 3,
              options: [for (final o in _perPageOptions) EmailOption('$o', '$o')],
              onChanged: (v) => setState(() {
                _perPage = int.parse(v);
                _page = 1;
              }),
            ),
            const SizedBox(width: 8),
            Text('entries per page'.tr, style: twText(14, color: dark ? Tw.gray400 : Tw.gray600)),
            const Spacer(),
            Text('Search:'.tr, style: twText(14, color: dark ? Tw.gray400 : Tw.gray600)),
            const SizedBox(width: 8),
            EmailInput(
              controller: _search,
              width: 256,
              placeholder: 'Search...'.tr,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              darkBorder: Tw.darkBorder,
              darkBg: Tw.darkBg,
              onChanged: (_) => setState(() {}),
            ),
            if (!widget.shouldHaveHeader && widget.showViewToggle) ...[const SizedBox(width: 12), _viewToggle(dark)],
          ]),
        ),
        if (_view == _View.grid) _grid(context, page) else _table(context, page),
        // Pagination
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: border))),
          child: Row(children: [
            Expanded(
              child: Text(
                'Showing {start} to {end} of {total} entries'.trf({
                  'start': start + 1,
                  'end': (_page * _perPage).clamp(0, sorted.length),
                  'total': sorted.length,
                }),
                style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray400 : Tw.gray700),
              ),
            ),
            Pagination(
              page: _page,
              lastPage: totalPages,
              primaryAccent: true,
              topMargin: 0,
              onChange: (p) => setState(() => _page = p),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _viewToggle(bool dark) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: dark ? Tw.darkBg : Tw.gray100,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (view, icon, title) in [
            (_View.grid, LucideIcons.grid3x3, 'Grid view'.tr),
            (_View.list, LucideIcons.list, 'List view'.tr),
          ]) ...[
            if (view == _View.list) const SizedBox(width: 4),
            Hoverable(
              tooltip: title,
              onTap: () => setState(() => _view = view),
              builder: (hover) {
                final active = _view == view;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: active ? (dark ? Tw.darkCard : Tw.white) : null,
                    borderRadius: BorderRadius.circular(4),
                    boxShadow: active ? Tw.shadowSm : null,
                  ),
                  child: Icon(icon,
                      size: 16,
                      color: active
                          ? (dark ? Tw.primary400 : Tw.primary600)
                          : hover
                              ? (dark ? Tw.gray200 : Tw.gray700)
                              : (dark ? Tw.gray400 : Tw.gray500)),
                );
              },
            ),
          ],
        ]),
      );

  // ── Grid view ──────────────────────────────────────────────────────────────

  Widget _grid(BuildContext context, List<EmailRow> page) {
    final cols = twColumns(context, md: 2, lg: 4);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: LayoutBuilder(builder: (context, box) {
        // The card body's width (card minus p-4), for `max-w-[60%]` values;
        // the rows below measure intrinsically, where LayoutBuilder can't go.
        final body = (box.maxWidth - 16 * (cols - 1)) / cols - 32;
        final rows = <Widget>[];
        for (var i = 0; i < page.length; i += cols) {
          if (rows.isNotEmpty) rows.add(const SizedBox(height: 16));
          rows.add(IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var c = 0; c < cols; c++) ...[
                if (c > 0) const SizedBox(width: 16),
                Expanded(
                  child: i + c < page.length
                      ? _GridCard(
                          row: page[i + c],
                          columns: widget.columns,
                          rowActions: widget.rowActions,
                          valueMaxWidth: body * .6,
                        )
                      : const SizedBox(),
                ),
              ],
            ]),
          ));
        }
        return Column(children: rows);
      }),
    );
  }

  // ── List view ──────────────────────────────────────────────────────────────

  Widget _table(BuildContext context, List<EmailRow> page) {
    final dark = context.isDark;
    final hasActions = widget.rowActions.isNotEmpty;
    final allChecked = _selected.length == page.length && page.isNotEmpty;
    final columnCount = widget.columns.length + 1 + (hasActions ? 1 : 0);

    Widget cell(int? row, Widget child, {EdgeInsets padding = const EdgeInsets.symmetric(horizontal: 8, vertical: 16)}) {
      final body = Container(padding: padding, alignment: Alignment.centerLeft, child: child);
      if (row == null) return body;
      return MouseRegion(
        onEnter: (_) => setState(() => _hoverRow = row),
        onExit: (_) {
          if (_hoverRow == row) setState(() => _hoverRow = null);
        },
        child: body,
      );
    }

    final headerStyle = twText(12, weight: FontWeight.w700, color: dark ? Tw.gray300 : Tw.gray700);
    final header = TableRow(
      decoration: BoxDecoration(color: dark ? Tw.darkBg : Tw.gray50),
      children: [
        cell(null, EmailCheckbox(value: allChecked, tooltip: 'Select all'.tr, onChanged: (v) => _selectAll(v, page)),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12)),
        for (final c in widget.columns)
          c.sortable
              ? Hoverable(
                  onTap: () => _sort(c.key),
                  builder: (hover) => Container(
                    color: hover ? (dark ? Tw.gray700 : Tw.gray100) : null,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    alignment: Alignment.centerLeft,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(c.label.toUpperCase(), style: headerStyle),
                      if (_sortKey == c.key) ...[
                        const SizedBox(width: 8),
                        Icon(_asc ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 16, color: headerStyle.color),
                      ],
                    ]),
                  ),
                )
              : cell(null, Text(c.label.toUpperCase(), style: headerStyle),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
        if (hasActions)
          cell(
              null,
              Text('ACTIONS'.tr,
                  style: twText(12, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray700)
                      .copyWith(letterSpacing: 0.6)),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12)),
      ],
    );

    final cellStyle = twText(14, color: dark ? Tw.white : Tw.gray900);
    final body = [
      for (final (i, row) in page.indexed)
        TableRow(
          decoration: BoxDecoration(
            color: _hoverRow == i ? (dark ? Tw.gray800 : Tw.gray50) : (dark ? Tw.darkBg : null),
            border: i == 0 ? null : Border(top: BorderSide(color: dark ? Tw.darkBorder : Tw.gray200)),
          ),
          children: [
            cell(i, EmailCheckbox(value: _selected.contains(i), onChanged: (_) => _selectRow(i, page)),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16)),
            for (final c in widget.columns)
              cell(i, DefaultTextStyle.merge(style: cellStyle, child: c.render?.call(row) ?? Text(jsText(row[c.key])))),
            if (hasActions)
              cell(
                i,
                _RowActionsMenu(row: row, actions: widget.rowActions, iconSize: 20, tableStyle: true),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              ),
          ],
        ),
    ];

    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: box.maxWidth),
          child: Table(
            defaultColumnWidth: const IntrinsicColumnWidth(flex: 1),
            columnWidths: {for (var i = 0; i < columnCount; i++) i: const IntrinsicColumnWidth(flex: 1)},
            defaultVerticalAlignment: TableCellVerticalAlignment.intrinsicHeight,
            children: [header, ...body],
          ),
        ),
      ),
    );
  }
}

// ── Filter dropdown ──────────────────────────────────────────────────────────

/// `px-4 py-2 bg-gray-100 rounded-full text-sm font-medium` pill with a
/// `w-48` menu: "All" then the options.
class _FilterDropdown extends StatefulWidget {
  const _FilterDropdown({required this.filter, required this.onPick});

  final EmailTableFilter filter;
  final ValueChanged<String?> onPick;

  @override
  State<_FilterDropdown> createState() => _FilterDropdownState();
}

class _FilterDropdownState extends State<_FilterDropdown> {
  final _popover = GlobalKey<PopoverState>();

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final text = dark ? Tw.gray200 : Tw.gray900;
    return Popover(
      key: _popover,
      offset: const Offset(0, 8),
      anchor: (context, toggle, open) => KeyboardTrigger(
        popover: _popover,
        builder: (hover, focused) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: hover ? (dark ? Tw.gray700 : Tw.gray200) : (dark ? Tw.darkBg : Tw.gray100),
            borderRadius: BorderRadius.circular(999),
            boxShadow: focused ? const [BoxShadow(color: Tw.primary500, spreadRadius: 2)] : null,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(widget.filter.label,
                style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700)),
            const SizedBox(width: 8),
            Icon(LucideIcons.chevronDown, size: 16, color: dark ? Tw.gray300 : Tw.gray700),
          ]),
        ),
      ),
      panel: (context, close) {
        final all = MenuEntry(label: 'All'.tr, onSelect: () => widget.onPick(null));
        return PopoverCard(
        width: 192,
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
        child: MenuList(
          close: close,
          entries: [
            all,
            for (final (label, value) in widget.filter.options) MenuEntry(label: label, onSelect: () => widget.onPick(value)),
          ],
          itemBuilder: (context, e, highlighted) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              // "All" is `hover:bg-gray-50` and square; the options are
              // `rounded-lg hover:bg-gray-100`.
              color: highlighted
                  ? (dark ? Tw.darkBg : (identical(e, all) ? Tw.gray50 : Tw.gray100))
                  : null,
              borderRadius: BorderRadius.circular(identical(e, all) ? 0 : 8),
            ),
            child: Text(e.label, style: twText(14, color: text)),
          ),
        ),
        );
      },
    );
  }
}

// ── Row actions ──────────────────────────────────────────────────────────────

/// The "⋯" button and its `w-48 rounded-xl shadow-lg py-2` menu.
class _RowActionsMenu extends StatefulWidget {
  const _RowActionsMenu({required this.row, required this.actions, required this.iconSize, this.tableStyle = false});

  final EmailRow row;
  final List<EmailRowAction> actions;
  final double iconSize;

  /// List view: `p-1 rounded` and gray-600; grid card: `rounded-lg` gray-400.
  final bool tableStyle;

  @override
  State<_RowActionsMenu> createState() => _RowActionsMenuState();
}

class _RowActionsMenuState extends State<_RowActionsMenu> {
  final _popover = GlobalKey<PopoverState>();

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Popover(
      key: _popover,
      targetAnchor: Alignment.bottomRight,
      followerAnchor: Alignment.topRight,
      offset: const Offset(0, 4),
      anchor: (context, toggle, open) => KeyboardTrigger(
        popover: _popover,
        tooltip: 'Actions'.tr,
        builder: (hover, focused) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: hover || open ? (dark ? Tw.darkBg : Tw.gray100) : null,
            borderRadius: BorderRadius.circular(widget.tableStyle ? 4 : 8),
            boxShadow: focused ? const [BoxShadow(color: Tw.primary500, spreadRadius: 2)] : null,
          ),
          child: Icon(LucideIcons.ellipsis,
              size: widget.iconSize,
              color: widget.tableStyle ? (dark ? Tw.gray400 : Tw.gray600) : (dark ? Tw.gray500 : Tw.gray400)),
        ),
      ),
      panel: (context, close) => PopoverCard(
        width: 192,
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: MenuList(
          close: close,
          entries: [
            for (final a in widget.actions)
              if (a.shownFor(widget.row)) MenuEntry(label: a.labelFor(widget.row), onSelect: () => a.onTap(widget.row)),
          ],
          itemBuilder: (context, e, highlighted) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: highlighted ? (dark ? Tw.darkBg : Tw.gray50) : null,
            child: Text(e.label, style: twText(14, color: dark ? Tw.white : Tw.gray900)),
          ),
        ),
      ),
    );
  }
}

// ── DefaultGridCard ──────────────────────────────────────────────────────────

const _excludedKeys = {
  'actions', 'image', 'photo', 'avatar', 'thumbnail', 'feature_image_url', //
  'name', 'title', 'sku', 'code', 'subtitle',
  'description', 'desc', 'summary', 'content',
  'descriptionPreview', 'contentPreview',
  'price', 'amount', 'cost', 'discount', 'currency',
  'dateCreated', 'date', 'created_at', 'status', 'label',
  'productDetails', 'productPrice',
  'nameAndWebsite', 'websiteUrl', 'preview', 'website',
};

Object? _firstTruthy(EmailRow row, List<String> keys) {
  for (final k in keys) {
    if (jsTruthy(row[k])) return row[k];
  }
  return null;
}

class _GridCard extends StatelessWidget {
  const _GridCard({required this.row, required this.columns, required this.rowActions, required this.valueMaxWidth});

  final EmailRow row;
  final List<EmailColumn> columns;
  final List<EmailRowAction> rowActions;
  final double valueMaxWidth;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final imageUrl = _firstTruthy(row, const ['image', 'photo', 'avatar', 'thumbnail', 'feature_image_url']);
    final statusVal = _firstTruthy(row, const ['status', 'Status']);
    final labelVal = _firstTruthy(row, const ['label', 'Label', 'tag', 'category']);
    final titleVal = _firstTruthy(row, ['name', 'title']) ?? (columns.isEmpty ? null : row[columns.first.key]);
    final subtitleVal = _firstTruthy(row, const ['sku', 'code', 'subtitle']);
    final descriptionHtml = _firstTruthy(row, const ['description', 'content', 'desc', 'summary']);
    final priceVal = _firstTruthy(row, const ['price', 'amount', 'cost']);
    final discountVal = row['discount'];
    final currencyVal = jsText(_firstTruthy(row, const ['currency']) ?? '');
    final dateVal = _firstTruthy(row, const ['dateCreated', 'date', 'created_at']);
    final actionsCol = columns.where((c) => c.key == 'actions').firstOrNull;
    final displayCols = columns.where((c) => !_excludedKeys.contains(c.key)).toList();
    final (statusBg, statusFg) = statusPillColors(statusVal, dark);
    final (labelBg, labelFg) = switch (jsText(labelVal)) {
      'Featured' => dark ? (tw(const Color(0xFF581C87), .6), Ec.purple400) : (const Color(0xFFF3E8FF), const Color(0xFF7E22CE)),
      'New' => dark ? (tw(Tw.blue900, .6), Tw.blue300) : (Ec.blue100, Tw.blue700),
      'Sale' => dark ? (tw(Tw.red900, .6), Tw.red300) : (Ec.red100, Tw.red600),
      _ => dark ? (Tw.gray800, Tw.gray300) : (Tw.gray100, Tw.gray600),
    };
    final mutedSmall = dark ? Tw.gray500 : Tw.gray400;

    return Hoverable(
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        transform: Matrix4.translationValues(0, hover ? -2 : 0, 0),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: dark ? Tw.darkCard : Tw.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
          boxShadow: hover ? Tw.shadowMd : null,
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Image
          Container(
            height: 160,
            color: dark ? Tw.gray800 : Tw.gray100,
            child: Stack(fit: StackFit.expand, children: [
              if (imageUrl != null)
                Image.network('$imageUrl',
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink())
              else
                Center(child: Icon(LucideIcons.grid3x3, size: 32, color: dark ? Tw.gray600 : Tw.gray300)),
              if (statusVal != null)
                Positioned(
                  top: 10,
                  left: 10,
                  child: _CornerPill(text: jsText(statusVal), bg: statusBg, fg: statusFg),
                ),
              if (labelVal != null && labelVal != '—')
                Positioned(top: 10, right: 10, child: _CornerPill(text: jsText(labelVal), bg: labelBg, fg: labelFg)),
            ]),
          ),
          // Body
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Text(jsText(titleVal),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: twText(14, lineHeight: 14 * 1.375, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
                    ),
                    const SizedBox(width: 8),
                    if (actionsCol?.render != null)
                      actionsCol!.render!(row)
                    else if (actionsCol == null && rowActions.isNotEmpty)
                      _RowActionsMenu(row: row, actions: rowActions, iconSize: 16),
                  ]),
                ),
                if (subtitleVal != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(jsText(subtitleVal),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: twText(12, color: mutedSmall)),
                  ),
                if (descriptionHtml != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(stripHtml(jsText(descriptionHtml), 1 << 20),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
                  ),
                if (displayCols.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(children: [
                        for (final (i, col) in displayCols.indexed) ...[
                          if (i > 0) const SizedBox(height: 6),
                          Row(children: [
                            Text(col.label.toUpperCase(),
                                style: twText(11, weight: FontWeight.w500, color: mutedSmall).copyWith(letterSpacing: 0.55)),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Align(
                                alignment: Alignment.centerRight,
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(maxWidth: valueMaxWidth.clamp(0, double.infinity)),
                                  child: DefaultTextStyle.merge(
                                    style: twText(12, color: dark ? Tw.gray300 : Tw.gray700),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.right,
                                    child: col.render != null
                                        // `truncate`: clipped, never wrapped.
                                        ? SingleChildScrollView(
                                            scrollDirection: Axis.horizontal,
                                            physics: const NeverScrollableScrollPhysics(),
                                            child: col.render!(row),
                                          )
                                        : Text(jsText(row[col.key])),
                                  ),
                                ),
                              ),
                            ),
                          ]),
                        ],
                      ]),
                  ),
                const Spacer(),
                // Price + date footer
                Container(
                  padding: const EdgeInsets.only(top: 12),
                  decoration: BoxDecoration(border: Border(top: BorderSide(color: dark ? Tw.darkBorder : Tw.gray100))),
                  child: Row(children: [
                    Expanded(
                      child: priceVal == null
                          ? const SizedBox()
                          : Text.rich(TextSpan(children: [
                              TextSpan(
                                  text: '$currencyVal ${jsText(discountVal ?? priceVal)}',
                                  style: twText(14, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
                              if (jsTruthy(discountVal))
                                TextSpan(
                                    text: '  $currencyVal ${jsText(priceVal)}',
                                    style: twText(12, color: Tw.gray400, decoration: TextDecoration.lineThrough)),
                            ])),
                    ),
                    if (dateVal != null)
                      Flexible(
                        child: Text(jsText(dateVal),
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: twText(11, color: mutedSmall)),
                      ),
                  ]),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// `px-2 py-0.5 rounded-full text-[11px] font-semibold`.
class _CornerPill extends StatelessWidget {
  const _CornerPill({required this.text, required this.bg, required this.fg});

  final String text;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
        child: Text(text, style: twText(11, weight: FontWeight.w600, color: fg)),
      );
}
