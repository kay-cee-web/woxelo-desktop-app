import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart' show kTouchUi;
import '../../../core/widgets/ui_kit.dart';
import '../../content/blog/blog_html.dart' show htmlToMarkdown, markdownToHtml;
import '../../projects/widgets/react_project_card.dart' show Tw, TwButton, twText;
import '../../shell/page_frame.dart';
import 'livechat_api.dart';
import 'livechat_html.dart';
import 'livechat_ui.dart';

/// livechat/help-vault/[id]/page.jsx — the FAQ articles shown inside the
/// widget: grouped by category, searchable, reordered by arrows or dragging
/// (POST /help-collections/swap-order).
class LiveChatHelpVaultScreen extends ConsumerStatefulWidget {
  const LiveChatHelpVaultScreen({super.key, required this.id});

  final String id;

  @override
  ConsumerState<LiveChatHelpVaultScreen> createState() => _LiveChatHelpVaultScreenState();
}

class _LiveChatHelpVaultScreenState extends ConsumerState<LiveChatHelpVaultScreen> {
  List<HelpFaq> _faqs = const [];
  bool _loading = true;
  final _search = TextEditingController();
  String _activeCategory = 'All';
  Set<String> _swappingIds = const {};
  int? _draggingIndex;
  int? _dragOverIndex;

  LiveChatApi get _api => ref.read(liveChatApiProvider);

