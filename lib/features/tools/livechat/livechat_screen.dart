import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/popover.dart';
import '../../../core/widgets/tw_breakpoints.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, TwButton, twText;
import '../../shell/page_frame.dart';
import 'livechat_api.dart';
import 'livechat_ui.dart';
import 'livechat_widget_dialog.dart';

/// (LiveChatFeature)/livechat/page.jsx — "Live Chat Widget Management": the
/// widget grid / table with search, status filter, sorting, selection, bulk
/// delete and the per-widget unread message badges.
class LiveChatScreen extends ConsumerStatefulWidget {
  const LiveChatScreen({super.key});

  @override
  ConsumerState<LiveChatScreen> createState() => _LiveChatScreenState();
}

class _Stat {
  const _Stat(this.unread, this.total, this.open);
  final num unread;
  final num total;
  final num open;
}

enum _ToastType { success, error, warning }

class _Toast {
  _Toast(this.id, this.type, this.title, this.message);
  final int id;
  final _ToastType type;
  final String title;
  final String? message;
}

class _LiveChatScreenState extends ConsumerState<LiveChatScreen> {
  List<LiveChatWidget> _data = const [];
  List<Object?> _projects = const [];
  bool _loading = true;
  final List<Object?> _selectedIds = [];
  Map<String, num> _unreadCounts = const {};

  /// null until a count request succeeds → buttons stay "Messages".
  Map<String, _Stat>? _chatStats;
  CollectionView _viewMode = CollectionView.grid;
  final _search = TextEditingController();
  String? _statusFilter;
  int _currentPage = 1;
  int _itemsPerPage = 10;
  String? _sortKey;
  bool _sortAsc = true;

  final List<_Toast> _toasts = [];
  final List<Timer> _timers = [];
  int _toastSeq = 0;

  @override
  void initState() {
    super.initState();
    _fetchAllLiveChats();
    _fetchUnreadCounts();
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    _search.dispose();
    super.dispose();
  }

  void _addToast(_ToastType type, String title, [String? message]) {
    final id = ++_toastSeq;
    setState(() => _toasts.add(_Toast(id, type, title, message)));
    _timers.add(Timer(const Duration(milliseconds: 4000), () {
      if (mounted) setState(() => _toasts.removeWhere((t) => t.id == id));
    }));
  }

