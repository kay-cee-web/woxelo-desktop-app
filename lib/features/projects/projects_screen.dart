import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/form_widgets.dart';
import '../../core/widgets/hoverable.dart';
import '../../core/widgets/pagination.dart';
import '../home/builder/builder_modes.dart';
import '../shell/page_frame.dart';
import '../templates/template_dialogs.dart' show showTemplateDetailsDialog;
import 'react_projects_controller.dart';
import 'widgets/react_project_card.dart';

/// react-projects/page.jsx: every React website, mobile app, funnel and
/// converted app.
class ProjectsScreen extends ConsumerStatefulWidget {
  const ProjectsScreen({super.key});

  @override
  ConsumerState<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _Tab {
  const _Tab(this.id, this.label, this.icon, [this.mode]);
  final String id;
  final String label;
  final IconData icon;
  final String? mode;
}

const _tabs = [
  _Tab('all', /*tr*/ 'All projects', LucideIcons.layoutGrid),
  _Tab(reactSiteType, /*tr*/ 'Websites', LucideIcons.globe, 'react'),
  _Tab(reactAppType, /*tr*/ 'Mobile apps', LucideIcons.smartphone, 'reactMobile'),
  _Tab(reactFunnelType, /*tr*/ 'Sales funnels', LucideIcons.funnel, 'funnel'),
  _Tab(reactConverterType, /*tr*/ 'Converted apps', LucideIcons.monitorSmartphone, 'reactConverter'),
];

const _statusPills = [CardStatus.live, CardStatus.changes, CardStatus.building, CardStatus.failed, CardStatus.draft];

enum _Sort {
  newest(/*tr*/ 'Newest first'),
  updated(/*tr*/ 'Recently updated'),
  name(/*tr*/ 'Name A–Z');

