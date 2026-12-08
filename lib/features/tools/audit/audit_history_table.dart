import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/pagination.dart';
import '../../../core/widgets/popover.dart';
import '../../../core/widgets/tw_breakpoints.dart';
import 'audit_api.dart';
import 'audit_widgets.dart';

/// (components)/Overview/DataTable.jsx as the audit page uses it: columns
/// Track Code / Full URL / Type / Audit Date (all sortable), row actions,
/// title "Site Audit History", grid view by default, search, 5/10/25/50 per
/// page, pagination.

class AuditRowAction {
  const AuditRowAction({required this.label, required this.icon, required this.onTap});

  final String label;
  final IconData icon;
  final void Function(AuditHistoryRow row) onTap;
}

const _columns = [
  ('trackCode', /*tr*/ 'Track Code'),
  ('fullUrl', /*tr*/ 'Full URL'),
  ('type', /*tr*/ 'Type'),
  ('auditDate', /*tr*/ 'Audit Date'),
];

enum _View { grid, list }

class AuditHistoryTable extends StatefulWidget {
  const AuditHistoryTable({super.key, required this.rows, required this.actions, this.title = /*tr*/ 'Site Audit History'});

  final List<AuditHistoryRow> rows;
  final List<AuditRowAction> actions;

  /// English; translated where drawn.
  final String title;

  @override
  State<AuditHistoryTable> createState() => _AuditHistoryTableState();
}

class _AuditHistoryTableState extends State<AuditHistoryTable> {
  int _page = 1;
  int _perPage = 10;
  String _search = '';
  String? _sortKey;
  bool _asc = true;
  _View _view = _View.grid;
  Set<int> _selected = {};
  int? _hoverRow;

  @override
  void didUpdateWidget(AuditHistoryTable old) {
    super.didUpdateWidget(old);
    if (!identical(old.rows, widget.rows)) _selected = {};
  }

  List<AuditHistoryRow> get _sorted {
    var list = widget.rows;
    if (_search.isNotEmpty) {
      final q = _search.toLowerCase();
      list = list.where((r) => _columns.any((c) => r.field(c.$1).toLowerCase().contains(q))).toList();
    }
    final key = _sortKey;
    if (key == null) return list;
    // `aValue < bValue` on strings: UTF-16 code unit order.
    return stableSort(list, (a, b) {
      final c = a.field(key).compareTo(b.field(key));
      return _asc ? c : -c;
    });
  }

  void _sort(String key) => setState(() {
        _asc = !(_sortKey == key && _asc);
        _sortKey = key;
      });

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final border = dark ? AppColors.darkBorder : AppColors.gray200;
    final sorted = _sorted;
    final start = (_page - 1) * _perPage;
    final pageRows = sorted.skip(start).take(_perPage).toList();
    final totalPages = (sorted.length / _perPage).ceil();