  Future<void> _fetchAllLiveChats() async {
    setState(() => _loading = true);
    try {
      final res = await ref.read(liveChatApiProvider).fetchLiveChats();
      if (!mounted) return;
      setState(() {
        _data = res.widgets;
        _projects = res.websites;
      });
    } catch (e) {
      debugPrint('$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _fetchUnreadCounts() async {
    try {
      final body = await ref.read(liveChatApiProvider).messageCount();
      if (!mounted) return;
      if (body['status'] == false) {
        final msg = [lcStr(body['message']), lcStr(body['error'])].whereType<String>().join(' — ');
        _addToast(_ToastType.error, 'Message count failed'.tr, msg.isEmpty ? 'Failed to fetch message count'.tr : msg);
        return;
      }
      final counts = <String, num>{};
      final stats = <String, _Stat>{};
      final data = body['data'];
      final byLivechat = data is Map ? data['by_livechat'] : null;
      if (byLivechat is List) {
        for (final item in byLivechat.whereType<Map>()) {
          final key = '${item['livechat_id']}';
          counts[key] = lcNum(item['unread_messages']);
          stats[key] = _Stat(lcNum(item['unread_messages']), lcNum(item['total_messages']), lcNum(item['open_chats']));
        }
      }
      setState(() {
        _unreadCounts = counts;
        _chatStats = stats;
      });
    } on LcHttpError catch (e) {
      if (!mounted) return;
      final parts = [
        if (e.status != null) '${e.status}',
        e.str('message') ?? lcStr(e.message),
        e.str('error'),
      ].whereType<String>();
      _addToast(_ToastType.error, 'Message count failed'.tr, parts.join(': '));
    }
  }

  // ── Actions ────────────────────────────────────────────────────────────────

  Future<void> _openModal(LiveChatWidget? row) async {
    final message = await showLiveChatWidgetDialog(context, editData: row, projects: _projects);
    if (message == null || !mounted) return;
    showToast(context, message);
    _fetchAllLiveChats();
    _addToast(
      _ToastType.success,
      row != null ? 'Widget updated'.tr : 'Widget created'.tr,
      row != null ? 'Your widget has been updated.'.tr : 'Your new live chat widget is ready.'.tr,
    );
  }

  void _goto(String path) => context.go(path);

  List<_RowAction> get _rowActions => [
        // Labels stay English (`Delete` is compared below); translated where drawn.
        _RowAction(/*tr*/ 'Edit', LucideIcons.pencil, _openModal),
        _RowAction(/*tr*/ 'Code / Embed', LucideIcons.codeXml, (row) => _goto('/livechat/code/${row.id}')),
        _RowAction(/*tr*/ 'Help Vault', LucideIcons.circleHelp, (row) => _goto('/livechat/help-vault/${row.id}')),
        _RowAction(/*tr*/ 'Settings', LucideIcons.settings, (row) => _goto('/livechat/settings/${row.id}')),
        _RowAction(/*tr*/ 'Messages', LucideIcons.messageCircle, (row) => _goto('/livechat/messages/${row.id}')),
        _RowAction(/*tr*/ 'Delete', LucideIcons.trash2, (row) => _confirmDelete(row: row)),
      ];

  Future<void> _confirmDelete({LiveChatWidget? row}) async {
    final bulk = row == null;
    final ids = List<Object?>.from(_selectedIds);
    await showLcDialog<void>(
      context,
      barrierColor: const Color(0x80000000),
      dismissOnBackdrop: true,
      builder: (_) => _DeleteConfirmModal(
        isBulk: bulk,
        count: _selectedIds.length,
        widgetName: row?.name,
        onConfirm: () async {
          final api = ref.read(liveChatApiProvider);
          try {
            if (bulk) {
              await Future.wait(ids.map(api.deleteLiveChat));
              if (mounted) setState(_selectedIds.clear);
            } else {
              await api.deleteLiveChat(row.id);
            }
            await _fetchAllLiveChats();
            if (!mounted) return true;
            if (bulk) {
              _addToast(
                  _ToastType.success,
                  'Widgets deleted'.tr,
                  ids.length == 1
                      ? '1 widget removed successfully.'.tr
                      : '{count} widgets removed successfully.'.trf({'count': ids.length}));
            } else {
              _addToast(_ToastType.success, 'Widget deleted'.tr, '"{name}" has been removed.'.trf({'name': row.name}));
            }
            return true;
          } catch (e) {
            if (mounted) {
              _addToast(_ToastType.error, bulk ? 'Bulk delete failed'.tr : 'Delete failed'.tr,
                  'Something went wrong. Please try again.'.tr);
            }
            return false;
          }
        },
      ),
    );
  }

  // ── Derived data ───────────────────────────────────────────────────────────

  List<LiveChatWidget> get _sorted {
    var d = [..._data];
    final term = _search.text;
    if (term.isNotEmpty) {
      final q = term.toLowerCase();
      d = d.where((r) => ['name', 'email', 'url', 'status'].any((k) => r.field(k)?.toLowerCase().contains(q) ?? false)).toList();
    }
    if (_statusFilter != null) d = d.where((r) => r.status == _statusFilter).toList();
    final key = _sortKey;
    if (key == null) return d;
    // JS `<` / `>` with a stable sort.
    final indexed = d.indexed.toList()
      ..sort((x, y) {
        final a = x.$2.field(key) ?? '';
        final b = y.$2.field(key) ?? '';
        final c = a.compareTo(b);
        if (c != 0) return _sortAsc ? c : -c;
        return x.$1.compareTo(y.$1);
      });
    return indexed.map((e) => e.$2).toList();
  }

  bool _isSelected(Object? id) => _selectedIds.any((s) => '$s' == '$id');

  void _toggleSelect(Object? id) => setState(() {
        if (_isSelected(id)) {
          _selectedIds.removeWhere((s) => '$s' == '$id');
        } else {
          _selectedIds.add(id);
        }
      });

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final sorted = _sorted;
    final totalPages = (sorted.length / _itemsPerPage).ceil();
    final start = (_currentPage - 1) * _itemsPerPage;
    final paginated = start < 0 || start >= sorted.length
        ? <LiveChatWidget>[]
        : sorted.sublist(start, math.min(start + _itemsPerPage, sorted.length));
    final allPageSelected = paginated.isNotEmpty && paginated.every((r) => _isSelected(r.id));
    final someSelected = _selectedIds.isNotEmpty;
    final selectedLabel = '{count} selected'.trf({'count': _selectedIds.length});

    void toggleSelectAll() => setState(() {
          if (allPageSelected) {
            _selectedIds.removeWhere((id) => paginated.any((r) => '${r.id}' == '$id'));
          } else {
            for (final r in paginated) {
              if (!_isSelected(r.id)) _selectedIds.add(r.id);
            }
          }
        });

    final borderColor = dark ? Tw.darkBorder : Tw.gray200;

    final card = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Filters bar
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: borderColor))),
          child: Align(
            alignment: Alignment.centerLeft,
            child: _StatusFilter(
              value: _statusFilter,
              onChanged: (v) => setState(() {
                _statusFilter = v;
                _currentPage = 1;
              }),
            ),
          ),
        ),
        // Controls bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: borderColor))),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 12,
            children: [
              Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, runSpacing: 12, children: [
                Row(mainAxisSize: MainAxisSize.min, children: [
                  LcSelect<int>(
                    value: _itemsPerPage,
                    matchWidth: false,
                    panelWidth: 72,
                    options: const [LcOption(5, '5'), LcOption(10, '10'), LcOption(25, '25'), LcOption(50, '50')],
                    onChanged: (v) => setState(() {
                      _itemsPerPage = v;
                      _currentPage = 1;
                    }),
                    trigger: (label, open, hover, focused) => lcSelectBox(context,
                        label: label,
                        open: open,
                        focused: focused,
                        tone: LcInputTone.white,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        expand: false),
                  ),
                  const SizedBox(width: 8),
                  Text('per page'.tr, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
                ]),
                if (someSelected)
                  TwButton(
                    onTap: () => _confirmDelete(),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    color: Tw.red600,
                    hoverColor: Tw.red700,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(LucideIcons.trash2, size: 16, color: Tw.white),
                      const SizedBox(width: 8),
                      Text('Delete {count} selected'.trf({'count': _selectedIds.length}),
                          style: twText(14, weight: FontWeight.w600, color: Tw.white)),
                    ]),
                  ),
              ]),
              Row(mainAxisSize: MainAxisSize.min, children: [
                if (!isPhone(context)) Text('Search:'.tr, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
                const SizedBox(width: 8),
                SizedBox(
                  width: isPhone(context) ? 150 : 224,
                  child: LcInput(
                    controller: _search,
                    tone: LcInputTone.white,
                    focusBorder: false,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    placeholder: 'Search widgets...'.tr,
                    onChanged: (_) => setState(() => _currentPage = 1),
                  ),
                ),
                const SizedBox(width: 12),
                _ViewToggle(value: _viewMode, onChanged: (v) => setState(() => _viewMode = v)),
              ]),
            ],
          ),
        ),
        if (_viewMode == CollectionView.grid)
          _Grid(
            loading: _loading,
            rows: paginated,
            actions: _rowActions,
            isSelected: (r) => _isSelected(r.id),
            onSelect: (r) => _toggleSelect(r.id),
            unread: (r) => _unreadCounts[r.idKey] ?? 0,
            total: (r) => _chatStats == null ? null : (_chatStats![r.idKey]?.total ?? 0),
            onMessages: (r) => _goto('/livechat/messages/${r.id}'),
          )
        else
          _Table(
            loading: _loading,
            rows: paginated,
            actions: _rowActions,
            isSelected: (r) => _isSelected(r.id),
            onSelect: (r) => _toggleSelect(r.id),
            allSelected: allPageSelected,
            onSelectAll: toggleSelectAll,
            unread: (r) => _unreadCounts[r.idKey] ?? 0,
            total: (r) => _chatStats == null ? null : (_chatStats![r.idKey]?.total ?? 0),
            onMessages: (r) => _goto('/livechat/messages/${r.id}'),
            sortKey: _sortKey,
            sortAsc: _sortAsc,
            onSort: (key) => setState(() {
              _sortAsc = !(_sortKey == key && _sortAsc);
              _sortKey = key;
            }),
          ),
        // Pagination
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: borderColor))),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              Text.rich(TextSpan(
                style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray400 : Tw.gray600),
                children: [
                  TextSpan(
                      text: 'Showing {start} to {end} of {total} entries'.trf({
                    'start': sorted.isEmpty ? 0 : (_currentPage - 1) * _itemsPerPage + 1,
                    'end': math.min(_currentPage * _itemsPerPage, sorted.length),
                    'total': sorted.length,
                  })),
                  if (someSelected)
                    TextSpan(
                        text: '  · $selectedLabel',
                        style: twText(14, weight: FontWeight.w600, color: Lc.blue600)),
                ],
              )),
              _PagerButtons(
                page: _currentPage,
                totalPages: totalPages,
                onChange: (p) => setState(() => _currentPage = p),
              ),
            ],
          ),
        ),
      ]),
    );

    return Stack(children: [
      PageFrame(children: [
        Breadcrumb(items: [Crumb('Livechat'.tr)]),
        const SizedBox(height: 24),
        LcPageHeader(
          title: 'Live Chat Widget Management'.tr,
          subtitle: 'Effortlessly Organize and Customize Your Live Chat Widgets'.tr,
          subtitleGap: 4,
          trailing: LcPrimaryPill(
            label: 'Create Livechat Widget'.tr,
            icon: LucideIcons.plus,
            iconSize: 20,
            onTap: () => _openModal(null),
          ),
        ),
        const SizedBox(height: 24),
        card,
        const SizedBox(height: 48),
      ]),
      Positioned(
        top: 20,
        right: 20,
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final t in _toasts)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _ToastCard(toast: t, onClose: () => setState(() => _toasts.remove(t))),
            ),
        ]),
      ),
    ]);
  }
}

