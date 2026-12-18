import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/navigation/app_links.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/popover.dart';
import '../../../core/widgets/tw_breakpoints.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, twText;
import '../../shell/page_frame.dart';
import 'ada_api.dart';
import 'ada_widget_dialog.dart';
import 'ada_widgets.dart';

/// (OtherFeatures)/ada-compliance/page.jsx — the accessibility widgets list:
/// status filter, page size, bulk delete, search, grid/list views and the
/// « ‹ n › » pager.
class AdaComplianceScreen extends ConsumerStatefulWidget {
  const AdaComplianceScreen({super.key});

  @override
  ConsumerState<AdaComplianceScreen> createState() => _AdaComplianceScreenState();
}

class _AdaComplianceScreenState extends ConsumerState<AdaComplianceScreen> {
  List<AdaWidget> _data = const [];
  final _selectedIds = <Object?>[];
  String _viewMode = 'grid';
  final _search = TextEditingController();
  String? _statusFilter;
  int _currentPage = 1;
  int _itemsPerPage = 10;
  String? _sortKey;
  String _sortDirection = 'asc';

  @override
  void initState() {
    super.initState();
    _fetchAll();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _toast(String title, String message, {bool error = false}) {
    if (mounted) showToast(context, '$title. $message', error: error);
  }

  Future<void> _fetchAll() async {
    try {
      final result = await ref.read(adaApiProvider).fetchAll();
      if (mounted) setState(() => _data = result.widgets);
    } catch (_) {
      _toast('Failed to load widgets'.tr, 'Could not fetch accessibility widgets. Please refresh.'.tr, error: true);
    }
  }

  // ── Actions ────────────────────────────────────────────────────────────────

  Future<void> _openModal(AdaWidget? row) async {
    final saved = await showAdaWidgetDialog(context, editing: row);
    if (!saved || !mounted) return;
    _fetchAll();
    _toast(
      row != null ? 'Widget updated'.tr : 'Widget created'.tr,
      row != null ? 'Your accessibility widget has been updated.'.tr : 'Your new accessibility widget is ready.'.tr,
    );
  }

  void _openCode(Object? id) => adaGo(context, '/ada-compliance/code/$id');

  void _openSettings(Object? id) => adaGo(context, '/ada-compliance/settings/$id');

  Future<void> _confirmDelete(AdaWidget? row, {required bool bulk}) async {
    final count = _selectedIds.length;
    await showAdaDialog<void>(
      context,
      barrierColor: const Color(0x80000000),
      dismissOnBarrier: true,
      builder: (_) => _DeleteConfirmModal(
        isBulk: bulk,
        count: count,
        widgetName: row?.name,
        onConfirm: () => bulk ? _bulkDelete() : _delete(row!),
      ),
    );
  }

  /// Returns true when the modal should close.
  Future<bool> _delete(AdaWidget row) async {
    try {
      await ref.read(adaApiProvider).delete(row.id!);
    } catch (_) {
      _toast('Delete failed'.tr, 'Something went wrong. Please try again.'.tr, error: true);
      return false;
    }
    // The modal closes first; the list refetches and then the toast shows.
    final name = row.name;
    _fetchAll().then((_) => _toast('Widget deleted'.tr, '"{name}" has been removed.'.trf({'name': name})));
    return true;
  }

  Future<bool> _bulkDeleteRequest() async {
    try {
      final api = ref.read(adaApiProvider);
      await Future.wait(_selectedIds.map((id) => api.delete(id!)));
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _bulkDelete() async {
    if (!await _bulkDeleteRequest()) {
      _toast('Bulk delete failed'.tr, 'Something went wrong. Please try again.'.tr, error: true);
      return false;
    }
    final count = _selectedIds.length;
    if (mounted) setState(_selectedIds.clear);
    _fetchAll().then((_) => _toast(
          'Widgets deleted'.tr,
          count == 1
              ? '1 widget removed successfully.'.tr
              : '{count} widgets removed successfully.'.trf({'count': count}),
        ));
    return true;
  }

  List<_RowAction> _rowActions(AdaWidget row) => [
        _RowAction('Edit'.tr, LucideIcons.pencil, () => _openModal(row)),
        _RowAction('Code / Embed'.tr, LucideIcons.codeXml, () => _openCode(row.id)),
        _RowAction('Settings'.tr, LucideIcons.settings, () => _openSettings(row.id)),
        _RowAction('Delete'.tr, LucideIcons.trash2, () => _confirmDelete(row, bulk: false), danger: true),
      ];

  void _toggleSelect(Object? id) => setState(() {
        if (_selectedIds.contains(id)) {
          _selectedIds.remove(id);
        } else {
          _selectedIds.add(id);
        }
      });

  // ── Filtering / sorting / pagination ───────────────────────────────────────

  List<AdaWidget> get _filtered {
    var d = [..._data];
    final term = _search.text;
    if (term.isNotEmpty) {
      final t = term.toLowerCase();
      d = d.where((r) => ['name', 'url', 'status'].any((k) => r.field(k)?.toLowerCase().contains(t) ?? false)).toList();
    }
    if (_statusFilter != null) d = d.where((r) => r.status == _statusFilter).toList();
    return d;
  }

  List<AdaWidget> get _sorted {
    final f = _filtered;
    final key = _sortKey;
    if (key == null) return f;
    final asc = _sortDirection == 'asc';
    // Plain string comparison, so "Dec 1" sorts before "Nov 30" as on the web.
    final sorted = [...f]..sort((a, b) {
        final c = (a.field(key) ?? '').compareTo(b.field(key) ?? '');
        return asc ? c : -c;
      });
    return sorted;
  }

  void _sortBy(String key) => setState(() {
        _sortDirection = _sortKey == key && _sortDirection == 'asc' ? 'desc' : 'asc';
        _sortKey = key;
      });

  @override
  Widget build(BuildContext context) {
    final sorted = _sorted;
    final totalPages = (sorted.length / _itemsPerPage).ceil();
    final start = (_currentPage - 1) * _itemsPerPage;
    final page = start < 0 || start >= sorted.length
        ? const <AdaWidget>[]
        : sorted.sublist(start, (start + _itemsPerPage).clamp(0, sorted.length));
    final allPageSelected = page.isNotEmpty && page.every((r) => _selectedIds.contains(r.id));
    final someSelected = _selectedIds.isNotEmpty;

    return PageFrame(children: [
      Breadcrumb(items: [Crumb('Ada Compliance'.tr)]),
      const SizedBox(height: 24),
      _header(),
      const SizedBox(height: 24),
      Container(
        clipBehavior: Clip.antiAlias,
        decoration: adaCard(context),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _filtersBar(),
          _controlsBar(someSelected),
          if (_viewMode == 'grid')
            _grid(page)
          else
            _table(page, allPageSelected),
          _pagination(sorted.length, totalPages, someSelected),
        ]),
      ),
      const SizedBox(height: 48),
    ]);
  }

  Widget _header() {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 16,
      runSpacing: 16,
      children: [
        AdaPageTitle(
          title: 'ADA & WCAG Compliance'.tr,
          subtitle: 'Efficiently Oversee, Customize, and Implement Widgets to Enhance Website Accessibility'.tr,
        ),
        AdaButton(
          onTap: () => _openModal(null),
          radius: 999,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          color: Tw.primary600,
          hoverColor: Tw.primary700,
          shadow: Tw.shadow,
          builder: (_) => Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(LucideIcons.plus, size: 20, color: Tw.white),
            const SizedBox(width: 8),
            Flexible(child: Text('Create Accessibility Widget'.tr, style: twText(14, weight: FontWeight.w600, color: Tw.white))),
          ]),
        ),
      ],
    );
  }

  BorderSide get _divider => BorderSide(color: context.isDark ? Tw.darkBorder : Tw.gray200);

  Widget _filtersBar() {
    final dark = context.isDark;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(border: Border(bottom: _divider)),
      child: Row(children: [
        Popover(
          offset: const Offset(0, 8),
          anchor: (context, toggle, open) => AdaButton(
            onTap: toggle,
            radius: 999,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: dark ? Tw.darkBg : Tw.gray100,
            hoverColor: dark ? Tw.gray700 : Tw.gray200,
            builder: (_) {
              final fg = dark ? Tw.gray300 : Tw.gray700;
              return Row(mainAxisSize: MainAxisSize.min, children: [
                Text(_statusFilter != null ? 'Status: {status}'.trf({'status': _statusFilter!.tr}) : 'Widget Status'.tr,
                    style: twText(14, weight: FontWeight.w500, color: fg)),
                const SizedBox(width: 8),
                Icon(LucideIcons.chevronDown, size: 16, color: fg),
              ]);
            },
          ),
          panel: (context, close) => PopoverCard(
            width: 192,
            padding: const EdgeInsets.all(8),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final val in const [null, /*tr*/ 'Active', /*tr*/ 'Inactive'])
                AdaButton(
                  onTap: () {
                    close();
                    setState(() {
                      _statusFilter = val;
                      _currentPage = 1;
                    });
                  },
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  hoverColor: dark ? Tw.darkBg : Tw.gray100,
                  builder: (_) => Text(val?.tr ?? 'All'.tr,
                      style: twText(14,
                          weight: _statusFilter == val ? FontWeight.w600 : null,
                          color: dark ? Tw.white : (_statusFilter == val ? Tw.primary600 : AdaColors.inherit))),
                ),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _controlsBar(bool someSelected) {
    final dark = context.isDark;
    final muted = twText(14, color: dark ? Tw.gray400 : Tw.gray500);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(border: Border(bottom: _divider)),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 12,
        children: [
          Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              _PerPageSelect(
                value: _itemsPerPage,
                onChanged: (n) => setState(() {
                  _itemsPerPage = n;
                  _currentPage = 1;
                }),
              ),
              const SizedBox(width: 8),
              Text('per page'.tr, style: muted),
            ]),
            if (someSelected)
              AdaButton(
                onTap: () => _confirmDelete(null, bulk: true),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                color: Tw.red600,
                hoverColor: Tw.red700,
                builder: (_) => Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(LucideIcons.trash2, size: 16, color: Tw.white),
                  const SizedBox(width: 8),
                  Text('Delete {count} selected'.trf({'count': _selectedIds.length}),
                      style: twText(14, weight: FontWeight.w600, color: Tw.white)),
                ]),
              ),
          ]),
          Row(mainAxisSize: MainAxisSize.min, children: [
            if (!isPhone(context)) Text('Search:'.tr, style: muted),
            const SizedBox(width: 8),
            SizedBox(
              width: isPhone(context) ? 150 : 224,
              child: AdaInput(
                controller: _search,
                style: AdaFieldStyle.toolbar,
                placeholder: 'Search widgets...'.tr,
                onChanged: (_) => setState(() => _currentPage = 1),
              ),
            ),
            const SizedBox(width: 12),
            _viewToggle(),
          ]),
        ],
      ),
    );
  }

  Widget _viewToggle() {
    final dark = context.isDark;
    Widget button(String mode, IconData icon, String tip) {
      final active = _viewMode == mode;
      return AdaButton(
        onTap: () => setState(() => _viewMode = mode),
        tooltip: tip,
        radius: 4,
        padding: const EdgeInsets.all(6),
        color: active ? (dark ? Tw.darkCard : Tw.white) : null,
        shadow: active ? Tw.shadowSm : null,
        builder: (hover) => Icon(icon,
            size: 16,
            color: active
                ? Tw.primary600
                : hover
                    ? (dark ? Tw.gray200 : Tw.gray700)
                    : (dark ? Tw.gray400 : Tw.gray500)),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: dark ? Tw.darkBg : Tw.gray100,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        button('grid', LucideIcons.grid3x3, 'Grid view'.tr),
        const SizedBox(width: 4),
        button('list', LucideIcons.list, 'List view'.tr),
      ]),
    );
  }

  // ── Grid ───────────────────────────────────────────────────────────────────

  Widget _grid(List<AdaWidget> page) {
    final dark = context.isDark;
    if (page.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 16 + 64, 16, 16 + 64),
        child: Column(children: [
          Opacity(
              opacity: .3, child: Icon(LucideIcons.shieldCheck, size: 48, color: dark ? Tw.gray600 : Tw.gray400)),
          const SizedBox(height: 12),
          Text('No widgets found'.tr, style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray600 : Tw.gray400)),
        ]),
      );
    }
    final cols = twColumns(context, md: 2, lg: 4);
    final rows = <Widget>[];
    for (var i = 0; i < page.length; i += cols) {
      if (i > 0) rows.add(const SizedBox(height: 16));
      rows.add(IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var c = 0; c < cols; c++) ...[
            if (c > 0) const SizedBox(width: 16),
            Expanded(
              child: i + c < page.length
                  ? _WidgetCard(
                      row: page[i + c],
                      actions: _rowActions(page[i + c]),
                      selected: _selectedIds.contains(page[i + c].id),
                      onSelect: () => _toggleSelect(page[i + c].id),
                      onViewCode: () => _openCode(page[i + c].id),
                    )
                  : const SizedBox(),
            ),
          ],
        ]),
      ));
    }
    return Padding(padding: const EdgeInsets.all(16), child: Column(children: rows));
  }

  // ── Table ──────────────────────────────────────────────────────────────────

  static const _columns = [
    ('name', /*tr*/ 'Name', true, 3),
    ('url', /*tr*/ 'URL', true, 3),
    ('status', /*tr*/ 'Status', true, 2),
    ('embed', /*tr*/ 'Embed', false, 2),
    ('dateCreated', /*tr*/ 'Date Created', true, 2),
  ];

  Widget _table(List<AdaWidget> page, bool allPageSelected) {
    final dark = context.isDark;
    final headStyle = twText(12, weight: FontWeight.w700, color: dark ? Tw.gray300 : Tw.gray600)
        .copyWith(letterSpacing: 12 * .025);
    Widget head(String label) => Text(label.toUpperCase(), style: headStyle);

    final header = Container(
      color: dark ? Tw.darkBg : Tw.gray50,
      child: Row(children: [
        SizedBox(
          width: 64,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: AdaCheckbox(
                value: allPageSelected,
                tooltip: 'Select all on this page'.tr,
                onChanged: () => setState(() {
                  if (allPageSelected) {
                    _selectedIds.removeWhere((id) => page.any((r) => r.id == id));
                  } else {
                    for (final r in page) {
                      if (!_selectedIds.contains(r.id)) _selectedIds.add(r.id);
                    }
                  }
                }),
              ),
            ),
          ),
        ),
        for (final (key, label, sortable, flex) in _columns)
          Expanded(
            flex: flex,
            child: AdaButton(
              onTap: sortable ? () => _sortBy(key) : null,
              disabledOpacity: 1,
              radius: 0,
              hoverColor: dark ? Tw.gray700 : Tw.gray100,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              builder: (_) => Row(children: [
                Flexible(child: head(label.tr)),
                if (sortable && _sortKey == key) ...[
                  const SizedBox(width: 6),
                  Icon(_sortDirection == 'asc' ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                      size: 14, color: dark ? Tw.gray300 : Tw.gray600),
                ],
              ]),
            ),
          ),
        SizedBox(
          width: 96,
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12), child: head('Actions'.tr)),
        ),
      ]),
    );

    final Widget body;
    if (page.isEmpty) {
      body = Container(
        color: dark ? Tw.darkBg : null,
        padding: const EdgeInsets.symmetric(vertical: 64),
        child: Column(children: [
          Opacity(
              opacity: .3, child: Icon(LucideIcons.shieldCheck, size: 40, color: dark ? Tw.gray600 : Tw.gray400)),
          const SizedBox(height: 8),
          Text('No widgets found'.tr, style: twText(14, color: dark ? Tw.gray600 : Tw.gray400)),
        ]),
      );
    } else {
      body = Column(children: [
        for (final (i, row) in page.indexed) ...[
          if (i > 0) Container(height: 1, color: dark ? Tw.darkBorder : Tw.gray100),
          _TableRow(
            row: row,
            columns: _columns,
            selected: _selectedIds.contains(row.id),
            onSelect: () => _toggleSelect(row.id),
            actions: _rowActions(row),
            onViewCode: () => _openCode(row.id),
          ),
        ],
      ]);
    }

    return LayoutBuilder(builder: (context, box) {
      final table = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [header, body]);
      // overflow-x-auto: below this width the table scrolls sideways.
      const minWidth = 900.0;
      if (box.maxWidth >= minWidth) return table;
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(width: minWidth, child: table),
      );
    });
  }

  // ── Pagination ─────────────────────────────────────────────────────────────

  Widget _pagination(int total, int totalPages, bool someSelected) {
    final dark = context.isDark;
    final from = total == 0 ? 0 : (_currentPage - 1) * _itemsPerPage + 1;
    final to = math.min(_currentPage * _itemsPerPage, total);
    final buttons = [
      ('«', _currentPage == 1 ? null : () => setState(() => _currentPage = 1), false),
      ('‹', _currentPage == 1 ? null : () => setState(() => _currentPage = _currentPage - 1 < 1 ? 1 : _currentPage - 1), false),
      ('$_currentPage', null, true),
      (
        '›',
        _currentPage == totalPages
            ? null
            : () => setState(() => _currentPage = _currentPage + 1 > totalPages ? totalPages : _currentPage + 1),
        false
      ),
      ('»', _currentPage == totalPages ? null : () => setState(() => _currentPage = totalPages), false),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      decoration: BoxDecoration(border: Border(top: _divider)),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 12,
        children: [
          Text.rich(TextSpan(
            style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray400 : Tw.gray600),
            children: [
              TextSpan(text: 'Showing {from} to {to} of {total} entries'.trf({'from': from, 'to': to, 'total': total})),
              if (someSelected)
                TextSpan(
                  text: '  · {count} selected'.trf({'count': _selectedIds.length}),
                  style: const TextStyle(color: Tw.primary600, fontWeight: FontWeight.w600),
                ),
            ],
          )),
          Row(mainAxisSize: MainAxisSize.min, children: [
            for (final (i, (label, onTap, active)) in buttons.indexed)
              AdaButton(
                onTap: active ? () {} : onTap,
                disabledOpacity: .4,
                borderRadius: BorderRadius.horizontal(
                  left: Radius.circular(i == 0 ? 8 : 0),
                  right: Radius.circular(i == 4 ? 8 : 0),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                color: active ? Tw.primary600 : (dark ? Tw.gray800 : null),
                hoverColor: active ? null : (dark ? Tw.gray700 : Tw.gray50),
                border: active ? Tw.primary600 : (dark ? Tw.darkBorder : Tw.gray300),
                builder: (_) => Text(label,
                    style: twText(14,
                        weight: active ? FontWeight.w600 : null,
                        color: active ? Tw.white : (dark ? Tw.white : AdaColors.inherit))),
              ),
          ]),
        ],
      ),
    );
  }
}