    return Container(
      decoration: BoxDecoration(
        color: dark ? AppColors.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Header
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: border))),
            child: Row(children: [
              Expanded(
                // `text-md` is not a Tailwind class, so it inherits 16/24.
                child: Text(widget.title.tr,
                    style: tw(16, 24, weight: FontWeight.w700, color: dark ? Colors.white : AppColors.gray900)),
              ),
              _ViewToggle(value: _view, onChanged: (v) => setState(() => _view = v)),
            ]),
          ),
          // Controls bar
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: border))),
            child: Row(children: [
              _PerPageSelect(
                value: _perPage,
                onChanged: (v) => setState(() {
                  _perPage = v;
                  _page = 1;
                }),
              ),
              const SizedBox(width: 8),
              Text('entries per page'.tr, style: tw(14, 20, color: dark ? AppColors.gray400 : AppColors.gray600)),
              const Spacer(),
              Text('Search:'.tr, style: tw(14, 20, color: dark ? AppColors.gray400 : AppColors.gray600)),
              const SizedBox(width: 8),
              _SearchInput(onChanged: (v) => setState(() => _search = v)),
            ]),
          ),
          if (_view == _View.grid) _grid(context, pageRows) else _table(context, pageRows),
          // Pagination
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: border))),
            child: Row(children: [
              Expanded(
                child: Text(
                  'Showing {from} to {to} of {total} entries'.trf({
                    'from': start + 1,
                    'to': (_page * _perPage).clamp(0, sorted.length),
                    'total': sorted.length,
                  }),
                  style: tw(14, 20, weight: FontWeight.w500, color: dark ? AppColors.gray400 : AppColors.gray700),
                ),
              ),
              Pagination(
                page: _page,
                lastPage: totalPages,
                onChange: (p) => setState(() => _page = p),
                primaryAccent: true,
                topMargin: 0,
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  // ── Grid ───────────────────────────────────────────────────────────────────

  Widget _grid(BuildContext context, List<AuditHistoryRow> rows) => Padding(
        padding: const EdgeInsets.all(16),
        child: rows.isEmpty
            ? const SizedBox.shrink()
            : GridRows(
                columns: twColumns(context, md: 2, lg: 4),
                gap: 16,
                children: [for (final r in rows) _GridCard(row: r, actions: widget.actions)],
              ),
      );

  // ── List ───────────────────────────────────────────────────────────────────

  Widget _table(BuildContext context, List<AuditHistoryRow> rows) {
    final dark = context.isDark;
    final head = tw(12, 16, weight: FontWeight.w700, color: dark ? AppColors.gray300 : AppColors.gray700);
    final allSelected = rows.isNotEmpty && _selected.length == rows.length;

    Widget hoverCell(int i, Widget child) => MouseRegion(
          onEnter: (_) => setState(() => _hoverRow = i),
          onExit: (_) => setState(() => _hoverRow = _hoverRow == i ? null : _hoverRow),
          child: child,
        );

    return Table(
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      columnWidths: {
        0: const IntrinsicColumnWidth(),
        for (var c = 1; c <= _columns.length; c++) c: const IntrinsicColumnWidth(flex: 1),
        _columns.length + 1: const IntrinsicColumnWidth(),
      },
      children: [
        TableRow(
          decoration: BoxDecoration(color: dark ? AppColors.darkPage : AppColors.gray50),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              child: _Check(
                value: allSelected,
                onChanged: (v) => setState(() => _selected = v ? {for (var i = 0; i < rows.length; i++) i} : {}),
              ),
            ),
            for (final (key, label) in _columns)
              Hoverable(
                onTap: () => _sort(key),
                builder: (hover) => Container(
                  color: hover ? (dark ? AppColors.gray700 : AppColors.gray100) : null,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  child: Row(children: [
                    Flexible(child: Text(label.tr.toUpperCase(), style: head)),
                    if (_sortKey == key) ...[
                      const SizedBox(width: 8),
                      Icon(_asc ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 16, color: head.color),
                    ],
                  ]),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              child: Text('ACTIONS'.tr, style: head.copyWith(fontWeight: FontWeight.w600, letterSpacing: .6)),
            ),
          ],
        ),
        for (final (i, row) in rows.indexed)
          TableRow(
            decoration: BoxDecoration(
              color: _hoverRow == i ? (dark ? AppColors.gray800 : AppColors.gray50) : (dark ? AppColors.darkPage : null),
              border: Border(top: BorderSide(color: dark ? AppColors.darkBorder : AppColors.gray200)),
            ),
            children: [
              hoverCell(
                i,
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                  child: _Check(
                    value: _selected.contains(i),
                    onChanged: (_) => setState(() {
                      _selected = {..._selected};
                      if (!_selected.remove(i)) _selected.add(i);
                    }),
                  ),
                ),
              ),
              for (final (key, _) in _columns)
                hoverCell(
                  i,
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
                    child: key == 'type'
                        ? Align(alignment: Alignment.centerLeft, child: TypePill(type: row.type))
                        : Text(row.field(key), style: tw(14, 20, color: dark ? Colors.white : AppColors.gray900)),
                  ),
                ),
              hoverCell(
                i,
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _RowMenu(
                      row: row,
                      actions: widget.actions,
                      iconSize: 20,
                      radius: 4,
                      iconColor: dark ? AppColors.gray400 : AppColors.gray600,
                    ),
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// The Type column's render(): blue for SEO, green for performance, brand
/// for accessibility, grey otherwise.
class TypePill extends StatelessWidget {
  const TypePill({super.key, required this.type});

  final String type;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final t = type.toLowerCase();
    Color bg = dark ? AppColors.gray700 : AppColors.gray100;
    Color fg = dark ? AppColors.gray300 : AppColors.gray700;
    if (t.contains('seo')) {
      bg = dark ? AuditColors.blue900 : AuditColors.blue100;
      fg = dark ? AuditColors.blue300 : AuditColors.blue700;
    } else if (t.contains('performance')) {
      bg = dark ? AuditColors.green900 : AuditColors.green100;
      fg = dark ? AuditColors.green300 : AuditColors.green700;
    } else if (t.contains('accessibility')) {
      bg = dark ? AppColors.primary700 : AppColors.primary100;
      fg = dark ? AppColors.primary300 : AppColors.primary700;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(type.isNotEmpty ? type : 'Full Audit'.tr,
          maxLines: 1, overflow: TextOverflow.ellipsis, style: tw(12, 16, weight: FontWeight.w500, color: fg)),
    );
  }
}

/// statusPill.js colours.
(Color, Color) statusPillColors(String status, bool dark) {
  switch (status.trim().toLowerCase()) {
    case 'sent' || 'published' || 'active' || 'completed':
      return dark
          ? (AuditColors.green900.withValues(alpha: .3), AuditColors.green400)
          : (AuditColors.green100, AuditColors.green700);
    case 'pending' || 'scheduled' || 'sending':
      return dark
          ? (AuditColors.yellow900.withValues(alpha: .3), AuditColors.yellow300)
          : (AuditColors.yellow100, AuditColors.yellow800);
    case 'draft':
      return dark ? (const Color(0xFF3A2A1F), const Color(0xFFD2A679)) : (const Color(0xFFEFE3D8), const Color(0xFF7B4B2A));
    case 'paused':
      return dark
          ? (AuditColors.orange900.withValues(alpha: .3), AuditColors.orange400)
          : (AuditColors.orange100, AuditColors.orange700);
    case 'archived' || 'failed' || 'inactive':
      return dark ? (AuditColors.red900.withValues(alpha: .3), AuditColors.red400) : (AuditColors.red100, AuditColors.red700);
    default:
      return dark ? (AppColors.gray800, AppColors.gray300) : (AppColors.gray100, AppColors.gray600);
  }
}

/// DefaultGridCard for an audit row.
class _GridCard extends StatelessWidget {
  const _GridCard({required this.row, required this.actions});

  final AuditHistoryRow row;
  final List<AuditRowAction> actions;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final border = dark ? AppColors.darkBorder : AppColors.gray200;
    final (pillBg, pillFg) = statusPillColors(row.status, dark);

    return Hoverable(
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        transform: Matrix4.translationValues(0, hover ? -2 : 0, 0),
        decoration: BoxDecoration(
          color: dark ? AppColors.darkCard : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: border),
          boxShadow: hover ? AuditColors.shadowMd : null,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(11),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // Image box: no image field on an audit, so the placeholder.
            SizedBox(
              height: 160,
              child: Stack(children: [
                Positioned.fill(
                  child: ColoredBox(
                    color: dark ? AppColors.gray800 : AppColors.gray100,
                    child: Center(
                      child: Icon(LucideIcons.grid3x3, size: 32, color: dark ? AppColors.gray600 : AppColors.gray300),
                    ),
                  ),
                ),
                if (row.status.isNotEmpty)
                  Positioned(
                    top: 10,
                    left: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: pillBg, borderRadius: BorderRadius.circular(999)),
                      child: Text(row.status, style: tw(11, 16.5, weight: FontWeight.w600, color: pillFg)),
                    ),
                  ),
              ]),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Text(row.trackCode,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: tw(14, 19.25, weight: FontWeight.w600, color: dark ? Colors.white : AppColors.gray900)),
                    ),
                    const SizedBox(width: 8),
                    _RowMenu(
                      row: row,
                      actions: actions,
                      iconSize: 16,
                      radius: 8,
                      iconColor: dark ? AppColors.gray500 : AppColors.gray400,
                    ),
                  ]),
                  const SizedBox(height: 4),
                  // Every column is shown again as LABEL: value (Track Code too).
                  for (final (i, (key, label)) in _columns.indexed) ...[
                    if (i > 0) const SizedBox(height: 6),
                    Row(children: [
                      Text(label.tr.toUpperCase(),
                          style: tw(11, 16.5,
                              weight: FontWeight.w500, spacing: .55, color: dark ? AppColors.gray500 : AppColors.gray400)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: key == 'type'
                              ? TypePill(type: row.type)
                              : Text(row.field(key),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.right,
                                  style: tw(12, 16, color: dark ? AppColors.gray300 : AppColors.gray700)),
                        ),
                      ),
                    ]),
                  ],
                  const SizedBox(height: 12),
                  const Spacer(),
                  // Price + date footer: both empty for an audit, so only the rule.
                  Container(
                    padding: const EdgeInsets.only(top: 12),
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: dark ? AppColors.darkBorder : AppColors.gray100)),
                    ),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// The `⋯` button and its dropdown.