class _RowAction {
  const _RowAction(this.label, this.icon, this.onTap);
  final String label;
  final IconData icon;
  final void Function(LiveChatWidget row) onTap;
}

// ── Toast ────────────────────────────────────────────────────────────────────

class _ToastCard extends StatelessWidget {
  const _ToastCard({required this.toast, required this.onClose});

  final _Toast toast;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final (icon, color) = switch (toast.type) {
      _ToastType.success => (LucideIcons.circleCheck, Lc.green500),
      _ToastType.error => (LucideIcons.circleX, Tw.red500),
      _ToastType.warning => (LucideIcons.triangleAlert, Lc.yellow500),
    };
    return Material(
      type: MaterialType.transparency,
      child: Container(
        width: 320,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: dark ? Tw.gray900 : Tw.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
          boxShadow: Tw.shadow2xl,
        ),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(width: 3, color: color),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(icon, size: 20, color: color),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(toast.title,
                          style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
                      if (toast.message != null && toast.message!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(toast.message!, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
                      ],
                    ]),
                  ),
                  const SizedBox(width: 12),
                  Hoverable(
                    tooltip: 'Dismiss'.tr,
                    onTap: onClose,
                    builder: (h) => Icon(LucideIcons.x,
                        size: 16, color: h ? (dark ? Tw.gray200 : Tw.gray600) : Tw.gray400),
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

// ── Delete modal ─────────────────────────────────────────────────────────────

class _DeleteConfirmModal extends StatefulWidget {
  const _DeleteConfirmModal({required this.isBulk, required this.count, required this.widgetName, required this.onConfirm});

  final bool isBulk;
  final int count;
  final String? widgetName;

  /// Resolves true when the modal should close.
  final Future<bool> Function() onConfirm;

  @override
  State<_DeleteConfirmModal> createState() => _DeleteConfirmModalState();
}

class _DeleteConfirmModalState extends State<_DeleteConfirmModal> {
  bool _loading = false;

  Future<void> _confirm() async {
    setState(() => _loading = true);
    lcSetBusy(context, true);
    final close = await widget.onConfirm();
    if (!mounted) return;
    lcSetBusy(context, false);
    setState(() => _loading = false);
    if (close) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final count = widget.count;
    final title = widget.isBulk
        ? (count == 1 ? 'Delete 1 Widget'.tr : 'Delete {count} Widgets'.trf({'count': count}))
        : 'Delete Widget'.tr;
    // One sentence for translators; the bold target goes where {target} is.
    final sentence = 'Are you sure you want to delete {target}? This action cannot be undone.'.tr.split('{target}');
    final strong = twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900);
    return LcDialogCard(
      width: 448,
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Column(children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
                shape: BoxShape.circle, color: dark ? Tw.red900.withValues(alpha: .3) : Lc.red100),
            child: Icon(LucideIcons.trash2, size: 24, color: dark ? Tw.red400 : Tw.red600),
          ),
          const SizedBox(height: 12),
          Text(title, style: twText(20, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
          const SizedBox(height: 12),
          Text.rich(
            TextSpan(style: twText(14, color: dark ? Tw.gray400 : Tw.gray600), children: [
              TextSpan(text: sentence.first),
              if (widget.isBulk)
                TextSpan(text: '{count} selected widgets'.trf({'count': count}), style: strong)
              else
                TextSpan(text: '"${widget.widgetName ?? ''}"', style: strong),
              if (sentence.length > 1) TextSpan(text: sentence.sublist(1).join()),
            ]),
            textAlign: TextAlign.center,
          ),
        ]),
        const SizedBox(height: 28),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          Hoverable(
            onTap: _loading ? null : () => Navigator.of(context).pop(),
            builder: (h) => Opacity(
              opacity: _loading ? .5 : 1,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                decoration: BoxDecoration(
                  color: h && !_loading ? (dark ? Tw.gray800 : Tw.gray100) : Tw.gray200,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('Cancel'.tr,
                    style: twText(14,
                        weight: FontWeight.w500,
                        color: h && !_loading ? (dark ? Tw.white : Tw.gray900) : (dark ? Tw.gray400 : Tw.gray600))),
              ),
            ),
          ),
          const SizedBox(width: 12),
          TwButton(
            autofocus: true,
            onTap: _loading ? null : _confirm,
            disabledOpacity: .6,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            color: Tw.red600,
            hoverColor: Tw.red700,
            shadow: Tw.shadowSm,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (_loading) const LcSpinner(size: 16) else const Icon(LucideIcons.trash2, size: 16, color: Tw.white),
              const SizedBox(width: 8),
              Text(_loading ? 'Deleting...'.tr : title, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
            ]),
          ),
        ]),
      ]),
    );
  }
}