  @override
  void initState() {
    super.initState();
    if (widget.id.isNotEmpty) _fetchFaqs();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _fetchFaqs() async {
    try {
      final list = await _api.fetchHelpCollections(widget.id);
      if (mounted) setState(() => _faqs = list);
    } catch (e) {
      if (mounted) showToast(context, 'Failed to load FAQs.'.tr, error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<String> get _existingCategories {
    final seen = <String>{};
    return [for (final f in _faqs) if (f.category.isNotEmpty && seen.add(f.category)) f.category];
  }

  // ── Save / delete ──────────────────────────────────────────────────────────

  Future<void> _openModal(HelpFaq? editing) async {
    final message = await showLcDialog<String>(
      context,
      padding: const EdgeInsets.all(16),
      builder: (_) => _FaqModal(
        editData: editing,
        existingCategories: _existingCategories,
        onSave: (form) => _save(form, editing),
      ),
    );
    if (message != null && mounted) showToast(context, message);
  }

  /// handleSave: returns field errors to show inline, or throws to keep the
  /// modal open after a toast.
  Future<String> _save(Map<String, Object?> form, HelpFaq? editing) async {
    try {
      if (editing != null) {
        await _api.updateHelpCollection(editing.id, form);
      } else {
        await _api.createHelpCollection(widget.id, {...form, 'order': _faqs.length});
      }
      _fetchFaqs();
      return editing != null ? 'FAQ updated!'.tr : 'FAQ added!'.tr;
    } on LcHttpError catch (error) {
      final errors = error.errors;
      if (errors != null) {
        final fieldErrors = <String, String>{};
        for (final e in errors.entries) {
          if (e.key == 'title' || e.key == 'description' || e.key == 'category') {
            fieldErrors[e.key] = e.value is List ? '${(e.value as List).firstOrNull ?? ''}' : '${e.value}';
          }
        }
        if (fieldErrors.isNotEmpty) throw _FieldErrors(fieldErrors);
      }
      throw _Failure(error.str('message') ?? lcStr(error.message) ?? 'Something went wrong. Please try again.'.tr);
    }
  }

  Future<void> _confirmDelete(HelpFaq faq) async {
    final message = await showLcDialog<String>(
      context,
      builder: (_) => _DeleteFaqModal(onConfirm: () async {
        try {
          await _api.deleteHelpCollection(faq.id);
          _fetchFaqs();
          return 'FAQ deleted.'.tr;
        } on LcHttpError catch (err) {
          if (mounted) showToast(context, err.str('message') ?? lcStr(err.message) ?? 'Failed to delete FAQ.'.tr, error: true);
          return null;
        }
      }),
    );
    if (message != null && mounted) showToast(context, message);
  }

  // ── Reorder ────────────────────────────────────────────────────────────────

  Future<void> _swap(HelpFaq a, HelpFaq b) async {
    setState(() => _swappingIds = {'${a.id}', '${b.id}'});
    try {
      await _api.swapHelpOrder(livechatId: widget.id, fromOrderId: a.orderId, toOrderId: b.orderId);
      await _fetchFaqs();
    } catch (_) {
      if (mounted) showToast(context, 'Failed to reorder FAQ.'.tr, error: true);
    } finally {
      if (mounted) setState(() => _swappingIds = const {});
    }
  }

  /// The cards as they are shown, top to bottom. The server's own list is in
  /// no order, so neighbours come from here (the web takes them from that list
  /// and swaps the wrong pair).
  List<HelpFaq> _shown = const [];

  void _move(HelpFaq faq, int by) {
    final idx = _shown.indexWhere((f) => '${f.id}' == '${faq.id}');
    final to = idx + by;
    if (idx < 0 || to < 0 || to >= _shown.length) return;
    _swap(faq, _shown[to]);
  }

  void _moveUp(HelpFaq faq) => _move(faq, -1);
  void _moveDown(HelpFaq faq) => _move(faq, 1);

  /// handleDragEnd: swaps the dragged card with the last one it entered.
  void _dragEnd(List<HelpFaq> filtered) {
    final from = _draggingIndex;
    final to = _dragOverIndex;
    setState(() {
      _draggingIndex = null;
      _dragOverIndex = null;
    });
    if (from == null || to == null || from == to) return;
    _swap(filtered[from], filtered[to]);
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final existing = _existingCategories;
    final allCategories = ['All', ...existing, 'Uncategorized'];
    final q = _search.text.toLowerCase();

    final filtered = _faqs.where((faq) {
      final matchSearch = q.isEmpty || faq.title.toLowerCase().contains(q) || faq.description.toLowerCase().contains(q);
      final matchCat = _activeCategory == 'All' ||
          (_activeCategory == 'Uncategorized' ? faq.category.isEmpty : faq.category == _activeCategory);
      return matchSearch && matchCat;
    }).toList();
    // Array.prototype.sort is stable.
    final indexed = filtered.indexed.toList()
      ..sort((a, b) {
        final c = a.$2.orderNum.compareTo(b.$2.orderNum);
        return c != 0 ? c : a.$1.compareTo(b.$1);
      });
    final sorted = indexed.map((e) => e.$2).toList();

    final grouped = <String, List<HelpFaq>>{};
    for (final f in sorted) {
      (grouped[f.category] ??= []).add(f);
    }
    num minOrder(List<HelpFaq> l) => l.map((f) => f.orderNum).reduce((a, b) => a < b ? a : b);
    final groupEntries = grouped.entries.toList()..sort((a, b) => minOrder(a.value).compareTo(minOrder(b.value)));

    _shown = [for (final e in groupEntries) ...e.value];

    final children = <Widget>[];
    if (_loading) {
      children.add(const Padding(
        padding: EdgeInsets.symmetric(vertical: 96),
        child: Center(child: LcSpinner(size: 32, color: Tw.primary600)),
      ));
    } else if (_faqs.isEmpty) {
      children.add(_EmptyVault(onAdd: () => _openModal(null)));
    } else {
      // Stats + search
      children.add(Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: dark ? Tw.darkCard : Tw.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
        ),
        child: Row(children: [
          _Stat(value: '${_faqs.length}', label: 'Total FAQs'.tr),
          const SizedBox(width: 24),
          Container(width: 1, height: 32, color: dark ? Tw.gray700 : Tw.gray200),
          const SizedBox(width: 24),
          _Stat(value: '${existing.length}', label: 'Categories'.tr),
          const SizedBox(width: 16),
          Expanded(
            child: LcInput(
              controller: _search,
              prefixIcon: LucideIcons.search,
              placeholder: 'Search questions or answers...'.tr,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ]),
      ));
      if (sorted.length > 1) {
        children.addAll([
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Row(children: [
              Icon(LucideIcons.gripVertical, size: 14, color: dark ? Tw.gray600 : Tw.gray400),
              const SizedBox(width: 6),
              Text('Drag the grip handle on any card to reorder'.tr, style: twText(12, color: dark ? Tw.gray600 : Tw.gray400)),
            ]),
          ),
        ]);
      }
      if (allCategories.length > 2) {
        children.addAll([
          const SizedBox(height: 20),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final cat in allCategories)
              _CategoryPill(
                // 'All' / 'Uncategorized' are filter keys too: translated only here.
                label: cat == 'All' ? 'All'.tr : (cat == 'Uncategorized' ? 'Uncategorized'.tr : cat),
                active: _activeCategory == cat,
                onTap: () => setState(() => _activeCategory = cat),
              ),
          ]),
        ]);
      }
      children.add(const SizedBox(height: 20));
      if (sorted.isEmpty) {
        final c = dark ? Tw.gray600 : Tw.gray400;
        children.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 64),
          child: Column(children: [
            Icon(LucideIcons.search, size: 32, color: c.withValues(alpha: .4)),
            const SizedBox(height: 12),
            Text('No FAQs match your search.'.tr, style: twText(14, color: c)),
          ]),
        ));
      } else {
        var start = 0;
        for (final (gi, entry) in groupEntries.indexed) {
          if (gi > 0) children.add(const SizedBox(height: 24));
          children.add(_CategoryGroup(
            key: ValueKey('group-${entry.key}'),
            category: entry.key,
            faqs: entry.value,
            startIndex: start,
            total: sorted.length,
            draggingIndex: _draggingIndex,
            dragOverIndex: _dragOverIndex,
            swappingIds: _swappingIds,
            onEdit: _openModal,
            onDelete: _confirmDelete,
            onMoveUp: _moveUp,
            onMoveDown: _moveDown,
            onDragStart: (i) => setState(() => _draggingIndex = i),
            onDragEnter: (i) {
              if (_dragOverIndex != i) setState(() => _dragOverIndex = i);
            },
            onDragEnd: () => _dragEnd(_shown),
          ));
          start += entry.value.length;
        }
      }
    }

    return PageFrame(children: [
      Breadcrumb(items: [Crumb('Livechat'.tr, '/livechat'), Crumb('Help Vault'.tr, '/livechat/help-vault'), Crumb(widget.id)]),
      const SizedBox(height: 32),
      LcPageHeader(
        title: 'Help Vault'.tr,
        subtitle: 'Manage Help Articles displayed inside your live chat widget'.tr,
        trailing: LcPrimaryPill(label: 'Add Article'.tr, icon: LucideIcons.plus, onTap: () => _openModal(null)),
      ),
      const SizedBox(height: 32),
      ...children,
      const SizedBox(height: 48),
    ]);
  }
}

class _FieldErrors implements Exception {
  const _FieldErrors(this.errors);
  final Map<String, String> errors;
}

class _Failure implements Exception {
  const _Failure(this.message);
  final String message;
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Text(value, style: twText(24, lineHeight: 32, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
      Text(label, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
    ]);
  }
}