  const _Sort(this.label);
  final String label;
}

/// PER_PAGE.
const _perPage = 12;

class _ProjectsScreenState extends ConsumerState<ProjectsScreen> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  String _tab = 'all';
  CardStatus? _status;
  _Sort _sort = _Sort.newest;
  bool _grid = true;
  int _page = 1;
  bool _refreshing = false;

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() => _refreshing = true);
    final errors = await ref.read(reactProjectsProvider.notifier).refresh();
    if (!mounted) return;
    setState(() => _refreshing = false);
    for (final e in errors) {
      showToast(context, e, error: true);
    }
  }

  /// "Save as template" / "Template details" from a card's ⋯ menu; the list
  /// reloads once saved (onTemplateSaved).
  Future<void> _template(CardProject project) async {
    final slug = project.slug;
    if (slug == null || slug.isEmpty) return;
    final saved = await showTemplateDetailsDialog(
      context,
      product: templateProduct(project.type),
      slug: slug,
      name: project.name,
      editing: project.isTemplate,
      description: project.description,
      category: project.templateCategory,
    );
    if (saved && mounted) await _refresh();
  }

  /// Home opens on the chosen builder's tab, where the first message is written.
  void _startProject(String mode) {
    ref.read(builderModeProvider.notifier).set(mode);
    context.go('/');
  }

  void _filter(VoidCallback change) => setState(() {
        change();
        _page = 1;
      });

  /// "/" jumps to search unless the person is already typing somewhere.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.slash) return KeyEventResult.ignored;
    if (HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed || HardwareKeyboard.instance.isAltPressed) {
      return KeyEventResult.ignored;
    }
    final typing = FocusManager.instance.primaryFocus?.context?.findAncestorStateOfType<EditableTextState>() != null;
    if (typing) return KeyEventResult.ignored;
    _searchFocus.requestFocus();
    return KeyEventResult.handled;
  }

  int _byDate(DateTime? a, DateTime? b) => (b ?? DateTime(0)).compareTo(a ?? DateTime(0));

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(reactProjectsProvider);
    final load = async.value;
    final cards = load?.cards;
    final all = cards ?? const <CardProject>[];
    final errors = [...?load?.errors, if (async.hasError && load == null) '${async.error}'];

    final funnelSlugs = all.where((c) => c.type == reactFunnelType).map((c) => c.slug ?? '').join(',');
    final revenue = cards == null ? null : ref.watch(funnelRevenueProvider(funnelSlugs)).value;

    final inTab = all.where((c) => _tab == 'all' || c.type == _tab).toList();
    final query = _search.text.trim().toLowerCase();
    final projects = inTab
        .where((c) => _status == null || cardStatusOf(c) == _status)
        .where((c) =>
            query.isEmpty ||
            c.name.toLowerCase().contains(query) ||
            (c.address.isNotEmpty ? c.address : c.url).toLowerCase().contains(query))
        .toList()
      ..sort(switch (_sort) {
        _Sort.newest => (a, b) => _byDate(a.createdAt, b.createdAt),
        _Sort.updated => (a, b) => _byDate(a.updatedAt, b.updatedAt),
        _Sort.name => (a, b) => a.name.compareTo(b.name),
      });

    final statuses = all.map(cardStatusOf).toList();
    int countOf(CardStatus s) => statuses.where((x) => x == s).length;
    final filtering = query.isNotEmpty || _status != null;
    final tabMode = _tabs.firstWhere((t) => t.id == _tab).mode;
    final tileOptions = newProjectOptions.where((o) => tabMode == null || o.mode == tabMode).toList();

    // The tile takes one grid slot on the first page, so that page holds one project fewer.
    final showTile = _grid && !filtering;
    final firstPageSize = showTile ? _perPage - 1 : _perPage;
    final lastPage = 1 + ((projects.length - firstPageSize).clamp(0, 1 << 30) / _perPage).ceil();
    final page = _page.clamp(1, lastPage);
    final pageStart = page == 1 ? 0 : firstPageSize + (page - 2) * _perPage;
    final visible = !_grid
        ? projects
        : projects.sublist(
            pageStart.clamp(0, projects.length),
            (page == 1 ? firstPageSize : pageStart + _perPage).clamp(0, projects.length),
          );

    final stats = [
      ('Projects'.tr, '${all.length}'),
      ('Live now'.tr, '${countOf(CardStatus.live) + countOf(CardStatus.changes)}'),
      ('Changes to publish'.tr, '${countOf(CardStatus.changes)}'),
      ('Funnel revenue, {days} days'.trf({'days': revenueDays}), revenue ?? '–'),
    ];

    final Widget body;
    if (cards == null) {
      body = Padding(
        padding: const EdgeInsets.only(top: 96),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const SpinIcon(size: 32, color: AppColors.primary700),
          const SizedBox(width: 12),
          Text('Loading projects...'.tr, style: twText(16, color: context.isDark ? Tw.gray400 : Tw.gray600)),
        ]),
      );
    } else if (!_grid && projects.isNotEmpty) {
      body = ReactProjectsTable(
        projects: visible,
        onDeleted: ref.read(reactProjectsProvider.notifier).removed,
        onTemplate: _template,
      );
    } else if (visible.isNotEmpty || showTile) {
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Grid(children: [
          if (showTile && page == 1)
            StartNewTile(options: tileOptions, onStart: _startProject, onRefresh: _refresh, refreshing: _refreshing),
          for (final p in visible)
            ReactProjectCard(
              key: ValueKey('${p.type}:${p.slug}'),
              project: p,
              onDeleted: ref.read(reactProjectsProvider.notifier).removed,
              onTemplate: _template,
            ),
        ]),
        Pagination(page: page, lastPage: lastPage, onChange: (p) => setState(() => _page = p), primaryAccent: true),
      ]);
    } else if (errors.isEmpty) {
      body = _Empty(filtering: filtering);
    } else {
      body = const SizedBox.shrink();
    }

    return Focus(
      onKeyEvent: _onKey,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyF, control: true): _searchFocus.requestFocus,
          const SingleActivator(LogicalKeyboardKey.keyF, meta: true): _searchFocus.requestFocus,
        },
        child: PageFrame(children: [
          _Header(
            refreshing: _refreshing,
            onRefresh: _refresh,
            onStart: _startProject,
            onBrowseTemplates: () => context.go('/templates'),
            stats: stats,
            loaded: cards != null,
          ),
          const SizedBox(height: 24),
          Align(
            alignment: Alignment.centerLeft,
            child: _Tabs(
              selected: _tab,
              countOf: (id) => id == 'all' ? all.length : all.where((c) => c.type == id).length,
              onSelect: (id) => _filter(() {
                _tab = id;
                _status = null;
              }),
            ),
          ),
          const SizedBox(height: 16),
          _Toolbar(
            search: _search,
            focus: _searchFocus,
            sort: _sort,
            grid: _grid,
            onSearch: () => _filter(() {}),
            onSort: (s) => _filter(() => _sort = s),
            onView: (g) => _filter(() => _grid = g),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _Pill(label: 'All'.tr, count: inTab.length, active: _status == null, onTap: () => _filter(() => _status = null)),
            for (final s in _statusPills)
              // A status nothing is in stays out of the way, unless it's the one selected.
              if (inTab.any((c) => cardStatusOf(c) == s) || _status == s)
                _Pill(
                  label: cardStatusLabels[s]!.tr,
                  count: inTab.where((c) => cardStatusOf(c) == s).length,
                  active: _status == s,
                  onTap: () => _filter(() => _status = s),
                ),
          ]),
          const SizedBox(height: 20),
          if (errors.isNotEmpty) _ErrorBox(message: errors.join('\n'), onRetry: _refresh),
          body,
        ]),
      ),
    );
  }
}