// ── Toolbar pieces ───────────────────────────────────────────────────────────

class _StatusFilter extends StatefulWidget {
  const _StatusFilter({required this.value, required this.onChanged});

  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  State<_StatusFilter> createState() => _StatusFilterState();
}

class _StatusFilterState extends State<_StatusFilter> {
  final _nodes = [FocusNode(), FocusNode(), FocusNode()];

  @override
  void dispose() {
    for (final n in _nodes) {
      n.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    // Status values are the server's; translated only where drawn.
    const values = [null, /*tr*/ 'Active', /*tr*/ 'Inactive'];
    return Popover(
      offset: const Offset(0, 8),
      anchor: (context, toggle, open) => LcFocusable(
        onActivate: toggle,
        builder: (hover, focused) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: hover ? (dark ? Tw.gray700 : Tw.gray200) : (dark ? Tw.darkBg : Tw.gray100),
            borderRadius: BorderRadius.circular(999),
            boxShadow: focused ? const [BoxShadow(color: Lc.blue500, spreadRadius: 2)] : null,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(widget.value != null ? 'Status: {status}'.trf({'status': widget.value!.tr}) : 'Widget Status'.tr,
                style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700)),
            const SizedBox(width: 8),
            Icon(LucideIcons.chevronDown, size: 16, color: dark ? Tw.gray300 : Tw.gray700),
          ]),
        ),
      ),
      panel: (context, close) => _MenuCard(
        width: 192,
        padding: const EdgeInsets.all(8),
        shadow: Tw.shadowLg,
        child: LcMenuPanel(
          initial: _nodes[values.indexOf(widget.value)],
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, v) in values.indexed)
              LcMenuItem(
                focusNode: _nodes[i],
                onTap: () {
                  close();
                  widget.onChanged(v);
                },
                builder: (h) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: h ? (dark ? Tw.darkBg : Tw.gray100) : null,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(v?.tr ?? 'All'.tr,
                      style: twText(14,
                          weight: widget.value == v ? FontWeight.w600 : null,
                          color: widget.value == v ? Lc.blue600 : (dark ? Tw.white : Tw.gray900))),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

class _MenuCard extends StatelessWidget {
  const _MenuCard({required this.child, required this.width, this.padding, this.shadow = Tw.shadowXl});

  final Widget child;
  final double width;
  final EdgeInsets? padding;
  final List<BoxShadow> shadow;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      width: width,
      padding: padding,
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
        boxShadow: shadow,
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}

class _ViewToggle extends StatelessWidget {
  const _ViewToggle({required this.value, required this.onChanged});

  final CollectionView value;
  final ValueChanged<CollectionView> onChanged;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    Widget btn(CollectionView v, IconData icon, String title) => LcFocusable(
          tooltip: title,
          onActivate: () => onChanged(v),
          builder: (hover, focused) {
            final active = value == v;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: active ? (dark ? Tw.darkCard : Tw.white) : null,
                borderRadius: BorderRadius.circular(4),
                boxShadow: [...?(active ? Tw.shadowSm : null), if (focused) const BoxShadow(color: Lc.blue500, spreadRadius: 2)],
              ),
              child: Icon(icon,
                  size: 16,
                  color: active
                      ? Lc.blue600
                      : hover
                          ? (dark ? Tw.gray200 : Tw.gray700)
                          : (dark ? Tw.gray400 : Tw.gray500)),
            );
          },
        );
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: dark ? Tw.darkBg : Tw.gray100,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        btn(CollectionView.grid, LucideIcons.grid3x3, 'Grid view'.tr),
        const SizedBox(width: 4),
        btn(CollectionView.list, LucideIcons.list, 'List view'.tr),
      ]),
    );
  }
}

/// « ‹ [page] › » — only the current page number is shown.
class _PagerButtons extends StatelessWidget {
  const _PagerButtons({required this.page, required this.totalPages, required this.onChange});