// ── Row actions menu ─────────────────────────────────────────────────────────

class _RowAction {
  const _RowAction(this.label, this.icon, this.onTap, {this.danger = false});

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool danger;
}

/// The `MoreHorizontal` button and its `w-48` portal menu.
class _ActionsMenu extends StatelessWidget {
  const _ActionsMenu({required this.actions, required this.iconSize, required this.iconColor});

  final List<_RowAction> actions;
  final double iconSize;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Popover(
      targetAnchor: Alignment.bottomRight,
      followerAnchor: Alignment.topRight,
      offset: const Offset(0, 4),
      anchor: (context, toggle, open) => AdaButton(
        onTap: toggle,
        tooltip: 'Actions'.tr,
        padding: const EdgeInsets.all(6),
        hoverColor: dark ? Tw.darkBg : Tw.gray100,
        builder: (_) => Icon(LucideIcons.ellipsis, size: iconSize, color: iconColor),
      ),
      panel: (context, close) => PopoverCard(
        width: 192,
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final a in actions)
            AdaButton(
              onTap: () {
                close();
                a.onTap();
              },
              radius: 0,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              hoverColor: a.danger ? (dark ? Tw.red900.withValues(alpha: .2) : Tw.red50) : (dark ? Tw.darkBg : Tw.gray50),
              builder: (_) {
                final fg = a.danger ? (dark ? Tw.red400 : Tw.red600) : (dark ? Tw.white : AdaColors.inherit);
                return Row(children: [
                  Icon(a.icon, size: 16, color: fg),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(a.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: twText(14, color: fg)),
                  ),
                ]);
              },
            ),
        ]),
      ),
    );
  }
}