class _CategoryPill extends StatelessWidget {
  const _CategoryPill({required this.label, required this.active, required this.onTap});

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return LcFocusable(
      onActivate: onTap,
      builder: (hover, focused) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: active ? Tw.primary600 : (dark ? Tw.darkCard : Tw.white),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: active ? Tw.primary600 : (hover ? Tw.primary400 : (dark ? Tw.darkBorder : Tw.gray200))),
          boxShadow: focused ? const [BoxShadow(color: Tw.primary300, spreadRadius: 2)] : null,
        ),
        child: Text(label,
            style: twText(12,
                weight: FontWeight.w500,
                color: active
                    ? Tw.white
                    : hover
                        ? (dark ? Tw.primary400 : Tw.primary600)
                        : (dark ? Tw.gray400 : Tw.gray600))),
      ),
    );
  }
}

class _EmptyVault extends StatelessWidget {
  const _EmptyVault({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 96),
      child: Column(children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50,
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Icon(LucideIcons.bookOpen, size: 32, color: Tw.primary400),
        ),
        const SizedBox(height: 16),
        Text('Your Help Vault is empty'.tr, style: twText(16, weight: FontWeight.w700, color: dark ? Tw.gray200 : Tw.gray800)),
        const SizedBox(height: 4),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Text('Add frequently asked questions to help your visitors get quick answers.'.tr,
              textAlign: TextAlign.center, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
        ),
        const SizedBox(height: 24),
        LcPrimaryPill(
          label: 'Add Your First FAQ'.tr,
          icon: LucideIcons.plus,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          onTap: onAdd,
        ),
      ]),
    );
  }
}

// ── Category group + card ────────────────────────────────────────────────────

class _CategoryGroup extends StatefulWidget {
  const _CategoryGroup({
    super.key,
    required this.category,
    required this.faqs,
    required this.startIndex,
    required this.total,
    required this.draggingIndex,
    required this.dragOverIndex,
    required this.swappingIds,
    required this.onEdit,
    required this.onDelete,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onDragStart,
    required this.onDragEnter,
    required this.onDragEnd,
  });

  final String category;
  final List<HelpFaq> faqs;
  final int startIndex;
  final int total;
  final int? draggingIndex;
  final int? dragOverIndex;
  final Set<String> swappingIds;
  final ValueChanged<HelpFaq> onEdit;
  final ValueChanged<HelpFaq> onDelete;
  final ValueChanged<HelpFaq> onMoveUp;
  final ValueChanged<HelpFaq> onMoveDown;
  final ValueChanged<int> onDragStart;
  final ValueChanged<int> onDragEnter;
  final VoidCallback onDragEnd;

  @override
  State<_CategoryGroup> createState() => _CategoryGroupState();
}

class _CategoryGroupState extends State<_CategoryGroup> {
  bool _collapsed = false;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Align(
        alignment: Alignment.centerLeft,
        child: LcFocusable(
          onActivate: () => setState(() => _collapsed = !_collapsed),
          builder: (hover, focused) {
            final fg = hover ? (dark ? Tw.primary400 : Tw.primary600) : (dark ? Tw.gray400 : Tw.gray500);
            return Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(LucideIcons.folderOpen, size: 14, color: fg),
              const SizedBox(width: 8),
              Text((widget.category.isEmpty ? 'Uncategorized'.tr : widget.category).toUpperCase(),
                  style: twText(12, weight: FontWeight.w600, color: fg).copyWith(letterSpacing: .6)),
              const SizedBox(width: 8),
              Text('(${widget.faqs.length})', style: twText(12, color: dark ? Tw.gray600 : Tw.gray400)),
              const SizedBox(width: 8),
              AnimatedRotation(
                turns: _collapsed ? 0 : .25,
                duration: const Duration(milliseconds: 150),
                child: Icon(LucideIcons.chevronRight, size: 14, color: fg),
              ),
            ]);
          },
        ),
      ),
      if (!_collapsed) ...[
        const SizedBox(height: 8),
        Container(
          margin: const EdgeInsets.only(left: 6),
          padding: const EdgeInsets.only(left: 4),
          decoration: BoxDecoration(border: Border(left: BorderSide(color: dark ? Tw.gray800 : Tw.gray100, width: 2))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, faq) in widget.faqs.indexed) ...[
              if (i > 0) const SizedBox(height: 8),
              _FaqCard(
                key: ValueKey('faq-${faq.id}'),
                faq: faq,
                index: widget.startIndex + i,
                total: widget.total,
                isDragging: widget.draggingIndex == widget.startIndex + i,
                isDragOver: widget.dragOverIndex == widget.startIndex + i && widget.draggingIndex != widget.startIndex + i,
                isSwapping: widget.swappingIds.contains('${faq.id}'),
                onEdit: widget.onEdit,
                onDelete: widget.onDelete,
                onMoveUp: widget.onMoveUp,
                onMoveDown: widget.onMoveDown,
                onDragStart: widget.onDragStart,
                onDragEnter: widget.onDragEnter,
                onDragEnd: widget.onDragEnd,
              ),
            ],
          ]),
        ),
      ],
    ]);
  }
}

class _FaqCard extends StatefulWidget {
  const _FaqCard({
    super.key,
    required this.faq,
    required this.index,
    required this.total,
    required this.isDragging,
    required this.isDragOver,
    required this.isSwapping,
    required this.onEdit,
    required this.onDelete,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onDragStart,
    required this.onDragEnter,
    required this.onDragEnd,
  });

  final HelpFaq faq;
  final int index;
  final int total;
  final bool isDragging;
  final bool isDragOver;
  final bool isSwapping;
  final ValueChanged<HelpFaq> onEdit;
  final ValueChanged<HelpFaq> onDelete;
  final ValueChanged<HelpFaq> onMoveUp;
  final ValueChanged<HelpFaq> onMoveDown;
  final ValueChanged<int> onDragStart;
  final ValueChanged<int> onDragEnter;
  final VoidCallback onDragEnd;

  @override
  State<_FaqCard> createState() => _FaqCardState();
}

class _FaqCardState extends State<_FaqCard> {
  bool _expanded = false;
  bool _hover = false;