  final int page;
  final int totalPages;
  final ValueChanged<int> onChange;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final buttons = [
      ('«', page == 1 ? null : () => onChange(1), false, 'First page'.tr),
      ('‹', page == 1 ? null : () => onChange(math.max(1, page - 1)), false, 'Previous page'.tr),
      ('$page', null, true, null),
      ('›', page == totalPages ? null : () => onChange(math.min(totalPages, page + 1)), false, 'Next page'.tr),
      ('»', page == totalPages ? null : () => onChange(totalPages), false, 'Last page'.tr),
    ];
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (final (i, (label, onTap, active, tip)) in buttons.indexed)
        LcFocusable(
          tooltip: tip,
          onActivate: active ? null : onTap,
          cursor: active ? SystemMouseCursors.basic : (onTap == null ? SystemMouseCursors.forbidden : null),
          builder: (hover, focused) {
            final radius = BorderRadius.horizontal(
              left: i == 0 ? const Radius.circular(8) : Radius.zero,
              right: i == 4 ? const Radius.circular(8) : Radius.zero,
            );
            final disabled = !active && onTap == null;
            return Opacity(
              opacity: disabled ? .4 : 1,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: active
                      ? Tw.primary600
                      : dark
                          ? (hover ? Tw.gray700 : Tw.gray800)
                          : (hover ? Tw.gray50 : null),
                  borderRadius: radius,
                  border: Border.all(color: active ? Tw.primary600 : (dark ? Tw.darkBorder : Tw.gray300)),
                  boxShadow: focused ? const [BoxShadow(color: Lc.blue500, spreadRadius: 2)] : null,
                ),
                child: Text(label,
                    style: twText(14,
                        weight: active ? FontWeight.w600 : null,
                        color: active ? Tw.white : (dark ? Tw.white : Tw.gray900))),
              ),
            );
          },
        ),
    ]);
  }
}

// ── Message link ─────────────────────────────────────────────────────────────

/// MessageLink: always visible; a pulsing red pill while there are unread
/// messages, otherwise a quiet "N messages · all read" pill.
class _MessageLink extends StatelessWidget {
  const _MessageLink({required this.unread, required this.total, required this.onTap});

  final num unread;

  /// null = counts unavailable.
  final num? total;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    if (unread > 0) {
      final label = unread > 99 ? '99+' : unread > 9 ? '9+' : _numText(unread);
      return LcFocusable(
        tooltip: unread == 1
            ? '{count} unread message — click to view'.trf({'count': label})
            : '{count} unread messages — click to view'.trf({'count': label}),
        onActivate: onTap,
        builder: (hover, focused) => _UnreadPill(label: label, hover: hover),
      );
    }
    final known = total != null;
    final plainLabel = !known
        ? 'Messages'.tr
        : total == 0
            ? 'No messages'.tr
            : total == 1
                ? '1 message · all read'.tr
                : '{count} messages · all read'.trf({'count': _numText(total!)});
    final title = !known ? 'Message counts unavailable — click to view'.tr : plainLabel;
    return LcFocusable(
      tooltip: title,
      onActivate: onTap,
      builder: (hover, focused) {
        final fg = hover ? (dark ? Lc.blue400 : Lc.blue600) : Tw.gray400;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: hover ? (dark ? Lc.blue900.withValues(alpha: .2) : Lc.blue50) : null,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            AnimatedScale(
              scale: hover ? 1.1 : 1,
              duration: const Duration(milliseconds: 150),
              child: Icon(LucideIcons.messageCircle, size: 14, color: fg),
            ),
            const SizedBox(width: 6),
            Text(plainLabel, softWrap: false, style: twText(11, lineHeight: 11, weight: FontWeight.w500, color: fg)),
          ]),
        );
      },
    );
  }
}

String _numText(num n) => n is int || n == n.roundToDouble() ? '${n.round()}' : '$n';

/// livechat-pulse (red box-shadow ring), livechat-ping (the ring scaling out)
/// and livechat-icon-blink, all on a 2s loop.
class _UnreadPill extends StatefulWidget {
  const _UnreadPill({required this.label, required this.hover});

  final String label;
  final bool hover;

  @override
  State<_UnreadPill> createState() => _UnreadPillState();
}

class _UnreadPillState extends State<_UnreadPill> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = Curves.easeInOut.transform(_c.value);
        // ping: scale 1 → 1.7 and opacity .7 → 0 by 60%, back by 100%.
        final pingT = t < .6 ? t / .6 : (1 - t) / .4;
        final pulseT = t < .55 ? t / .55 : (1 - t) / .45;
        final blinkT = t < .5 ? t / .5 : (1 - t) / .5;
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            boxShadow: [
              BoxShadow(color: Tw.red500.withValues(alpha: .55 * (1 - pulseT)), spreadRadius: 8 * pulseT),
            ],
          ),
          child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
            Positioned.fill(
              child: Transform.scale(
                scale: 1 + .7 * pingT,
                child: Opacity(
                  opacity: (.7 * (1 - pingT)).clamp(0, 1),
                  child: Container(
                    decoration: BoxDecoration(color: Tw.red400, borderRadius: BorderRadius.circular(999)),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Opacity(
                  opacity: 1 - .25 * blinkT,
                  child: Transform.scale(
                    scale: 1 + .15 * blinkT,
                    child: const Icon(LucideIcons.messageCircle, size: 14, color: Tw.white),
                  ),
                ),
                const SizedBox(width: 6),
                Text('{count} unread'.trf({'count': widget.label}),
                    softWrap: false, style: twText(11, lineHeight: 11, weight: FontWeight.w700, color: Tw.white)),
              ]),
            ),
          ]),
        );
      },
      // The red base sits under the ping ring.
    ).withRedBase(widget.hover);
  }
}

extension on Widget {
  /// `bg-red-500 hover:bg-red-600` behind the pill.
  Widget withRedBase(bool hover) => DecoratedBox(
        decoration: BoxDecoration(color: hover ? Tw.red600 : Tw.red500, borderRadius: BorderRadius.circular(999)),
        child: this,
      );
}

// ── Shimmer skeletons ────────────────────────────────────────────────────────

/// livechat-shimmer: a 400px light band sweeping across, repeating.
class _Shimmer extends StatefulWidget {
  const _Shimmer({required this.child, this.delay = 0, this.alpha = .4});

  final Widget child;
  final double delay;
  final double alpha;