// ── Grid card ────────────────────────────────────────────────────────────────

class _WidgetCard extends StatelessWidget {
  const _WidgetCard({
    required this.row,
    required this.actions,
    required this.selected,
    required this.onSelect,
    required this.onViewCode,
  });

  final AdaWidget row;
  final List<_RowAction> actions;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback onViewCode;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return _Hover(builder: (hover) {
      final lift = hover && !selected;
      return AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        transform: Matrix4.translationValues(0, lift ? -2 : 0, 0),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: dark ? Tw.darkCard : Tw.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? Tw.primary500 : (dark ? Tw.darkBorder : Tw.gray200), width: 2),
          boxShadow: hover
              ? Tw.shadowLg
              : selected
                  ? [
                      for (final s in Tw.shadowMd)
                        s.copyWith(color: dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary100),
                    ]
                  : null,
        ),
        child: Stack(children: [
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _cardHeader(dark),
            Expanded(child: _cardBody(context, dark)),
          ]),
          Positioned(
            top: 12,
            left: 12,
            child: AdaCheckbox(value: selected, onChanged: onSelect, tooltip: 'Select widget'.tr),
          ),
        ]),
      );
    });
  }

  Widget _cardHeader(bool dark) {
    final active = row.status == 'Active';
    return Container(
      height: 112,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark ? const [Tw.gray800, Tw.gray900] : const [AdaColors.emerald50, AdaColors.teal50],
        ),
      ),
      child: Stack(children: [
        Center(
          child: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: active ? Tw.emerald600 : Tw.gray400,
              borderRadius: BorderRadius.circular(16),
              boxShadow: Tw.shadowMd,
            ),
            child: const Icon(LucideIcons.shieldCheck, size: 28, color: Tw.white),
          ),
        ),
        Positioned(
          top: 12,
          right: 12,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            decoration: BoxDecoration(
              color: active
                  ? (dark ? AdaColors.green900.withValues(alpha: .4) : AdaColors.green100)
                  : (dark ? Tw.gray700 : Tw.gray100),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(row.status.tr,
                style: twText(11,
                    lineHeight: 16.5,
                    weight: FontWeight.w600,
                    color: active
                        ? (dark ? AdaColors.green400 : AdaColors.green700)
                        : (dark ? Tw.gray400 : Tw.gray600))),
          ),
        ),
      ]),
    );
  }

  Widget _cardBody(BuildContext context, bool dark) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Text(row.name ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: twText(14, lineHeight: 17.5, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
          ),
          const SizedBox(width: 8),
          _ActionsMenu(actions: actions, iconSize: 16, iconColor: dark ? Tw.gray500 : Tw.gray400),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          SizedBox(
            width: 40,
            child: Text('URL'.tr,
                style: twText(10, lineHeight: 16, weight: FontWeight.w500, color: dark ? Tw.gray500 : Tw.gray400)
                    .copyWith(letterSpacing: .25)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(row.url ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: twText(12, color: dark ? Tw.gray300 : Tw.gray700)),
          ),
        ]),
        const SizedBox(height: 12),
        const Spacer(),
        Container(
          padding: const EdgeInsets.only(top: 12),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: dark ? Tw.darkBorder : Tw.gray100))),
          child: Row(children: [
            Expanded(
              child: Text(row.dateCreated,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: twText(11, lineHeight: 16.5, color: dark ? Tw.gray500 : Tw.gray400)),
            ),
            const SizedBox(width: 8),
            _EmbedPill(label: 'Embed'.tr, onTap: onViewCode),
          ]),
        ),
      ]),
    );
  }
}