/// `grid-cols-1 md:grid-cols-2 xl:grid-cols-3 2xl:grid-cols-4 gap-5`, measured
/// on the content column rather than the viewport.
class _Grid extends StatelessWidget {
  const _Grid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth;
        final columns = w >= 1216 ? 4 : (w >= 720 ? 3 : (w >= 440 ? 2 : 1));
        const gap = 20.0;
        final rows = <Widget>[];
        for (var i = 0; i < children.length; i += columns) {
          rows.add(Padding(
            padding: EdgeInsets.only(bottom: i + columns < children.length ? gap : 0),
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (var c = 0; c < columns; c++) ...[
                  if (c > 0) const SizedBox(width: gap),
                  Expanded(child: i + c < children.length ? children[i + c] : const SizedBox()),
                ],
              ]),
            ),
          ));
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
      });
}

class _Header extends StatelessWidget {
  const _Header({
    required this.refreshing,
    required this.onRefresh,
    required this.onStart,
    required this.onBrowseTemplates,
    required this.stats,
    required this.loaded,
  });

  final bool refreshing;
  final VoidCallback onRefresh;
  final ValueChanged<String> onStart;
  final VoidCallback onBrowseTemplates;
  final List<(String, String)> stats;
  final bool loaded;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    // header: relative mb-6 rounded-2xl p-6 sm:p-8
    return Padding(
      padding: EdgeInsets.all(isPhone(context) ? 16 : 32),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 16,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 576),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Your projects'.tr,
                    style: twText(30, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900, lineHeight: 36)
                        .copyWith(letterSpacing: -0.75)),
                const SizedBox(height: 8),
                Text(
                  'Websites, mobile apps and sales funnels — each a real React project, designed by AI and live on its own address when you publish.'.tr,
                  style: twText(14, color: dark ? Tw.gray400 : Tw.gray600, lineHeight: 22.75),
                ),
              ]),
            ),
            Wrap(spacing: 8, runSpacing: 8, children: [
              TwButton(
                onTap: refreshing ? null : onRefresh,
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                hoverColor: dark ? Tw.gray800 : Tw.gray100,
                disabledOpacity: .6,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  refreshing
                      ? SpinIcon(icon: LucideIcons.refreshCw, size: 16, color: dark ? Tw.gray200 : Tw.gray700)
                      : Icon(LucideIcons.refreshCw, size: 16, color: dark ? Tw.gray200 : Tw.gray700),
                  const SizedBox(width: 6),
                  Text('Refresh'.tr, style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray200 : Tw.gray700)),
                ]),
              ),
              NewProjectMenu(
                label: 'Build something new'.tr,
                icon: LucideIcons.sparkles,
                onStart: onStart,
                onBrowseTemplates: onBrowseTemplates,
              ),
            ]),
          ],
        ),
        const SizedBox(height: 24),
        // grid grid-cols-2 gap-3 lg:grid-cols-4
        LayoutBuilder(builder: (context, box) {
          final columns = box.maxWidth >= 640 ? 4 : 2;
          final width = (box.maxWidth - 12 * (columns - 1)) / columns;
          return Wrap(spacing: 12, runSpacing: 12, children: [
            for (final (label, value) in stats)
              Container(
                width: width,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: dark ? Tw.gray800 : Tw.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Tooltip(
                    message: value,
                    child: Text(loaded ? value : '–',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: twText(24, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900, lineHeight: 32)),
                  ),
                  Text(label, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
                ]),
              ),
          ]);
        }),
      ]),
    );
  }
}