  @override
  State<_Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<_Shimmer> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        widget.child,
        Positioned.fill(
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) => CustomPaint(
              painter: _ShimmerPainter(((_c.value - widget.delay / 1.4) % 1), widget.alpha),
            ),
          ),
        ),
      ]);
}

class _ShimmerPainter extends CustomPainter {
  const _ShimmerPainter(this.t, this.alpha);

  final double t;
  final double alpha;

  @override
  void paint(Canvas canvas, Size size) {
    final x = -400 + 800 * Curves.easeInOut.transform(t);
    final shader = LinearGradient(
      colors: [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: alpha), Colors.white.withValues(alpha: 0)],
      tileMode: TileMode.repeated,
    ).createShader(Rect.fromLTWH(x, 0, 400, size.height));
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_ShimmerPainter old) => old.t != t;
}

class _SkeletonCard extends StatelessWidget {
  const _SkeletonCard();

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final block = dark ? Tw.gray700 : Tw.gray200;
    final soft = dark ? Tw.gray800 : Tw.gray100;
    Widget bar(double h, {double? w, double? frac, Color? color, double r = 4}) => FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: frac,
          child: Container(
              width: w, height: h, decoration: BoxDecoration(color: color ?? soft, borderRadius: BorderRadius.circular(r))),
        );
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? Tw.darkBorder : Tw.gray100, width: 2),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Shimmer(
          child: Container(
            height: 112,
            color: soft,
            child: Stack(children: [
              Center(
                child: Container(
                    width: 56, height: 56, decoration: BoxDecoration(color: block, borderRadius: BorderRadius.circular(16))),
              ),
              Positioned(
                top: 12,
                right: 12,
                child: Container(
                    width: 56, height: 20, decoration: BoxDecoration(color: block, borderRadius: BorderRadius.circular(999))),
              ),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: .75,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: _Shimmer(delay: .1, child: Container(height: 16, color: block)),
              ),
            ),
            const SizedBox(height: 12),
            bar(12),
            const SizedBox(height: 8),
            bar(12, frac: 5 / 6),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.only(top: 12),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: dark ? Tw.darkBorder : Tw.gray100))),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Container(width: 96, height: 12, decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(4))),
                Container(width: 80, height: 24, decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(999))),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}

// ── Grid view ────────────────────────────────────────────────────────────────

class _Grid extends StatelessWidget {
  const _Grid({
    required this.loading,
    required this.rows,
    required this.actions,
    required this.isSelected,
    required this.onSelect,
    required this.unread,
    required this.total,
    required this.onMessages,
  });

  final bool loading;
  final List<LiveChatWidget> rows;
  final List<_RowAction> actions;
  final bool Function(LiveChatWidget) isSelected;
  final void Function(LiveChatWidget) onSelect;
  final num Function(LiveChatWidget) unread;
  final num? Function(LiveChatWidget) total;
  final void Function(LiveChatWidget) onMessages;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final cols = twColumns(context, md: 2, lg: 4);
    final List<Widget> cells;
    if (loading) {
      cells = List.generate(8, (_) => const _SkeletonCard());
    } else if (rows.isEmpty) {
      final c = dark ? Tw.gray600 : Tw.gray400;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 80),
        child: Column(children: [
          Icon(LucideIcons.messageCircle, size: 48, color: c.withValues(alpha: .3)),
          const SizedBox(height: 12),
          Text('No widgets found'.tr, style: twText(14, weight: FontWeight.w500, color: c)),
        ]),
      );
    } else {
      cells = [
        for (final r in rows)
          _WidgetCard(
            key: ValueKey(r.idKey),
            row: r,
            actions: actions,
            selected: isSelected(r),
            onSelect: () => onSelect(r),
            unread: unread(r),
            total: total(r),
            onMessages: () => onMessages(r),
          ),
      ];
    }
    final gridRows = <Widget>[];
    for (var i = 0; i < cells.length; i += cols) {
      if (gridRows.isNotEmpty) gridRows.add(const SizedBox(height: 16));
      gridRows.add(IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var c = 0; c < cols; c++) ...[
            if (c > 0) const SizedBox(width: 16),
            Expanded(child: i + c < cells.length ? cells[i + c] : const SizedBox()),
          ],
        ]),
      ));
    }
    return Padding(padding: const EdgeInsets.all(16), child: Column(children: gridRows));
  }
}

class _WidgetCard extends StatefulWidget {
  const _WidgetCard({
    super.key,
    required this.row,
    required this.actions,
    required this.selected,
    required this.onSelect,
    required this.unread,
    required this.total,
    required this.onMessages,
  });

  final LiveChatWidget row;
  final List<_RowAction> actions;
  final bool selected;
  final VoidCallback onSelect;
  final num unread;
  final num? total;
  final VoidCallback onMessages;

  @override
  State<_WidgetCard> createState() => _WidgetCardState();
}