/// `rounded-full text-[11px] border` "Embed" / "Code / Embed" button.
class _EmbedPill extends StatelessWidget {
  const _EmbedPill({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return AdaButton(
      onTap: onTap,
      radius: 999,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      border: dark ? Tw.darkBorder : Tw.gray200,
      hoverBorder: Tw.primary400,
      hoverColor: dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50,
      builder: (hover) {
        final fg = hover ? (dark ? Tw.primary400 : Tw.primary600) : (dark ? Tw.gray400 : Tw.gray500);
        return Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(LucideIcons.codeXml, size: 14, color: fg),
          const SizedBox(width: 6),
          Flexible(
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: twText(11, lineHeight: 16.5, weight: FontWeight.w500, color: fg)),
          ),
        ]);
      },
    );
  }
}

// ── Table row ────────────────────────────────────────────────────────────────

class _TableRow extends StatelessWidget {
  const _TableRow({
    required this.row,
    required this.columns,
    required this.selected,
    required this.onSelect,
    required this.actions,
    required this.onViewCode,
  });

  final AdaWidget row;
  final List<(String, String, bool, int)> columns;
  final bool selected;
  final VoidCallback onSelect;
  final List<_RowAction> actions;
  final VoidCallback onViewCode;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final cellText = twText(14, color: dark ? Tw.white : Tw.gray900);
    Widget cell(String key) {
      switch (key) {
        case 'url':
          return _UrlLink(url: row.url ?? '');
        case 'status':
          final active = row.status == 'Active';
          return Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: active
                    ? (dark ? AdaColors.green900.withValues(alpha: .3) : AdaColors.green100)
                    : (dark ? Tw.gray700 : Tw.gray100),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(row.status.tr,
                  style: twText(12,
                      weight: FontWeight.w600,
                      color: active
                          ? (dark ? AdaColors.green400 : AdaColors.green700)
                          : (dark ? Tw.gray300 : Tw.gray600))),
            ),
          );
        case 'embed':
          return Align(alignment: Alignment.centerLeft, child: _EmbedPill(label: 'Code / Embed'.tr, onTap: onViewCode));
        default:
          return Text(row.field(key) ?? '', style: cellText);
      }
    }

    return _Hover(
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        color: hover
            ? (dark ? Tw.gray800 : Tw.gray50)
            : selected
                ? (dark ? Tw.primary900.withValues(alpha: .1) : Tw.primary50)
                : (dark ? Tw.darkBg : null),
        child: Row(children: [
          SizedBox(
            width: 64,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Align(alignment: Alignment.centerLeft, child: AdaCheckbox(value: selected, onChanged: onSelect)),
            ),
          ),
          for (final (key, _, _, flex) in columns)
            Expanded(
              flex: flex,
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16), child: cell(key)),
            ),
          SizedBox(
            width: 96,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: _ActionsMenu(actions: actions, iconSize: 20, iconColor: dark ? Tw.gray400 : Tw.gray500),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// `<Link href={`https://${row.url}`} target="_blank" className="text-primary-600">`.
class _UrlLink extends StatelessWidget {
  const _UrlLink({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: AdaTap(
        onTap: () => AppLinks.openExternal('https://$url'),
        builder: (hover, _) => Text(url, style: twText(14, color: Tw.primary600)),
      ),
    );
  }
}

/// Hover tracking without a click target.
class _Hover extends StatefulWidget {
  const _Hover({required this.builder});

  final Widget Function(bool hover) builder;

  @override
  State<_Hover> createState() => _HoverState();
}

class _HoverState extends State<_Hover> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: widget.builder(_hover),
      );
}