  Widget _card(BuildContext context, {required bool hover, bool feedback = false}) {
    final dark = context.isDark;
    final faq = widget.faq;
    final dragging = widget.isDragging && !feedback;
    final over = widget.isDragOver && !dragging && !feedback;
    final swapping = widget.isSwapping;

    final Color border;
    if (dragging) {
      border = dark ? Tw.primary700 : Tw.primary300;
    } else if (over) {
      border = dark ? Tw.primary500 : Tw.primary400;
    } else {
      border = hover ? (dark ? Tw.primary700 : Tw.primary300) : (dark ? Tw.darkBorder : Tw.gray200);
    }

    Widget action(IconData icon, String tip, VoidCallback? onTap, {bool danger = false}) => LcFocusable(
          tooltip: tip,
          onActivate: onTap,
          cursor: onTap == null ? SystemMouseCursors.forbidden : null,
          builder: (h, focused) => Opacity(
            opacity: onTap == null ? .3 : 1,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: h
                    ? (danger ? (dark ? Tw.red900.withValues(alpha: .2) : Tw.red50) : (dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50))
                    : null,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 14, color: h ? (danger ? Tw.red600 : Tw.primary600) : Tw.gray400),
            ),
          ),
        );

    final body = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      clipBehavior: Clip.antiAlias,
      transform: dragging ? (Matrix4.identity()..scaleByDouble(.98, .98, 1, 1)) : Matrix4.identity(),
      transformAlignment: Alignment.center,
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
        boxShadow: [
          if (over) BoxShadow(color: dark ? Tw.primary900 : Lc.primary200, spreadRadius: 2),
          if (over) ...Tw.shadowMd,
          if (!over && !dragging && hover) ...Tw.shadowSm,
        ],
      ),
      child: Stack(children: [
        Padding(
          padding: const EdgeInsets.all(20),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Tooltip(
              message: 'Drag to reorder'.tr,
              child: MouseRegion(
                cursor: SystemMouseCursors.grab,
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(LucideIcons.gripVertical,
                      size: 16, color: hover ? Tw.primary400 : (dark ? Tw.gray600 : Tw.gray300)),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                LcFocusable(
                  onActivate: () => setState(() => _expanded = !_expanded),
                  builder: (h, focused) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Text(faq.title,
                          style: twText(14, lineHeight: 19.25, weight: FontWeight.w600, color: dark ? Tw.gray200 : Tw.gray800)),
                    ),
                    const SizedBox(width: 12),
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: AnimatedRotation(
                        turns: _expanded ? .5 : 0,
                        duration: const Duration(milliseconds: 200),
                        child: const Icon(LucideIcons.chevronDown, size: 16, color: Tw.gray400),
                      ),
                    ),
                  ]),
                ),
                if (_expanded) ...[
                  const SizedBox(height: 12),
                  LcHtmlView(
                    html: faq.description,
                    style: twText(14, lineHeight: 22.75, color: dark ? Tw.gray400 : Tw.gray600),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  if (faq.category.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                      decoration: BoxDecoration(
                        color: dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(LucideIcons.tag, size: 12, color: dark ? Tw.primary300 : Tw.primary700),
                        const SizedBox(width: 4),
                        Text(faq.category,
                            style: twText(12, weight: FontWeight.w500, color: dark ? Tw.primary300 : Tw.primary700)),
                      ]),
                    ),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(LucideIcons.hash, size: 12, color: dark ? Tw.gray500 : Tw.gray400),
                    const SizedBox(width: 4),
                    Text('${widget.index + 1}', style: twText(12, color: dark ? Tw.gray500 : Tw.gray400)),
                  ]),
                  Text('Order: {order}'.trf({'order': faq.orderId ?? widget.index + 1}),
                      style: twText(12, color: dark ? Tw.gray500 : Tw.gray400)),
                ]),
              ]),
            ),
            const SizedBox(width: 12),
            AnimatedOpacity(
              opacity: hover || kTouchUi ? 1 : 0,
              duration: const Duration(milliseconds: 150),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                action(LucideIcons.chevronUp, 'Move up'.tr,
                    widget.index == 0 || swapping ? null : () => widget.onMoveUp(faq)),
                const SizedBox(width: 4),
                action(LucideIcons.chevronDown, 'Move down'.tr,
                    widget.index == widget.total - 1 || swapping ? null : () => widget.onMoveDown(faq)),
                const SizedBox(width: 4),
                action(LucideIcons.pencil, 'Edit'.tr, swapping ? null : () => widget.onEdit(faq)),
                const SizedBox(width: 4),
                action(LucideIcons.trash2, 'Delete'.tr, swapping ? null : () => widget.onDelete(faq), danger: true),
              ]),
            ),
          ]),
        ),
        if (swapping)
          Positioned.fill(
            child: ColoredBox(
              color: dark ? Colors.black.withValues(alpha: .4) : Colors.white.withValues(alpha: .4),
              child: const Center(child: LcSpinner(size: 20, color: Tw.primary600)),
            ),
          ),
      ]),
    );

    return Opacity(opacity: dragging ? .4 : (swapping ? .6 : 1), child: IgnorePointer(ignoring: swapping, child: body));
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      return DragTarget<int>(
        onWillAcceptWithDetails: (_) {
          widget.onDragEnter(widget.index);
          return true;
        },
        builder: (context, _, _) => MouseRegion(
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          // Touch: press and hold to pick a card up, so a plain swipe still scrolls.
          child: kTouchUi
              ? LongPressDraggable<int>(
                  data: widget.index,
                  maxSimultaneousDrags: widget.isSwapping ? 0 : 1,
                  onDragStarted: () => widget.onDragStart(widget.index),
                  onDragEnd: (_) => widget.onDragEnd(),
                  feedback: Material(
                    type: MaterialType.transparency,
                    child: SizedBox(width: box.maxWidth, child: Opacity(opacity: .85, child: _card(context, hover: true, feedback: true))),
                  ),
                  child: _card(context, hover: _hover),
                )
              : Draggable<int>(
                  data: widget.index,
                  maxSimultaneousDrags: widget.isSwapping ? 0 : 1,
                  onDragStarted: () => widget.onDragStart(widget.index),
                  onDragEnd: (_) => widget.onDragEnd(),
                  feedback: Material(
                    type: MaterialType.transparency,
                    child: SizedBox(width: box.maxWidth, child: Opacity(opacity: .85, child: _card(context, hover: true, feedback: true))),
                  ),
                  child: _card(context, hover: _hover),
                ),
        ),
      );
    });
  }
}