/// Count chip inside a tab or pill.
class _Count extends StatelessWidget {
  const _Count(this.n, {required this.active});

  final int n;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: active ? Colors.white.withValues(alpha: .2) : (dark ? Tw.gray700 : Tw.gray100),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text('$n',
          style: twText(11,
              lineHeight: 16,
              color: active ? (dark ? Tw.gray900 : Tw.white) : (dark ? Tw.gray300 : Tw.gray500))),
    );
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({required this.selected, required this.countOf, required this.onSelect});

  final String selected;
  final int Function(String) countOf;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: dark ? Tw.gray800 : Tw.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (i, t) in _tabs.indexed) ...[
            if (i > 0) const SizedBox(width: 4),
            Hoverable(
              onTap: () => onSelect(t.id),
              builder: (hover) {
                final active = selected == t.id;
                final fg = active ? (dark ? Tw.gray900 : Tw.white) : (dark ? Tw.gray300 : Tw.gray600);
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: active
                        ? (dark ? Tw.white : Tw.gray900)
                        : (hover ? (dark ? Tw.gray700 : Tw.gray100) : Colors.transparent),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(t.icon, size: 16, color: fg),
                    const SizedBox(width: 8),
                    Text(t.label.tr, style: twText(14, weight: FontWeight.w600, color: fg)),
                    _Count(countOf(t.id), active: active),
                  ]),
                );
              },
            ),
          ],
        ]),
      ),
    );
  }
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.search,
    required this.focus,
    required this.sort,
    required this.grid,
    required this.onSearch,
    required this.onSort,
    required this.onView,
  });

  final TextEditingController search;
  final FocusNode focus;
  final _Sort sort;
  final bool grid;
  final VoidCallback onSearch;
  final ValueChanged<_Sort> onSort;
  final ValueChanged<bool> onView;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final border = dark ? Tw.gray700 : Tw.gray200;
    final surface = dark ? Tw.gray800 : Tw.white;
    final inputBorder = OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: border));

    final phone = isPhone(context);
    final Widget field = SizedBox(
            height: 36,
            child: TextField(
              controller: search,
              focusNode: focus,
              onChanged: (_) => onSearch(),
              style: twText(14, color: dark ? Tw.white : Tw.gray900),
              decoration: InputDecoration(
                filled: true,
                fillColor: surface,
                hintText: 'Search websites, apps and funnels'.tr,
                hintStyle: twText(14, color: Tw.gray400),
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
                prefixIcon: const Icon(LucideIcons.search, size: 16, color: Tw.gray400),
                prefixIconConstraints: const BoxConstraints(minWidth: 36),
                // The "/" shortcut hint is for a keyboard; phones have none.
                suffixIcon: kTouchUi ? null : Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Center(
                    widthFactor: 1,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        border: Border.all(color: dark ? Tw.gray600 : Tw.gray200),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text('/', style: twText(11, lineHeight: 16, color: Tw.gray400)),
                    ),
                  ),
                ),
                suffixIconConstraints: const BoxConstraints(minWidth: 0),
                border: inputBorder,
                enabledBorder: inputBorder,
                focusedBorder: inputBorder.copyWith(borderSide: const BorderSide(color: Tw.primary500, width: 2)),
              ),
            ),
          );
    final Widget sortSelect = TwSelect(
          value: sort.name,
          options: [for (final s in _Sort.values) s.name],
          labelOf: (id) => _Sort.values.byName(id).label.tr,
          onChanged: (id) => onSort(_Sort.values.byName(id)),
        );
    final Widget viewToggle = Container(
        height: 36,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: border),
        ),
        child: Row(children: [
          for (final (value, label, icon) in [
            (true, 'Grid view'.tr, LucideIcons.grid3x3),
            (false, 'List view'.tr, LucideIcons.list),
          ]) ...[
            if (!value) const SizedBox(width: 4),
            Hoverable(
              tooltip: label,
              onTap: () => onView(value),
              builder: (hover) {
                final active = grid == value;
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: active
                        ? (dark ? Tw.gray700 : Tw.primary100)
                        : (hover ? (dark ? Tw.gray700 : Tw.gray100) : Colors.transparent),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Icon(icon,
                      size: 16,
                      color: active ? (dark ? Tw.primary400 : Tw.primary600) : (dark ? Tw.gray400 : Tw.gray500)),
                );
              },
            ),
          ],
        ]),
      );

    // Phones: search gets the full width; sort and view sit under it.
    if (phone) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        field,
        const SizedBox(height: 8),
        Row(children: [Expanded(child: sortSelect), const SizedBox(width: 8), viewToggle]),
      ]);
    }
    return Row(children: [
      // relative min-w-52 flex-1 sm:max-w-md
      Flexible(
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 448, minWidth: 208), child: field),
      ),
      const Spacer(),
      SizedBox(width: 180, child: sortSelect),
      const SizedBox(width: 8),
      viewToggle,
    ]);
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.count, required this.active, required this.onTap});

  final String label;
  final int count;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: onTap,
      builder: (hover) {
        final fg = active ? (dark ? Tw.gray900 : Tw.white) : (dark ? Tw.gray300 : Tw.gray600);
        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: active
                ? (dark ? Tw.white : Tw.gray900)
                : (hover ? (dark ? Tw.gray700 : Tw.gray100) : (dark ? Tw.gray800 : Tw.white)),
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: active ? (dark ? Tw.white : Tw.gray900) : (dark ? Tw.gray700 : Tw.gray200)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: twText(12, weight: FontWeight.w600, color: fg)),
            _Count(count, active: active),
          ]),
        );
      },
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final fg = dark ? Tw.red400 : Tw.red600;
    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: dark ? Tw.red900.withValues(alpha: .2) : Tw.red50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: dark ? Tw.red800 : Tw.red200),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SelectableText(message, style: twText(16, color: fg)),
        const SizedBox(height: 8),
        Hoverable(
          onTap: onRetry,
          builder: (hover) => Text('Try again'.tr,
              style: twText(14, color: fg, decoration: hover ? null : TextDecoration.underline)),
        ),
      ]),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.filtering});

  final bool filtering;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Padding(
      padding: const EdgeInsets.only(top: 80),
      child: Column(children: [
        Icon(LucideIcons.code, size: 56, color: dark ? Tw.gray600 : Tw.gray300),
        const SizedBox(height: 16),
        Text('No projects found'.tr, style: twText(18, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
        const SizedBox(height: 8),
        Text(
          filtering ? 'Try adjusting your search or filters.'.tr : 'Projects you build will appear here.'.tr,
          style: twText(14, color: dark ? Tw.gray400 : Tw.gray500),
        ),
      ]),
    );
  }
}