// ── Per-page <select> ────────────────────────────────────────────────────────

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
      anchor: (context, toggle, open) => AdaTap(
        onTap: toggle,
        tooltip: 'Entries per page'.tr,
        builder: (hover, focused) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: dark ? Tw.darkBg : Tw.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: dark ? Tw.darkBorder : Tw.gray300),
            boxShadow: open || focused ? const [BoxShadow(color: Tw.primary500, spreadRadius: 2)] : null,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(width: 18, child: Text('$value', style: twText(14, color: dark ? Tw.white : Tw.gray900))),
            const SizedBox(width: 8),
            Icon(LucideIcons.chevronDown, size: 14, color: dark ? Tw.gray300 : Tw.gray700),
          ]),
        ),
      ),
      panel: (context, close) => PopoverCard(
        width: 72,
        radius: 8,
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final n in _options)
            AdaButton(
              onTap: () {
                close();
                onChanged(n);
              },
              radius: 0,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              color: n == value ? (dark ? Tw.gray800 : Tw.gray100) : null,
              hoverColor: dark ? Tw.gray800 : Tw.gray100,
              builder: (_) => Text('$n', style: twText(14, color: dark ? Tw.gray200 : Tw.gray700)),
            ),
        ]),
      ),
    );
  }
}

// ── DeleteConfirmModal ───────────────────────────────────────────────────────