class _WidgetCardState extends State<_WidgetCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final row = widget.row;
    final selected = widget.selected;
    final active = row.status == 'Active';
    final lift = _hover && !selected;

    Widget info(String label, String? value) => Row(children: [
          SizedBox(
            width: 40,
            child: Text(label,
                style: twText(10, lineHeight: 16, weight: FontWeight.w500, color: dark ? Tw.gray500 : Tw.gray400)
                    .copyWith(letterSpacing: .25)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(value ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: twText(12, color: dark ? Tw.gray300 : Tw.gray700)),
          ),
        ]);

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        transform: Matrix4.translationValues(0, lift ? -2 : 0, 0),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: dark ? Tw.darkCard : Tw.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? Lc.blue500 : (dark ? Tw.darkBorder : Tw.gray200), width: 2),
          boxShadow: _hover
              ? Tw.shadowLg
              : selected
                  ? [
                      BoxShadow(
                          color: dark ? Lc.blue900.withValues(alpha: .2) : Lc.blue200.withValues(alpha: .6),
                          blurRadius: 6,
                          offset: const Offset(0, 4),
                          spreadRadius: -1),
                    ]
                  : null,
        ),
        child: Stack(children: [
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // Header
            Container(
              height: 112,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: dark ? const [Tw.gray800, Tw.gray900] : const [Lc.blue50, Lc.indigo50],
                ),
              ),
              child: Stack(children: [
                Center(
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: active ? Lc.blue600 : Tw.gray400,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: Tw.shadowMd,
                    ),
                    child: const Icon(LucideIcons.messageCircle, size: 28, color: Tw.white),
                  ),
                ),
                Positioned(
                  top: 12,
                  right: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                    decoration: BoxDecoration(
                      color: active
                          ? (dark ? Lc.green900.withValues(alpha: .4) : Lc.green100)
                          : (dark ? Tw.gray700 : Tw.gray100),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(row.status.tr,
                        style: twText(11,
                            lineHeight: 16,
                            weight: FontWeight.w600,
                            color: active ? (dark ? Lc.green400 : Lc.green700) : (dark ? Tw.gray400 : Tw.gray600))),
                  ),
                ),
              ]),
            ),
            // Body
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Text(row.name ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: twText(14, lineHeight: 19.25, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
                    ),
                    const SizedBox(width: 8),
                    _ActionsMenu(row: row, actions: widget.actions, iconSize: 16, light: true),
                  ]),
                  const SizedBox(height: 12),
                  info('EMAIL'.tr, row.email),
                  const SizedBox(height: 8),
                  info('URL'.tr, row.url),
                  const SizedBox(height: 12),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.only(top: 12),
                    decoration: BoxDecoration(border: Border(top: BorderSide(color: dark ? Tw.darkBorder : Tw.gray100))),
                    child: Row(children: [
                      Expanded(
                        child: Text(row.dateCreated, style: twText(11, lineHeight: 16, color: dark ? Tw.gray500 : Tw.gray400)),
                      ),
                      const SizedBox(width: 8),
                      _MessageLink(unread: widget.unread, total: widget.total, onTap: widget.onMessages),
                    ]),
                  ),
                ]),
              ),
            ),
          ]),
          Positioned(
            top: 12,
            left: 12,
            child: LcCheckbox(value: selected, onChanged: widget.onSelect, tooltip: selected ? 'Deselect'.tr : 'Select'.tr),
          ),
        ]),
      ),
    );
  }
}

/// The `MoreHorizontal` button and its portal dropdown of row actions.
class _ActionsMenu extends StatefulWidget {
  const _ActionsMenu({required this.row, required this.actions, required this.iconSize, this.light = false});

  final LiveChatWidget row;
  final List<_RowAction> actions;
  final double iconSize;

  /// Card variant: `text-gray-400 dark:text-gray-500`; table: gray-500 / gray-400.
  final bool light;

  @override
  State<_ActionsMenu> createState() => _ActionsMenuState();
}

class _ActionsMenuState extends State<_ActionsMenu> {
  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final iconColor = widget.light ? (dark ? Tw.gray500 : Tw.gray400) : (dark ? Tw.gray400 : Tw.gray500);
    return LcFlipMenu(
      panelHeight: widget.actions.length * 40 + 16,
      anchor: (context, toggle, open) => LcFocusable(
        tooltip: 'Actions'.tr,
        onActivate: toggle,
        builder: (hover, focused) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: hover || open ? (dark ? Tw.darkBg : Tw.gray100) : null,
            borderRadius: BorderRadius.circular(8),
            boxShadow: focused ? const [BoxShadow(color: Lc.blue500, spreadRadius: 2)] : null,
          ),
          child: Icon(LucideIcons.ellipsis, size: widget.iconSize, color: iconColor),
        ),
      ),
      panel: (context, close) => _MenuCard(
        width: 192,
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: LcMenuPanel(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final a in widget.actions)
              LcMenuItem(
                onTap: () {
                  close();
                  a.onTap(widget.row);
                },
                builder: (h) {
                  final danger = a.label == 'Delete';
                  final fg = danger ? (dark ? Tw.red400 : Tw.red600) : (dark ? Tw.white : Tw.gray900);
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    color: h ? (danger ? (dark ? Tw.red900.withValues(alpha: .2) : Tw.red50) : (dark ? Tw.darkBg : Tw.gray50)) : null,
                    child: Row(children: [
                      Icon(a.icon, size: 16, color: fg),
                      const SizedBox(width: 10),
                      Expanded(child: Text(a.label.tr, style: twText(14, color: fg))),
                    ]),
                  );
                },
              ),
          ]),
        ),
      ),
    );
  }
}

// ── Table view ───────────────────────────────────────────────────────────────

class _Col {
  const _Col(this.key, this.label, {this.sortable = true, this.flex, this.width});
  final String key;
  final String label;
  final bool sortable;
  final double? flex;
  final double? width;
}

const _columns = [
  _Col('name', /*tr*/ 'Name', flex: 1.1),
  _Col('email', /*tr*/ 'Email', flex: 1.4),
  _Col('url', /*tr*/ 'URL', flex: 1.4),
  _Col('status', /*tr*/ 'Status', width: 110),
  _Col('messages', /*tr*/ 'Messages', sortable: false, width: 200),
  _Col('dateCreated', /*tr*/ 'Date Created', width: 160),
];

class _Table extends StatelessWidget {
  const _Table({
    required this.loading,
    required this.rows,
    required this.actions,
    required this.isSelected,
    required this.onSelect,
    required this.allSelected,
    required this.onSelectAll,
    required this.unread,
    required this.total,
    required this.onMessages,
    required this.sortKey,
    required this.sortAsc,
    required this.onSort,
  });