class _RowMenu extends StatelessWidget {
  const _RowMenu({
    required this.row,
    required this.actions,
    required this.iconSize,
    required this.radius,
    required this.iconColor,
  });

  final AuditHistoryRow row;
  final List<AuditRowAction> actions;
  final double iconSize;
  final double radius;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Popover(
      targetAnchor: Alignment.bottomRight,
      followerAnchor: Alignment.topRight,
      offset: const Offset(0, 4),
      anchor: (context, toggle, open) => IconHoverButton(
        icon: LucideIcons.ellipsis,
        tooltip: 'Actions'.tr,
        onTap: toggle,
        size: iconSize,
        padding: 4,
        radius: radius,
        color: iconColor,
        hoverBg: dark ? AppColors.darkPage : AppColors.gray100,
      ),
      panel: (context, close) => ActionMenuPanel(
        close: close,
        entries: [
          for (final a in actions) MenuEntry(label: a.label, icon: a.icon, onSelect: () => a.onTap(row)),
        ],
      ),
    );
  }
}

class _ViewToggle extends StatelessWidget {
  const _ViewToggle({required this.value, required this.onChanged});

  final _View value;
  final ValueChanged<_View> onChanged;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    Widget button(_View v, IconData icon, String title) => Hoverable(
          tooltip: title,
          onTap: () => onChanged(v),
          builder: (hover) {
            final active = value == v;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: active ? (dark ? AppColors.darkCard : Colors.white) : null,
                borderRadius: BorderRadius.circular(4),
                boxShadow: active ? AuditColors.shadowSm : null,
              ),
              child: Icon(icon,
                  size: 16,
                  color: active
                      ? (dark ? AppColors.primary400 : AppColors.primary)
                      : hover
                          ? (dark ? AppColors.gray200 : AppColors.gray700)
                          : (dark ? AppColors.gray400 : AppColors.gray500)),
            );
          },
        );
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: dark ? AppColors.darkPage : AppColors.gray100,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: dark ? AppColors.darkBorder : AppColors.gray200),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        button(_View.grid, LucideIcons.grid3x3, 'Grid view'.tr),
        const SizedBox(width: 4),
        button(_View.list, LucideIcons.list, 'List view'.tr),
      ]),
    );
  }
}