class _DeleteConfirmModal extends StatefulWidget {
  const _DeleteConfirmModal({
    required this.isBulk,
    required this.count,
    required this.widgetName,
    required this.onConfirm,
  });

  final bool isBulk;
  final int count;
  final String? widgetName;

  /// Resolves true when the request succeeded (the modal then closes).
  final Future<bool> Function() onConfirm;

  @override
  State<_DeleteConfirmModal> createState() => _DeleteConfirmModalState();
}

class _DeleteConfirmModalState extends State<_DeleteConfirmModal> {
  bool _loading = false;

  String get _title =>
      !widget.isBulk
          ? 'Delete Widget'.tr
          : widget.count == 1
              ? 'Delete 1 Widget'.tr
              : 'Delete {count} Widgets'.trf({'count': widget.count});

  Future<void> _confirm() async {
    setState(() => _loading = true);
    setAdaDialogBusy(context, true);
    final ok = await widget.onConfirm();
    if (!mounted) return;
    setAdaDialogBusy(context, false);
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final strong = TextStyle(fontWeight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900);
    // One sentence for translators; the bold name goes where {item} is.
    final question = 'Are you sure you want to delete {item}? This action cannot be undone.'.tr.split('{item}');
    return Container(
      width: 448,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: dark ? Tw.gray900 : Tw.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: Tw.shadow2xl,
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          width: 56,
          height: 56,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: dark ? Tw.red900.withValues(alpha: .3) : AdaColors.red100,
          ),
          child: Icon(LucideIcons.trash2, size: 24, color: dark ? Tw.red400 : Tw.red600),
        ),
        const SizedBox(height: 12),
        Text(_title,
            textAlign: TextAlign.center,
            style: twText(20, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
        const SizedBox(height: 12),
        Text.rich(
          TextSpan(
            style: twText(14, color: dark ? Tw.gray400 : Tw.gray600),
            children: [
              TextSpan(text: question.first),
              TextSpan(
                text: widget.isBulk
                    ? '{count} selected widgets'.trf({'count': widget.count})
                    : '"${widget.widgetName ?? ''}"',
                style: strong,
              ),
              if (question.length > 1) TextSpan(text: question.sublist(1).join()),
            ],
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 28),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          AdaButton(
            onTap: _loading ? null : () => Navigator.of(context).maybePop(),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            color: Tw.gray200,
            hoverColor: dark ? Tw.gray800 : Tw.gray100,
            builder: (hover) => Text('Cancel'.tr,
                style: twText(14,
                    weight: FontWeight.w500,
                    color: hover ? (dark ? Tw.white : Tw.gray900) : (dark ? Tw.gray400 : Tw.gray600))),
          ),
          const SizedBox(width: 12),
          AdaButton(
            onTap: _loading ? null : _confirm,
            autofocus: true,
            disabledOpacity: .6,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            color: Tw.red600,
            hoverColor: Tw.red700,
            shadow: Tw.shadowSm,
            builder: (_) => Row(mainAxisSize: MainAxisSize.min, children: [
              if (_loading) ...[
                const AdaSpinner(size: 16),
                const SizedBox(width: 8),
                Text('Deleting...'.tr, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
              ] else ...[
                const Icon(LucideIcons.trash2, size: 16, color: Tw.white),
                const SizedBox(width: 8),
                Text(_title, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
              ],
            ]),
          ),
        ]),
      ]),
    );
  }
}