// ── FAQ modal ────────────────────────────────────────────────────────────────

class _FaqModal extends StatefulWidget {
  const _FaqModal({required this.editData, required this.existingCategories, required this.onSave});

  final HelpFaq? editData;
  final List<String> existingCategories;

  /// Resolves the success message; throws [_FieldErrors] or [_Failure].
  final Future<String> Function(Map<String, Object?> form) onSave;

  @override
  State<_FaqModal> createState() => _FaqModalState();
}

class _FaqModalState extends State<_FaqModal> {
  late final _title = TextEditingController(text: widget.editData?.title ?? '');
  late final String _initialMd = htmlToMarkdown(widget.editData?.description ?? '');
  late final _answer = TextEditingController(text: _initialMd);
  late final _category = TextEditingController(text: widget.editData?.category ?? '');
  bool _loading = false;
  bool _customCategory = false;
  Map<String, String> _errors = {};

  @override
  void dispose() {
    _title.dispose();
    _answer.dispose();
    _category.dispose();
    super.dispose();
  }

  /// The answer as HTML: the stored markup when it was not touched.
  String get _descriptionHtml =>
      widget.editData != null && _answer.text == _initialMd ? widget.editData!.description : markdownToHtml(_answer.text);

  Map<String, String> _validate() {
    final e = <String, String>{};
    final title = _title.text.trim();
    if (title.isEmpty) {
      e['title'] = 'Question is required.'.tr;
    } else if (title.length < 5) {
      e['title'] = 'Question must be at least 5 characters.'.tr;
    } else if (title.length > 300) {
      e['title'] = 'Question must be under 300 characters.'.tr;
    }
    final plain = htmlPlainText(_descriptionHtml);
    if (plain.isEmpty) {
      e['description'] = 'Answer is required.'.tr;
    } else if (plain.length < 5) {
      e['description'] = 'Answer must be at least 5 characters.'.tr;
    }
    if (_category.text.isNotEmpty && _category.text.trim().length > 100) {
      e['category'] = 'Category must be under 100 characters.'.tr;
    }
    return e;
  }

  Future<void> _submit() async {
    if (_loading) return;
    final e = _validate();
    if (e.isNotEmpty) {
      setState(() => _errors = e);
      return;
    }
    setState(() => _loading = true);
    lcSetBusy(context, true);
    try {
      final message = await widget.onSave({
        'title': _title.text,
        'description': _descriptionHtml,
        'category': _category.text,
      });
      if (!mounted) return;
      lcSetBusy(context, false);
      Navigator.of(context).pop(message);
      return;
    } on _FieldErrors catch (fe) {
      if (mounted) setState(() => _errors = fe.errors);
    } on _Failure catch (f) {
      if (mounted) showToast(context, f.message, error: true);
    } catch (e) {
      if (mounted) showToast(context, '$e', error: true);
    }
    if (mounted) {
      lcSetBusy(context, false);
      setState(() => _loading = false);
    }
  }

  void _clearError(String key) {
    if (_errors.containsKey(key)) setState(() => _errors = {..._errors}..remove(key));
  }