  final bool loading;
  final List<LiveChatWidget> rows;
  final List<_RowAction> actions;
  final bool Function(LiveChatWidget) isSelected;
  final void Function(LiveChatWidget) onSelect;
  final bool allSelected;
  final VoidCallback onSelectAll;
  final num Function(LiveChatWidget) unread;
  final num? Function(LiveChatWidget) total;
  final void Function(LiveChatWidget) onMessages;
  final String? sortKey;
  final bool sortAsc;
  final ValueChanged<String> onSort;

  static const _minWidth = 960.0;

  Widget _cells(List<Widget> cells) => Row(children: [
        SizedBox(width: 64, child: cells[0]),
        for (final (i, c) in _columns.indexed)
          c.width != null ? SizedBox(width: c.width, child: cells[i + 1]) : Expanded(flex: (c.flex! * 100).round(), child: cells[i + 1]),
        SizedBox(width: 108, child: cells.last),
      ]);

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final divider = dark ? Tw.darkBorder : Tw.gray100;
    final headStyle = twText(12, weight: FontWeight.w700, color: dark ? Tw.gray300 : Tw.gray600).copyWith(letterSpacing: .3);

    final header = Container(
      color: dark ? Tw.darkBg : Tw.gray50,
      child: _cells([
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          child: Align(
            alignment: Alignment.centerLeft,
            child: LcCheckbox(value: allSelected, onChanged: onSelectAll, tooltip: 'Select all on this page'.tr),
          ),
        ),
        for (final c in _columns)
          Hoverable(
            onTap: c.sortable ? () => onSort(c.key) : null,
            builder: (hover) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              color: c.sortable && hover ? (dark ? Tw.gray700 : Tw.gray100) : null,
              child: Row(children: [
                Flexible(child: Text(c.label.tr.toUpperCase(), style: headStyle, overflow: TextOverflow.ellipsis)),
                if (c.sortable && sortKey == c.key) ...[
                  const SizedBox(width: 6),
                  Icon(sortAsc ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                      size: 14, color: dark ? Tw.gray300 : Tw.gray600),
                ],
              ]),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          child: Text('ACTIONS'.tr, style: headStyle, softWrap: false),
        ),
      ]),
    );

    final List<Widget> body;
    if (loading) {
      body = [
        for (var i = 0; i < 5; i++)
          Container(
            decoration: BoxDecoration(
              color: dark ? Tw.darkBg : null,
              border: Border(bottom: BorderSide(color: divider)),
            ),
            child: _cells([
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                      width: 16, height: 16, decoration: BoxDecoration(color: dark ? Tw.gray700 : Tw.gray200, borderRadius: BorderRadius.circular(4))),
                ),
              ),
              for (final (j, w) in [80.0, 140.0, 120.0, 60.0, 80.0, 90.0].indexed)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: _Shimmer(
                        delay: j * .05,
                        alpha: .5,
                        child: Container(width: w, height: 14, color: dark ? Tw.gray700 : Tw.gray200),
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                      width: 32, height: 32, decoration: BoxDecoration(color: dark ? Tw.gray700 : Tw.gray200, borderRadius: BorderRadius.circular(8))),
                ),
              ),
            ]),
          ),
      ];
    } else if (rows.isEmpty) {
      final c = dark ? Tw.gray600 : Tw.gray400;
      body = [
        Container(
          color: dark ? Tw.darkBg : null,
          padding: const EdgeInsets.symmetric(vertical: 64),
          child: Column(children: [
            Icon(LucideIcons.messageCircle, size: 40, color: c.withValues(alpha: .3)),
            const SizedBox(height: 8),
            Text('No widgets found'.tr, style: twText(14, color: c)),
          ]),
        ),
      ];
    } else {
      body = [
        for (final (i, r) in rows.indexed)
          _TableRow(
            key: ValueKey(r.idKey),
            selected: isSelected(r),
            last: i == rows.length - 1,
            builder: (cellStyle) => _cells([
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                child: Align(alignment: Alignment.centerLeft, child: LcCheckbox(value: isSelected(r), onChanged: () => onSelect(r))),
              ),
              for (final c in _columns)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: switch (c.key) {
                      'status' => _StatusChip(status: r.status),
                      'messages' => _MessageLink(unread: unread(r), total: total(r), onTap: () => onMessages(r)),
                      _ => Text(r.field(c.key) ?? '', style: cellStyle),
                    },
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                child: Align(alignment: Alignment.centerLeft, child: _ActionsMenu(row: r, actions: actions, iconSize: 20)),
              ),
            ]),
          ),
      ];
    }

    final table = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [header, ...body]);
    return LayoutBuilder(builder: (context, box) {
      if (box.maxWidth >= _minWidth) return table;
      return SingleChildScrollView(scrollDirection: Axis.horizontal, child: SizedBox(width: _minWidth, child: table));
    });
  }
}

class _TableRow extends StatefulWidget {
  const _TableRow({super.key, required this.selected, required this.last, required this.builder});

  final bool selected;
  final bool last;
  final Widget Function(TextStyle cellStyle) builder;

  @override
  State<_TableRow> createState() => _TableRowState();
}

class _TableRowState extends State<_TableRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final bg = _hover
        ? (dark ? Tw.gray800 : Tw.gray50)
        : widget.selected
            ? (dark ? Lc.blue900.withValues(alpha: .1) : Lc.blue50)
            : (dark ? Tw.darkBg : null);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          color: bg,
          border: widget.last ? null : Border(bottom: BorderSide(color: dark ? Tw.darkBorder : Tw.gray100)),
        ),
        child: widget.builder(twText(14, color: dark ? Tw.white : Tw.gray900)),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final active = status == 'Active';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: active ? (dark ? Lc.green900.withValues(alpha: .3) : Lc.green100) : (dark ? Tw.gray700 : Tw.gray100),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(status.tr,
          style: twText(12,
              weight: FontWeight.w600,
              color: active ? (dark ? Lc.green400 : Lc.green700) : (dark ? Tw.gray300 : Tw.gray600))),
    );
  }
}