/// The native `<select>` for entries per page.
class _PerPageSelect extends StatelessWidget {
  const _PerPageSelect({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  static const _options = [5, 10, 25, 50];

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Popover(
      offset: const Offset(0, 4),
      anchor: (context, toggle, open) => Hoverable(
        tooltip: 'Entries per page'.tr,
        onTap: toggle,
        builder: (_) => Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
          decoration: BoxDecoration(
            color: dark ? AppColors.darkPage : Colors.white,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: open ? AppColors.primary500 : (dark ? AppColors.darkBorder : AppColors.gray300)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(width: 18, child: Text('$value', style: tw(14, 20, color: dark ? Colors.white : AppColors.gray900))),
            const SizedBox(width: 6),
            Icon(LucideIcons.chevronDown, size: 14, color: dark ? AppColors.gray300 : AppColors.gray700),
          ]),
        ),
      ),
      panel: (context, close) => PopoverCard(
        width: 72,
        radius: 6,
        child: KeyMenu(
          close: close,
          padding: const EdgeInsets.symmetric(vertical: 4),
          entries: [
            for (final o in _options) MenuEntry(label: '$o', selected: o == value, onSelect: () => onChanged(o)),
          ],
          itemBuilder: (context, e, hi) => Container(
            color: hi ? AppColors.primary : null,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Text(e.label, style: tw(14, 20, color: hi ? Colors.white : (dark ? Colors.white : AppColors.gray900))),
          ),
        ),
      ),
    );
  }
}

class _SearchInput extends StatefulWidget {
  const _SearchInput({required this.onChanged});

  final ValueChanged<String> onChanged;

  @override
  State<_SearchInput> createState() => _SearchInputState();
}

class _SearchInputState extends State<_SearchInput> {
  final _focus = FocusNode(debugLabel: 'audit table search');

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final focused = _focus.hasFocus;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: 256,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: dark ? AppColors.darkPage : Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: dark ? AppColors.darkBorder : AppColors.gray300),
        boxShadow: focused ? const [BoxShadow(color: AppColors.primary500, spreadRadius: 2)] : null,
      ),
      child: TextField(
        focusNode: _focus,
        onChanged: widget.onChanged,
        style: tw(14, 20, color: dark ? Colors.white : AppColors.gray900),
        decoration: InputDecoration(
          isCollapsed: true, contentPadding: EdgeInsets.zero,
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          hintText: 'Search...'.tr,
          hintStyle: tw(14, 20, color: AppColors.gray400),
        ),
      ),
    );
  }
}

/// `w-4 h-4 rounded text-primary-600` checkbox.
class _Check extends StatelessWidget {
  const _Check({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: () => onChanged(!value),
      builder: (_) => Container(
        width: 16,
        height: 16,
        decoration: BoxDecoration(
          color: value ? AppColors.primary : (dark ? AppColors.gray700 : Colors.white),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: value ? AppColors.primary : (dark ? AppColors.gray600 : AppColors.gray300)),
        ),
        child: value ? const Icon(LucideIcons.check, size: 12, color: Colors.white) : null,
      ),
    );
  }
}