  Widget _label(String text, {Widget? trailing, bool required = false, bool optional = false}) {
    final dark = context.isDark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(children: [
        Text.rich(TextSpan(style: twText(14, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray700), children: [
          TextSpan(text: text),
          if (required) const TextSpan(text: ' *', style: TextStyle(color: Tw.red500)),
          if (optional) TextSpan(text: ' ', children: [TextSpan(text: '(optional)'.tr)], style: const TextStyle(color: Tw.gray400, fontWeight: FontWeight.w400)),
        ])),
        const Spacer(),
        ?trailing,
      ]),
    );
  }

  Widget _error(String? text) => text == null
      ? const SizedBox.shrink()
      : Padding(padding: const EdgeInsets.only(top: 4), child: Text(text, style: twText(12, color: Tw.red500)));

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final editing = widget.editData != null;
    final unique = widget.existingCategories.where((c) => c.isNotEmpty).toSet().toList();
    final divider = dark ? Tw.gray800 : Tw.gray100;

    final categoryField = !_customCategory && unique.isNotEmpty
        ? Wrap(spacing: 8, runSpacing: 8, children: [
            for (final cat in unique)
              LcFocusable(
                onActivate: () {
                  setState(() => _category.text = _category.text == cat ? '' : cat);
                  _clearError('category');
                },
                builder: (hover, focused) {
                  final active = _category.text == cat;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: active ? Tw.primary600 : (dark ? Tw.gray800 : Tw.gray50),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: active ? Tw.primary600 : (hover ? Tw.primary400 : (dark ? Tw.gray700 : Tw.gray200))),
                      boxShadow: focused ? const [BoxShadow(color: Tw.primary300, spreadRadius: 2)] : null,
                    ),
                    child: Text(cat,
                        style: twText(12,
                            weight: FontWeight.w500,
                            color: active ? Tw.white : (hover ? Tw.primary600 : (dark ? Tw.gray400 : Tw.gray600)))),
                  );
                },
              ),
            LcFocusable(
              onActivate: () => setState(() {
                _customCategory = true;
                _category.text = '';
              }),
              builder: (hover, focused) => CustomPaint(
                painter: _DashedPill(color: hover ? Tw.primary400 : (dark ? Tw.gray600 : Tw.gray300)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                  child: Text('+ New category'.tr,
                      style: twText(12, weight: FontWeight.w500, color: hover ? Tw.primary500 : Tw.gray400)),
                ),
              ),
            ),
          ])
        : LcInput(
            controller: _category,
            radius: 12,
            prefixIcon: LucideIcons.tag,
            placeholder: 'e.g. Getting Started, Billing, General'.tr,
            error: _errors['category'] != null,
            focusBorder: true,
            onChanged: (_) => _clearError('category'),
            onSubmitted: (_) => _submit(),
          );

    return LcDialogCard(
      width: 672,
      radius: 16,
      maxHeight: MediaQuery.sizeOf(context).height * .9,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: divider))),
          child: Row(children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: dark ? Tw.primary900.withValues(alpha: .3) : Tw.primary50,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(LucideIcons.circleHelp, size: 20, color: dark ? Tw.primary400 : Tw.primary600),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(editing ? 'Edit Article'.tr : 'Add New Article'.tr,
                    style: twText(16, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
                const SizedBox(height: 2),
                Text(editing ? 'Update your help vault entry'.tr : 'Create a new help vault entry'.tr,
                    style: twText(12, color: dark ? Tw.gray500 : Tw.gray400)),
              ]),
            ),
            LcFocusable(
              tooltip: 'Close'.tr,
              onActivate: _loading ? null : () => Navigator.of(context).pop(),
              builder: (hover, focused) => AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: hover ? (dark ? Tw.gray800 : Tw.gray100) : null,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(LucideIcons.x, size: 16, color: hover ? Tw.gray600 : Tw.gray400),
              ),
            ),
          ]),
        ),
        // Body
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _label('Question'.tr, required: true),
              LcInput(
                controller: _title,
                autofocus: true,
                radius: 12,
                placeholder: 'e.g. What services does your company offer?'.tr,
                error: _errors['title'] != null,
                onChanged: (_) => _clearError('title'),
                onSubmitted: (_) => _submit(),
              ),
              _error(_errors['title']),
              const SizedBox(height: 20),
              _label('Answer'.tr, required: true),
              LcRichTextEditor(
                controller: _answer,
                error: _errors['description'] != null,
                onChanged: () => _clearError('description'),
              ),
              const SizedBox(height: 6),
              Text('You can paste formatted content or HTML directly into the answer field.'.tr,
                  style: twText(12, color: dark ? Tw.gray500 : Tw.gray400)),
              _error(_errors['description']),
              const SizedBox(height: 20),
              _label(
                'Category'.tr,
                optional: true,
                trailing: unique.isEmpty
                    ? null
                    : LcFocusable(
                        onActivate: () => setState(() => _customCategory = !_customCategory),
                        builder: (hover, focused) => Text(_customCategory ? 'Pick existing'.tr : 'Type custom'.tr,
                            style: twText(12,
                                color: dark ? Tw.primary400 : Tw.primary600,
                                decoration: hover ? TextDecoration.underline : null)),
                      ),
              ),
              categoryField,
              _error(_errors['category']),
            ]),
          ),
        ),
        // Footer
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: divider))),
          child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            LcFocusable(
              onActivate: _loading ? null : () => Navigator.of(context).pop(),
              builder: (hover, focused) => Opacity(
                opacity: _loading ? .5 : 1,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  decoration: BoxDecoration(
                    color: hover ? (dark ? Tw.gray800 : Tw.gray100) : null,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text('Cancel'.tr,
                      style: twText(14,
                          weight: FontWeight.w500,
                          color: hover ? (dark ? Tw.white : Tw.gray900) : (dark ? Tw.gray400 : Tw.gray600))),
                ),
              ),
            ),
            const SizedBox(width: 12),
            TwButton(
              onTap: _loading ? null : _submit,
              disabledOpacity: .6,
              radius: 12,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
              color: Tw.primary600,
              hoverColor: Tw.primary700,
              shadow: Tw.shadowSm,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (_loading) const LcSpinner(size: 16) else const Icon(LucideIcons.save, size: 16, color: Tw.white),
                const SizedBox(width: 8),
                Text(_loading ? 'Saving...'.tr : (editing ? 'Save Changes'.tr : 'Add Article'.tr),
                    style: twText(14, weight: FontWeight.w600, color: Tw.white)),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _DashedPill extends CustomPainter {
  const _DashedPill({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(.5), Radius.circular(size.height / 2)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 6) {
        canvas.drawPath(metric.extractPath(d, d + 3), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedPill old) => old.color != color;
}

// ── Delete modal ─────────────────────────────────────────────────────────────

class _DeleteFaqModal extends StatefulWidget {
  const _DeleteFaqModal({required this.onConfirm});

  /// Resolves the success message, or null to stay open.
  final Future<String?> Function() onConfirm;

  @override
  State<_DeleteFaqModal> createState() => _DeleteFaqModalState();
}

class _DeleteFaqModalState extends State<_DeleteFaqModal> {
  bool _loading = false;

  Future<void> _confirm() async {
    setState(() => _loading = true);
    lcSetBusy(context, true);
    final message = await widget.onConfirm();
    if (!mounted) return;
    lcSetBusy(context, false);
    setState(() => _loading = false);
    if (message != null) Navigator.of(context).pop(message);
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return LcDialogCard(
      width: 384,
      radius: 16,
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(
          child: Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, color: dark ? Tw.red900.withValues(alpha: .3) : Lc.red100),
            child: const Icon(LucideIcons.trash2, size: 24, color: Tw.red500),
          ),
        ),
        const SizedBox(height: 12),
        Text('Delete FAQ?'.tr,
            textAlign: TextAlign.center, style: twText(18, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
        const SizedBox(height: 12),
        Text('This FAQ entry will be permanently removed from your Help Vault.'.tr,
            textAlign: TextAlign.center, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
        const SizedBox(height: 20),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          LcFocusable(
            onActivate: _loading ? null : () => Navigator.of(context).pop(),
            builder: (hover, focused) => Opacity(
              opacity: _loading ? .5 : 1,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                decoration: BoxDecoration(
                  color: hover ? (dark ? Tw.gray800 : Tw.gray100) : null,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text('Cancel'.tr,
                    style: twText(14, weight: FontWeight.w500, color: hover ? Tw.gray900 : Tw.gray600)),
              ),
            ),
          ),
          const SizedBox(width: 12),
          TwButton(
            autofocus: true,
            onTap: _loading ? null : _confirm,
            disabledOpacity: .6,
            radius: 12,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            color: Tw.red600,
            hoverColor: Tw.red700,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (_loading) const LcSpinner(size: 16) else const Icon(LucideIcons.trash2, size: 16, color: Tw.white),
              const SizedBox(width: 8),
              Text('Delete'.tr, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
            ]),
          ),
        ]),
      ]),
    );
  }
}

// ── Rich text editor ─────────────────────────────────────────────────────────

/// RichTextEditor (Tiptap StarterKit + Underline + Link) in the same frame
/// and toolbar. The desktop has no rich-text engine, so the area holds
/// Markdown-style text the toolbar marks up (**bold**, *italic*,
/// __underline__, - bullets, 1. numbers, [links](url), ``` code blocks),
/// converted to and from the stored HTML (blog_html.dart).
class LcRichTextEditor extends StatefulWidget {
  const LcRichTextEditor({super.key, required this.controller, this.error = false, this.onChanged});

  final TextEditingController controller;
  final bool error;
  final VoidCallback? onChanged;

  @override
  State<LcRichTextEditor> createState() => _LcRichTextEditorState();
}

class _LcRichTextEditorState extends State<LcRichTextEditor> {
  final _focus = FocusNode();
  final _undo = UndoHistoryController();

  TextEditingController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_rebuild);
    _c.addListener(_rebuild);
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _c.removeListener(_rebuild);
    _focus.dispose();
    _undo.dispose();
    super.dispose();
  }

  TextSelection get _sel {
    final s = _c.selection;
    return s.isValid ? s : TextSelection.collapsed(offset: _c.text.length);
  }

  void _commit(String text, TextSelection selection) {
    _c.value = TextEditingValue(text: text, selection: selection);
    widget.onChanged?.call();
    _focus.requestFocus();
  }

  void _wrap(String mark) {
    final s = _sel;
    final text = _c.text;
    final inner = s.textInside(text);
    _commit(
      s.textBefore(text) + mark + inner + mark + s.textAfter(text),
      inner.isEmpty
          ? TextSelection.collapsed(offset: s.start + mark.length)
          : TextSelection(baseOffset: s.start + mark.length, extentOffset: s.start + mark.length + inner.length),
    );
  }

  /// Whether the caret sits inside a [mark]…[mark] pair on its line.
  bool _inside(String mark) {
    final s = _sel;
    final text = _c.text;
    final lineStart = s.start == 0 ? 0 : text.lastIndexOf('\n', s.start - 1) + 1;
    var lineEnd = text.indexOf('\n', s.start);
    if (lineEnd < 0) lineEnd = text.length;
    final before = text.substring(lineStart, s.start);
    final after = text.substring(s.start, lineEnd);
    int count(String t) {
      var n = 0;
      var i = 0;
      while ((i = t.indexOf(mark, i)) >= 0) {
        n++;
        i += mark.length;
      }
      return n;
    }

    return count(before).isOdd && after.contains(mark);
  }

  (int, int) _lineRange() {
    final s = _sel;
    final text = _c.text;
    final start = s.start == 0 ? 0 : text.lastIndexOf('\n', s.start - 1) + 1;
    var end = text.indexOf('\n', s.end);
    if (end < 0) end = text.length;
    return (start, end);
  }

  bool _lineIs(RegExp re) {
    final (start, end) = _lineRange();
    return re.hasMatch(_c.text.substring(start, end));
  }

  void _list({required bool ordered}) {
    final (start, end) = _lineRange();
    final text = _c.text;
    final lines = text.substring(start, end).split('\n');
    final re = ordered ? RegExp(r'^\d+[.)]\s') : RegExp(r'^[-•]\s');
    final has = lines.every(re.hasMatch);
    final strip = RegExp(r'^([-•]\s+|\d+[.)]\s+)');
    final out = [
      for (final (i, l) in lines.indexed) has ? l.replaceFirst(strip, '') : '${ordered ? '${i + 1}. ' : '- '}${l.replaceFirst(strip, '')}',
    ].join('\n');
    _commit(text.replaceRange(start, end, out), TextSelection.collapsed(offset: start + out.length));
  }

  void _codeBlock() {
    final s = _sel;
    final text = _c.text;
    final inner = s.textInside(text);
    final before = s.textBefore(text);
    final lead = before.isEmpty || before.endsWith('\n') ? '' : '\n';
    final md = '$lead```\n$inner\n```\n';
    _commit(before + md + s.textAfter(text), TextSelection.collapsed(offset: before.length + lead.length + 4 + inner.length));
  }

  Future<void> _link() async {
    final selection = _sel;
    final url = await showLcDialog<String>(context, builder: (_) => const _UrlPrompt());
    if (url == null || url.isEmpty) return;
    final text = _c.text;
    final label = selection.textInside(text).isEmpty ? url : selection.textInside(text);
    final md = '[$label]($url)';
    _commit(selection.textBefore(text) + md + selection.textAfter(text),
        TextSelection.collapsed(offset: selection.start + md.length));
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final focused = _focus.hasFocus;
    final line = dark ? Tw.gray700 : Tw.gray200;
    Widget sep() => Container(width: 1, height: 16, margin: const EdgeInsets.symmetric(horizontal: 4), color: line);

    final inCode = _lineIs(RegExp(r'^```')) || RegExp(r'```').allMatches(_c.text.substring(0, _sel.start)).length.isOdd;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark ? Tw.gray800 : Tw.gray50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: widget.error ? (dark ? Tw.red500 : Tw.red400) : (focused ? Tw.primary400 : (dark ? Tw.gray700 : Tw.gray200))),
        boxShadow: focused ? const [BoxShadow(color: Tw.primary500, spreadRadius: 2)] : null,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: line))),
          child: ValueListenableBuilder<UndoHistoryValue>(
            valueListenable: _undo,
            builder: (context, history, _) => Wrap(spacing: 2, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
              _ToolbarButton(title: 'Bold'.tr, icon: LucideIcons.bold, active: _inside('**'), onTap: () => _wrap('**')),
              _ToolbarButton(
                  title: 'Italic'.tr,
                  icon: LucideIcons.italic,
                  active: !_inside('**') && _inside('*'),
                  onTap: () => _wrap('*')),
              _ToolbarButton(title: 'Underline'.tr, icon: LucideIcons.underline, active: _inside('__'), onTap: () => _wrap('__')),
              sep(),
              _ToolbarButton(
                  title: 'Bullet list'.tr, icon: LucideIcons.list, active: _lineIs(RegExp(r'^[-•]\s')), onTap: () => _list(ordered: false)),
              _ToolbarButton(
                  title: 'Numbered list'.tr,
                  icon: LucideIcons.listOrdered,
                  active: _lineIs(RegExp(r'^\d+[.)]\s')),
                  onTap: () => _list(ordered: true)),
              _ToolbarButton(
                  title: 'Link'.tr, icon: LucideIcons.link, active: _lineIs(RegExp(r'\[[^\]]+\]\([^)]+\)')), onTap: _link),
              _ToolbarButton(title: 'Code block'.tr, icon: LucideIcons.code, active: inCode, onTap: _codeBlock),
              sep(),
              _ToolbarButton(title: 'Undo'.tr, icon: LucideIcons.undo, onTap: history.canUndo ? _undo.undo : null),
              _ToolbarButton(title: 'Redo'.tr, icon: LucideIcons.redo, onTap: history.canRedo ? _undo.redo : null),
            ]),
          ),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 120),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.keyB, control: true): () => _wrap('**'),
                const SingleActivator(LogicalKeyboardKey.keyI, control: true): () => _wrap('*'),
                const SingleActivator(LogicalKeyboardKey.keyU, control: true): () => _wrap('__'),
                const SingleActivator(LogicalKeyboardKey.keyB, meta: true): () => _wrap('**'),
                const SingleActivator(LogicalKeyboardKey.keyI, meta: true): () => _wrap('*'),
                const SingleActivator(LogicalKeyboardKey.keyU, meta: true): () => _wrap('__'),
              },
              child: TextField(
                controller: _c,
                focusNode: _focus,
                undoController: _undo,
                minLines: 4,
                maxLines: null,
                keyboardType: TextInputType.multiline,
                onChanged: (_) => widget.onChanged?.call(),
                style: twText(14, lineHeight: 24, color: dark ? Tw.white : Tw.gray900),
                cursorColor: dark ? Tw.white : Tw.gray900,
                decoration: const InputDecoration(
                  isCollapsed: true, contentPadding: EdgeInsets.zero,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _ToolbarButton extends StatelessWidget {
  const _ToolbarButton({required this.title, required this.icon, required this.onTap, this.active = false});

  final String title;
  final IconData icon;
  final VoidCallback? onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    // The editor keeps focus while the toolbar is used.
    return ExcludeFocus(
      child: LcFocusable(
        tooltip: title,
        onActivate: onTap,
        cursor: onTap == null ? SystemMouseCursors.forbidden : null,
        builder: (hover, focused) => Opacity(
          opacity: onTap == null ? .3 : 1,
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: active
                  ? (dark ? Tw.primary900.withValues(alpha: .4) : Tw.primary100)
                  : (hover ? (dark ? Tw.gray800 : Tw.gray100) : null),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(icon,
                size: 14, color: active ? (dark ? Tw.primary400 : Tw.primary600) : (dark ? Tw.gray400 : Tw.gray500)),
          ),
        ),
      ),
    );
  }
}

/// window.prompt('URL').
class _UrlPrompt extends StatefulWidget {
  const _UrlPrompt();

  @override
  State<_UrlPrompt> createState() => _UrlPromptState();
}

class _UrlPromptState extends State<_UrlPrompt> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _ok() => Navigator.of(context).pop(_c.text);

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return LcDialogCard(
      width: 400,
      padding: const EdgeInsets.all(20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('URL'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
        const SizedBox(height: 8),
        LcInput(controller: _c, autofocus: true, onSubmitted: (_) => _ok()),
        const SizedBox(height: 16),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TwButton(
            onTap: () => Navigator.of(context).pop(),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: dark ? Tw.gray800 : Tw.gray100,
            hoverColor: dark ? Tw.gray700 : Tw.gray200,
            child: Text('Cancel'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray600)),
          ),
          const SizedBox(width: 8),
          TwButton(
            onTap: _ok,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: Tw.primary600,
            hoverColor: Tw.primary700,
            child: Text('OK'.tr, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
          ),
        ]),
      ]),
    );
  }
}
