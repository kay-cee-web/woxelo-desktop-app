import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/navigation/app_links.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/popover.dart';
import '../../../core/widgets/tw_breakpoints.dart';
import '../../auth/auth_controller.dart';
import '../../projects/widgets/react_project_card.dart';
import '../builder/builder_modes.dart';
import 'recent_projects.dart';

/// builder-launcher/CatalogSection.jsx as Home renders it for the React
/// builder modes: the Recent Project / Templates band, and under it either the
/// mode's recent projects (cards/ProjectCard.jsx) or its public template
/// gallery (react-site/ReactTemplateGallery.jsx, `fixed`, 9 at most).

/// HOME_TEMPLATE_COUNT: how many React templates Home shows.
const homeTemplateCount = 9;

/// Project status words the server sends, drawn translated on project cards.
const projectStatusWords = [/*tr*/ 'active', /*tr*/ 'inactive', /*tr*/ 'draft', /*tr*/ 'published'];

/// REACT_TEMPLATE_TYPES in HomeView: which React product's templates each
/// builder tab shows. App Converter has none.
const reactTemplateTypes = {'react': reactSiteType, 'reactMobile': reactAppType, 'funnel': reactFunnelType};

// ── Templates data (createBuilderApi(root).templates) ───────────────────────

@immutable
class ReactTemplate {
  const ReactTemplate({
    required this.slug,
    required this.name,
    this.description = '',
    this.category = '',
    this.uses = 0,
    this.previewUrl = '',
    this.mine = false,
    this.createdAt,
  });

  final String slug;
  final String name;
  final String description;
  final String category;
  final int uses;

  /// A live page the desktop cannot draw yet.
  final String previewUrl;
  final bool mine;
  final DateTime? createdAt;

  factory ReactTemplate.fromJson(Map j) => ReactTemplate(
        slug: '${j['slug'] ?? ''}',
        name: '${j['name'] ?? ''}',
        description: j['description'] is String ? j['description'] as String : '',
        category: j['category'] is String ? j['category'] as String : '',
        uses: int.tryParse('${j['uses']}') ?? 0,
        previewUrl: j['preview_url'] is String ? j['preview_url'] as String : '',
        mine: j['mine'] == true,
        createdAt: DateTime.tryParse('${j['created_at'] ?? ''}'),
      );
}

@immutable
class ReactTemplateList {
  const ReactTemplateList({required this.categories, required this.templates});

  final List<String> categories;
  final List<ReactTemplate> templates;
}

/// GET {root}/templates: the public gallery for one React product, newest
/// first, up to 200. Keyed by project type.
final reactTemplatesProvider = FutureProvider.family<ReactTemplateList, String>(
  (ref, type) async {
    ref.watch(authControllerProvider.select((s) => s.value?.email));
    final data = await ref
        .read(apiClientProvider)
        .get('${templateProduct(type).apiRoot}/templates', fallback: 'Could not load templates.'.tr);
    final categories = data is Map && data['categories'] is List
        ? (data['categories'] as List).map((e) => '$e').toList()
        : <String>[];
    final templates = data is Map && data['templates'] is List
        ? (data['templates'] as List).whereType<Map>().map(ReactTemplate.fromJson).toList()
        : <ReactTemplate>[];
    return ReactTemplateList(categories: categories, templates: templates);
  },
  retry: (_, _) => null,
);

// ── CatalogSection ───────────────────────────────────────────────────────────

/// Full width — it applies the page inset itself, because the band's borders
/// run edge to edge while its content sits inside the gutter.
class CatalogSection extends ConsumerStatefulWidget {
  const CatalogSection({super.key, this.mode, this.hasHistory});

  /// Builder mode id; defaults to the composer's ([builderModeProvider]).
  final String? mode;

  /// Whether the workspace has anything built. Defaults to HomeView's rule:
  /// recent projects are loading or non-empty.
  final bool? hasHistory;

  @override
  ConsumerState<CatalogSection> createState() => _CatalogSectionState();
}

class _CatalogSectionState extends ConsumerState<CatalogSection> {
  /// Recent Project first; falls back to Templates with nothing built yet.
  String _tab = 'history';

  @override
  Widget build(BuildContext context) {
    final String mode = widget.mode ?? ref.watch(builderModeProvider);
    final templateType = reactTemplateTypes[mode];
    final hasTemplates = templateType != null;
    final bool hasHistory;
    if (widget.hasHistory != null) {
      hasHistory = widget.hasHistory!;
    } else {
      final recent = ref.watch(recentProjectsProvider(continueProjectCount));
      hasHistory = recent.isLoading || (recent.value?.isNotEmpty ?? false);
    }
    final showingHistory = hasHistory && (_tab == 'history' || !hasTemplates);

    if (!hasTemplates && !hasHistory) return const SizedBox.shrink();

    final history = showingHistory ? ref.watch(modeHistoryProvider(mode)) : null;
    final historyLoading = history?.isLoading ?? false;

    final projectsHref = mode == 'react' || mode == 'reactMobile' || mode == 'funnel' ? '/react-projects' : '/all-projects';
    final viewAllHref = showingHistory ? projectsHref : '/templates?type=$templateType';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionSwitchBand(
          tabs: [
            if (hasHistory) (id: 'history', label: 'Recent Project'.tr),
            if (hasTemplates) (id: 'ai-builder', label: 'Templates'.tr),
          ],
          active: showingHistory ? 'history' : 'ai-builder',
          onChange: (id) => setState(() => _tab = id),
          actions: [
            if (showingHistory)
              _RefreshButton(
                loading: historyLoading,
                onTap: () => ref.invalidate(modeHistoryProvider(mode)),
              ),
            _ViewAllLink(
              label: showingHistory ? 'View Projects'.tr : 'View Templates'.tr,
              onTap: () => AppLinks.open(context, viewAllHref),
            ),
          ],
        ),
        const SizedBox(height: 48),
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 0, 32, 40),
          child: showingHistory
              ? _HistoryBody(mode: mode, history: history!)
              : ReactTemplateGallery(key: ValueKey(templateType), type: templateType!, limit: homeTemplateCount),
        ),
      ],
    );
  }
}

/// layout/SectionSwitchBand.jsx: a 56px band ruled top and bottom, pill tabs
/// left, the showing tab's actions right.
class SectionSwitchBand extends StatelessWidget {
  const SectionSwitchBand({super.key, required this.tabs, required this.active, required this.onChange, required this.actions});

  final List<({String id, String label})> tabs;
  final String active;
  final ValueChanged<String> onChange;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final rule = BorderSide(color: dark ? Tw.gray800 : Tw.gray200);
    final tabRow = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        for (var i = 0; i < tabs.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          _TabPill(label: tabs[i].label, active: tabs[i].id == active, onTap: () => onChange(tabs[i].id)),
        ],
      ]),
    );
    final actionRow = Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < actions.length; i++) ...[
        if (i > 0) const SizedBox(width: 8),
        actions[i],
      ],
    ]);
    // Phones: the tabs get the whole width and the actions sit under them.
    if (MediaQuery.sizeOf(context).width < 640) {
      return Container(
        padding: EdgeInsets.symmetric(horizontal: pageInset(context), vertical: 10),
        decoration: BoxDecoration(border: Border(top: rule, bottom: rule)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          tabRow,
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 10),
            SingleChildScrollView(scrollDirection: Axis.horizontal, child: actionRow),
          ],
        ]),
      );
    }
    return Container(
      height: 56,
      padding: EdgeInsets.symmetric(horizontal: pageInset(context)),
      decoration: BoxDecoration(border: Border(top: rule, bottom: rule)),
      child: Row(children: [
        Expanded(child: tabRow),
        const SizedBox(width: 16),
        actionRow,
      ]),
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({required this.label, required this.active, required this.onTap});

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: onTap,
      builder: (hover) {
        final Color? bg = active
            ? Tw.primary600
            : hover
                ? (dark ? Tw.white.withValues(alpha: .1) : Tw.gray100)
                : null;
        final fg = active
            ? Tw.white
            : hover
                ? (dark ? Tw.white : Tw.gray900)
                : (dark ? Tw.gray400 : Tw.gray500);
        return AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
            boxShadow: active ? Tw.shadowSm : null,
          ),
          child: Text(label, style: twText(12, weight: FontWeight.w600, color: fg)),
        );
      },
    );
  }
}

class _RefreshButton extends StatelessWidget {
  const _RefreshButton({required this.loading, required this.onTap});

  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return TwButton(
      onTap: loading ? null : onTap,
      color: dark ? Tw.gray800 : Tw.white,
      hoverColor: dark ? Tw.gray700 : Tw.gray50,
      border: dark ? null : Tw.gray200,
      padding: EdgeInsets.symmetric(horizontal: 14, vertical: dark ? 6 : 5),
      child: Text(loading ? 'Refreshing…'.tr : 'Refresh'.tr,
          style: twText(12, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700)),
    );
  }
}

/// ViewAllLink: the row's primary action, `hover:scale-105 hover:shadow-lg`.
class _ViewAllLink extends StatelessWidget {
  const _ViewAllLink({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Hoverable(
        onTap: onTap,
        builder: (hover) => AnimatedScale(
          scale: hover ? 1.05 : 1,
          duration: const Duration(milliseconds: 300),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Tw.primary600, Tw.primary500]),
              borderRadius: BorderRadius.circular(8),
              boxShadow: hover ? Tw.shadowLg : Tw.shadowMd,
            ),
            child: Text(label, style: twText(12, weight: FontWeight.w600, color: Tw.white)),
          ),
        ),
      );
}

/// `flex flex-col items-center justify-center py-20 text-center`.
class _Centered extends StatelessWidget {
  const _Centered({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 80),
        child: Column(mainAxisSize: MainAxisSize.min, children: children),
      );
}

/// HISTORY_GRID: `grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-6`, measured
/// on the section rather than the window.
/// Three cards a row on any normal desktop window (the web's `lg:grid-cols-3`
/// switches on the whole viewport; this measures the content column, which is
/// ~320 px narrower, so the thresholds sit lower).
int _columnsFor(double width) => width >= 720 ? 3 : (width >= 440 ? 2 : 1);

/// A CSS grid: fixed columns, rows as tall as their tallest card.
class _Grid extends StatelessWidget {
  const _Grid({required this.children, this.equalHeights = false});

  static const gap = 24.0;
  final List<Widget> children;
  final bool equalHeights;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final columns = _columnsFor(box.maxWidth);
      final rows = <Widget>[];
      for (var start = 0; start < children.length; start += columns) {
        final cells = <Widget>[];
        for (var c = 0; c < columns; c++) {
          if (c > 0) cells.add(SizedBox(width: gap));
          final i = start + c;
          cells.add(Expanded(child: i < children.length ? children[i] : const SizedBox.shrink()));
        }
        final row = Row(
            crossAxisAlignment: equalHeights ? CrossAxisAlignment.stretch : CrossAxisAlignment.start, children: cells);
        if (rows.isNotEmpty) rows.add(SizedBox(height: gap));
        rows.add(equalHeights ? IntrinsicHeight(child: row) : row);
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
    });
  }
}

class _HistoryBody extends ConsumerWidget {
  const _HistoryBody({required this.mode, required this.history});

  final String mode;
  final AsyncValue<List<CardProject>> history;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = context.isDark;
    void reload() => ref.invalidate(modeHistoryProvider(mode));

    if (history.isLoading) {
      return _Centered(children: [
        SpinIcon(size: 32, color: dark ? Tw.primary700 : Tw.gray600),
        const SizedBox(height: 16),
        Text('Loading your projects...'.tr, style: twText(14, color: dark ? Tw.gray400 : Tw.gray600)),
      ]);
    }

    if (history.hasError) {
      return _Centered(children: [
        Text('${history.error}', textAlign: TextAlign.center, style: twText(18, color: dark ? Tw.red400 : Tw.red600)),
        const SizedBox(height: 16),
        _RetryButton(onTap: reload),
      ]);
    }

    final projects = history.value ?? const [];
    if (projects.isEmpty) {
      return _Centered(children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(color: dark ? Tw.gray800 : Tw.gray100, borderRadius: BorderRadius.circular(16)),
          child: Icon(LucideIcons.history, size: 32, color: dark ? Tw.gray500 : Tw.gray400),
        ),
        const SizedBox(height: 16),
        Text('No projects yet'.tr, style: twText(18, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700)),
        const SizedBox(height: 8),
        Text(emptyHistoryFor(mode), textAlign: TextAlign.center, style: twText(14, color: Tw.gray500)),
      ]);
    }

    return _Grid(children: [
      for (final project in projects)
        CatalogProjectCard(
          key: ValueKey('${project.type}:${project.id}'),
          project: project,
          onDeleted: (_) {
            reload();
            ref.invalidate(recentProjectsProvider);
          },
        ),
    ]);
  }
}

class _RetryButton extends StatelessWidget {
  const _RetryButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return TwButton(
      onTap: onTap,
      color: dark ? Tw.gray800 : Tw.gray200,
      hoverColor: dark ? Tw.gray700 : Tw.gray300,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: Text('Retry'.tr, style: twText(16, color: dark ? Tw.white : Tw.gray900)),
    );
  }
}

// ── cards/ProjectCard.jsx ────────────────────────────────────────────────────

/// The All Projects tile, as Home's Recent Project grid renders it
/// (`showTypeBadge={false}`): artwork with Edit with AI (and Custom Edit for
/// the older kinds) on hover, the category pill, the status, the ⋯ menu, the
/// name, the view link and the created date.
class CatalogProjectCard extends ConsumerStatefulWidget {
  const CatalogProjectCard({
    super.key,
    required this.project,
    this.showTypeBadge = false,
    this.showCategoryBadge = true,
    this.onDeleted,
  });

  final CardProject project;
  final bool showTypeBadge;
  final bool showCategoryBadge;
  final ValueChanged<CardProject>? onDeleted;

  @override
  ConsumerState<CatalogProjectCard> createState() => _CatalogProjectCardState();
}

class _CatalogProjectCardState extends ConsumerState<CatalogProjectCard> {
  bool _deleting = false;

  static String _formatCreated(DateTime? value) =>
      value == null ? '—' : DateFormat('MMM d, yyyy, hh:mm a').format(value);

  Future<void> _delete() async {
    setState(() => _deleting = true);
    final gone = await ProjectCardActions.delete(context, ref, widget.project);
    if (!mounted) return;
    setState(() => _deleting = false);
    if (gone) widget.onDeleted?.call(widget.project);
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final project = widget.project;
    final isWebToApp = project.type == 'website_to_mobileapp';
    final showCustomEdit = project.type != 'mobile_app' && !isReactType(project.type);
    final viewLink = projectViewLink(project);
    final published = project.status == 'published';

    Widget hoverButton({required IconData icon, required String label, required bool primary, required VoidCallback onTap}) =>
        TwButton(
          onTap: onTap,
          radius: 6,
          shadow: Tw.shadow,
          color: primary ? Tw.primary600 : (dark ? Tw.gray600 : Tw.white),
          hoverColor: primary ? Tw.primary700 : (dark ? Tw.gray700 : Tw.gray100),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 16, color: primary || dark ? Tw.white : Tw.gray900),
            const SizedBox(width: 8),
            Text(label, style: twText(12, color: primary || dark ? Tw.white : Tw.gray900)),
          ]),
        );

    return Hoverable(
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: dark ? Tw.gray800 : Tw.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
          boxShadow: hover ? Tw.shadow : const [],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(fit: StackFit.expand, children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: dark ? const [Tw.gray700, Tw.gray800] : const [Tw.gray100, Tw.gray200],
                  ),
                ),
                child: Center(
                  child: Icon(projectIconForWeight(project.type, 200),
                      size: 96, color: dark ? Tw.gray600 : Tw.gray300),
                ),
              ),
              // A phone preview keeps its frame; the page inside it is a web
              // view the desktop does not have yet.
              if (project.thumbnailUrl.isNotEmpty && project.thumbnailPhone)
                Center(
                  child: Container(
                    width: 78,
                    height: 156,
                    decoration: BoxDecoration(
                      color: Tw.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Tw.gray700, width: 2),
                      boxShadow: Tw.shadowMd,
                    ),
                    child: Icon(projectIconFor(project.type), size: 20, color: Tw.gray300),
                  ),
                ),
              AnimatedOpacity(
                opacity: hover ? 1 : 0,
                duration: const Duration(milliseconds: 300),
                child: ColoredBox(color: Tw.black.withValues(alpha: .2)),
              ),
              if (widget.showCategoryBadge && project.category != null)
                Positioned(
                  left: 12,
                  top: 12,
                  child: _CategoryPill(category: project.category!),
                ),
              if (widget.showTypeBadge)
                Positioned(
                  right: 12,
                  top: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: project.type == 'website'
                          ? (dark ? Tw.primary600 : Tw.primary100)
                          : (dark ? const Color(0xFF164E63) : const Color(0xFFCFFAFE)),
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: Tw.shadowSm,
                    ),
                    child: Text(projectTypeLabel(project.type),
                        softWrap: false,
                        style: twText(12,
                            weight: FontWeight.w600,
                            color: project.type == 'website'
                                ? Tw.primary700
                                : (dark ? const Color(0xFF67E8F9) : const Color(0xFF0E7490)))),
                  ),
                ),
              Positioned(
                left: 8,
                right: 8,
                bottom: 16,
                child: IgnorePointer(
                  ignoring: !(hover || kTouchUi),
                  child: AnimatedOpacity(
                    opacity: hover || kTouchUi ? 1 : 0,
                    duration: const Duration(milliseconds: 300),
                    child: Builder(builder: (context) {
                      final buttons = [
                        if (showCustomEdit)
                          hoverButton(
                            icon: isWebToApp ? LucideIcons.settings : LucideIcons.squarePen,
                            label: isWebToApp ? 'Settings'.tr : 'Custom Edit'.tr,
                            primary: false,
                            onTap: () => ProjectCardActions.customEdit(context, project),
                          ),
                        hoverButton(
                          icon: LucideIcons.brain,
                          label: 'Edit with AI'.tr,
                          primary: true,
                          onTap: () => ProjectCardActions.editWithAi(context, project),
                        ),
                      ];
                      if (!kTouchUi) {
                        return Row(
                          mainAxisAlignment: showCustomEdit ? MainAxisAlignment.spaceBetween : MainAxisAlignment.center,
                          children: buttons,
                        );
                      }
                      // A narrow phone card shrinks the pair rather than overflowing.
                      return FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          for (final (i, b) in buttons.indexed) ...[if (i > 0) const SizedBox(width: 8), b],
                        ]),
                      );
                    }),
                  ),
                ),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: published ? (dark ? Tw.emerald900 : AppColors.emerald100) : (dark ? Tw.gray700 : Tw.gray100),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  // The server's value, lower case as on the web; the known
                  // ones (projectStatusWords) are translated.
                  child: Text(project.status.tr,
                      style: twText(12,
                          weight: FontWeight.w600,
                          color: published ? (dark ? Tw.emerald300 : Tw.emerald700) : (dark ? Tw.gray300 : Tw.gray700))),
                ),
                const Spacer(),
                _CardMenu(
                  project: project,
                  showCustomEdit: showCustomEdit,
                  isDeleting: _deleting,
                  onDelete: _delete,
                ),
              ]),
              const SizedBox(height: 12),
              Text(project.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: twText(20, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
              const SizedBox(height: 4),
              if (viewLink != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: HoverLink(
                    text: viewLink.label,
                    tooltip: viewLink.label,
                    style: twText(14, color: dark ? Tw.primary400 : Tw.primary600),
                    onTap: () => AppLinks.openExternal(viewLink.href),
                  ),
                )
              else
                Text('No URL set'.tr, maxLines: 1, style: twText(14, color: Tw.gray400)),
              const SizedBox(height: 12),
              Row(children: [
                Icon(LucideIcons.calendarDays, size: 14, color: dark ? Tw.gray400 : Tw.gray500),
                const SizedBox(width: 6),
                Expanded(
                  child: Text('Created {date}'.trf({'date': _formatCreated(project.createdAt)}),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// cards/CategoryPill.jsx.
class _CategoryPill extends StatelessWidget {
  const _CategoryPill({required this.category});

  final ProjectCategory category;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Tooltip(
      message: category.value,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: dark ? Tw.gray900.withValues(alpha: .8) : Tw.white.withValues(alpha: .9),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: dark ? Tw.white.withValues(alpha: .1) : Tw.black.withValues(alpha: .05)),
          boxShadow: Tw.shadowSm,
        ),
        child: Text(category.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: twText(12, weight: FontWeight.w600, color: dark ? Tw.gray200 : Tw.gray700)),
      ),
    );
  }
}

class _CardMenu extends StatelessWidget {
  const _CardMenu({required this.project, required this.showCustomEdit, required this.isDeleting, required this.onDelete});

  final CardProject project;
  final bool showCustomEdit;
  final bool isDeleting;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final isWebToApp = project.type == 'website_to_mobileapp';

    Widget item(IconData icon, Color? iconColor, String label, VoidCallback onTap, {bool danger = false}) => TwButton(
          onTap: onTap,
          hoverColor:
              danger ? (dark ? Tw.red900.withValues(alpha: .2) : Tw.red50) : (dark ? Tw.gray700 : Tw.gray100),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(children: [
            Icon(icon, size: 16, color: danger ? (dark ? Tw.red400 : Tw.red600) : iconColor),
            const SizedBox(width: 12),
            Text(label,
                style: twText(14,
                    color: danger ? (dark ? Tw.red400 : Tw.red600) : (dark ? Tw.gray300 : Tw.gray700))),
          ]),
        );

    return Popover(
      targetAnchor: Alignment.bottomRight,
      followerAnchor: Alignment.topRight,
      anchor: (context, toggle, open) => Opacity(
        opacity: isDeleting ? .5 : 1,
        child: TwButton(
          onTap: isDeleting ? null : toggle,
          disabledOpacity: 1,
          hoverColor: dark ? Tw.gray700 : Tw.gray100,
          padding: const EdgeInsets.all(4),
          child: isDeleting
              ? const SpinIcon(size: 20, color: Tw.gray400)
              : const Icon(LucideIcons.ellipsisVertical, size: 20, color: Tw.gray400),
        ),
      ),
      panel: (context, close) => Container(
        constraints: const BoxConstraints(minWidth: 160),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        decoration: BoxDecoration(
          color: dark ? Tw.gray800 : Tw.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
          boxShadow: Tw.shadowLg,
        ),
        child: IntrinsicWidth(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (showCustomEdit)
              item(isWebToApp ? LucideIcons.settings : LucideIcons.squarePen, Tw.gray500,
                  isWebToApp ? 'Settings'.tr : 'Custom Edit'.tr, () {
                close();
                ProjectCardActions.customEdit(context, project);
              }),
            item(LucideIcons.brain, Tw.purple500, 'Edit with AI'.tr, () {
              close();
              ProjectCardActions.editWithAi(context, project);
            }),
            item(LucideIcons.chartNoAxesColumn, Tw.blue500, 'Analytics'.tr, () {
              close();
              ProjectCardActions.viewStatistics(context, project);
            }),
            item(LucideIcons.trash2, null, 'Delete'.tr, () {
              close();
              onDelete();
            }, danger: true),
          ]),
        ),
      ),
    );
  }
}

// ── ReactTemplateGallery.jsx (fixed: one product, as on Home) ───────────────

const _typeChips = {'mobile app': /*tr*/ 'Mobile app', 'sales funnel': /*tr*/ 'Sales funnel', 'website': /*tr*/ 'Website'};

/// The /templates page's sort (SORTS in ReactTemplateGallery.jsx).
enum TemplateSort {
  newest(/*tr*/ 'Newest first'),
  // Templates carry no updated time, so this reads as newest.
  updated(/*tr*/ 'Recently updated'),
  name(/*tr*/ 'Name A–Z');

  const TemplateSort(this._label);
  final String _label;

  /// In the current language.
  String get label => _label.tr;
}

/// One product's public templates: category pills, then a grid of up to
/// [limit] cards, filtered by [search] and ordered by [sort].
class ReactTemplateGallery extends ConsumerStatefulWidget {
  const ReactTemplateGallery({
    super.key,
    required this.type,
    this.limit,
    this.search = '',
    this.sort = TemplateSort.newest,
    this.fixed = true,
  });

  /// One product only, as on Home: the empty state offers "Build a …
  /// template" itself. The /templates page has that button in its top bar.
  final bool fixed;

  /// A React project type: react_site, react_app or react_funnel.
  final String type;
  final int? limit;

  /// The page's search box: name or description (the /templates page).
  final String search;
  final TemplateSort sort;

  @override
  ConsumerState<ReactTemplateGallery> createState() => _ReactTemplateGalleryState();
}

class _ReactTemplateGalleryState extends ConsumerState<ReactTemplateGallery> {
  String _category = 'all';

  @override
  void didUpdateWidget(ReactTemplateGallery old) {
    super.didUpdateWidget(old);
    // A category belongs to one product, so switching product starts on All.
    if (old.type != widget.type) _category = 'all';
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final product = templateProduct(widget.type);
    final list = ref.watch(reactTemplatesProvider(product.type));
    final loaded = list.hasValue && !list.isLoading ? list.value : null;
    final templates = loaded?.templates ?? const <ReactTemplate>[];
    final categories = (loaded?.categories.isNotEmpty ?? false) ? loaded!.categories : product.categories;

    final query = widget.search.trim().toLowerCase();
    final shown = templates
        .where((t) => _category == 'all' || t.category == _category)
        .where((t) => query.isEmpty || t.name.toLowerCase().contains(query) || t.description.toLowerCase().contains(query))
        .toList()
      ..sort(widget.sort == TemplateSort.name
          ? (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())
          : (a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
    final visible = widget.limit == null ? shown : shown.take(widget.limit!).toList();

    Widget body;
    if (list.hasError && !list.isLoading) {
      body = Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: dark ? Tw.red900.withValues(alpha: .2) : Tw.red50,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: dark ? Tw.red800 : Tw.red200),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${list.error}', style: twText(16, color: dark ? Tw.red400 : Tw.red600)),
          const SizedBox(height: 8),
          HoverLink(
            text: 'Try again'.tr,
            style: twText(14, color: dark ? Tw.red400 : Tw.red600, decoration: TextDecoration.underline),
            onTap: () => ref.invalidate(reactTemplatesProvider(product.type)),
          ),
        ]),
      );
    } else if (loaded == null) {
      body = Padding(
        padding: const EdgeInsets.only(top: 96),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const SpinIcon(size: 32, color: Tw.primary700),
          const SizedBox(width: 12),
          Flexible(child: Text('Loading templates...'.tr, style: twText(16, color: dark ? Tw.gray400 : Tw.gray600))),
        ]),
      );
    } else if (visible.isNotEmpty) {
      body = _Grid(
        equalHeights: true,
        children: [
          for (final t in visible)
            ReactTemplateCard(
              key: ValueKey(t.slug),
              template: t,
              product: product,
              onUse: () => showUseTemplateDialog(context, template: t, product: product),
            ),
        ],
      );
    } else {
      body = Padding(
        padding: const EdgeInsets.only(top: 80),
        child: Column(children: [
          Icon(LucideIcons.layoutTemplate, size: 56, color: dark ? Tw.gray600 : Tw.gray300),
          const SizedBox(height: 16),
          Text(templates.isNotEmpty ? 'No templates match'.tr : 'No {noun} templates yet'.trf({'noun': product.noun.tr}),
              textAlign: TextAlign.center,
              style: twText(18, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
          const SizedBox(height: 8),
          Text(
            templates.isNotEmpty
                ? 'Try another category or search.'.tr
                : 'Save one of your {products} as a template from its ⋯ menu, or build one from scratch.'.trf({
                    // English lowercases the product ("websites"); other languages keep their own casing.
                    'products': Translations.code == 'en' ? product.label.toLowerCase() : product.label.tr,
                  }),
            textAlign: TextAlign.center,
            style: twText(14, color: dark ? Tw.gray400 : Tw.gray500),
          ),
          if (widget.fixed && templates.isEmpty) ...[
            const SizedBox(height: 16),
            TwButton(
              onTap: () => showNewTemplateDialog(context, product.type),
              height: 36,
              color: dark ? Tw.gray800 : Tw.white,
              hoverColor: dark ? Tw.gray700 : Tw.gray50,
              border: dark ? Tw.gray700 : Tw.gray200,
              shadow: Tw.shadowSm,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(LucideIcons.plus, size: 16, color: dark ? Tw.white : Tw.gray900),
                const SizedBox(width: 4),
                Text('Build a {noun} template'.trf({'noun': product.noun.tr}),
                    style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
              ]),
            ),
          ],
        ]),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 6, runSpacing: 6, children: [
        _CategoryChip(label: 'All'.tr, active: _category == 'all', onTap: () => setState(() => _category = 'all')),
        for (final id in categories)
          _CategoryChip(label: categoryLabel(id), active: _category == id, onTap: () => setState(() => _category = id)),
      ]),
      const SizedBox(height: 20),
      body,
    ]);
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({required this.label, required this.active, required this.onTap});

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: onTap,
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: active
              ? (dark ? Tw.white : Tw.gray900)
              : hover
                  ? (dark ? Tw.gray800 : Tw.gray100)
                  : null,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(label,
            style: twText(12,
                weight: FontWeight.w600,
                color: active ? (dark ? Tw.gray900 : Tw.white) : (dark ? Tw.gray300 : Tw.gray600))),
      ),
    );
  }
}

String _initials(String name) {
  final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2);
  final s = words.map((w) => w[0]).join().toUpperCase();
  return s.isEmpty ? 'T' : s;
}

/// TemplateCard in ReactTemplateGallery.jsx.
class ReactTemplateCard extends StatelessWidget {
  const ReactTemplateCard({super.key, required this.template, required this.product, required this.onUse});

  final ReactTemplate template;
  final TemplateProduct product;
  final VoidCallback onUse;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final uses = template.uses;
    return Hoverable(
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: dark ? Tw.darkCard : Tw.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
          boxShadow: hover ? Tw.shadowMd : const [],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          BrowserBar(caption: categoryLabel(template.category)),
          AspectRatio(
            aspectRatio: 16 / 10,
            child: Stack(fit: StackFit.expand, children: [
              TemplateArtwork(template: template, phone: product.type == reactAppType),
              Positioned(
                right: 10,
                top: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  decoration: BoxDecoration(
                    color: dark ? Tw.gray900 : Tw.white,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: Tw.shadowSm,
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(product.icon, size: 12, color: dark ? Tw.primary300 : Tw.primary700),
                    const SizedBox(width: 4),
                    Text(_typeChips[product.noun]?.tr ?? '',
                        style: twText(12, weight: FontWeight.w600, color: dark ? Tw.primary300 : Tw.primary700)),
                  ]),
                ),
              ),
            ]),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Tooltip(
                  message: template.name,
                  child: Text(template.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
                ),
                const SizedBox(height: 2),
                Text(uses == 1 ? 'Used once'.tr : 'Used {count} times'.trf({'count': uses}),
                    style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
                if (template.description.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(template.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: twText(12, color: dark ? Tw.gray300 : Tw.gray600)),
                ],
                const Spacer(),
                const SizedBox(height: 16),
                Row(children: [
                  Expanded(
                    child: TwButton(
                      onTap: onUse,
                      color: Tw.primary600,
                      hoverColor: Tw.primary700,
                      shadow: Tw.shadowSm,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: Text('Use template'.tr, style: twText(12, weight: FontWeight.w600, color: Tw.white)),
                    ),
                  ),
                  if (template.previewUrl.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: TwButton(
                        onTap: () => AppLinks.openExternal(template.previewUrl),
                        hoverColor: dark ? Tw.gray800 : Tw.gray100,
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        child: Text('Preview'.tr,
                            style: twText(12, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray600)),
                      ),
                    ),
                  ],
                ]),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// TemplateArtwork: the initials placard when there is no preview — and,
/// since the desktop cannot draw a live preview yet, when there is one too
/// (an app template still gets its phone frame).
class TemplateArtwork extends StatelessWidget {
  const TemplateArtwork({super.key, required this.template, required this.phone});

  final ReactTemplate template;
  final bool phone;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    if (template.previewUrl.isNotEmpty && phone) {
      return Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dark ? const [Tw.gray800, Tw.gray700] : const [Tw.violet100, Tw.primary100],
          ),
        ),
        alignment: Alignment.center,
        child: Container(
          width: 88,
          height: 176,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Tw.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Tw.gray700, width: 2),
            boxShadow: Tw.shadowLg,
          ),
          child: Text(_initials(template.name),
              style: twText(20, weight: FontWeight.w700, color: Tw.gray300, lineHeight: 20)),
        ),
      );
    }
    return Container(
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Tw.primary600, Tw.sky400]),
      ),
      child: Text(_initials(template.name),
          style: twText(48, weight: FontWeight.w700, color: Tw.white.withValues(alpha: .9))
              .copyWith(letterSpacing: -1.2)),
    );
  }
}

// ── ReactTemplateDialogs.jsx: UseTemplateDialog ──────────────────────────────

/// Names the new project a template is copied into (POST
/// {root}/templates/{slug}/use), then opens it in its builder — in the
/// browser, since the builders are not native yet.
Future<void> showUseTemplateDialog(BuildContext context,
        {required ReactTemplate template, required TemplateProduct product}) =>
    showWoxeloDialog<void>(context, builder: (_) => UseTemplateDialog(template: template, product: product));

class UseTemplateDialog extends ConsumerStatefulWidget {
  const UseTemplateDialog({super.key, required this.template, required this.product});

  final ReactTemplate template;
  final TemplateProduct product;

  @override
  ConsumerState<UseTemplateDialog> createState() => _UseTemplateDialogState();
}

class _UseTemplateDialogState extends ConsumerState<UseTemplateDialog> {
  late final _name = TextEditingController(text: widget.template.name);
  String _error = '';
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _setBusy(bool value) {
    setState(() => _busy = value);
    WoxeloDialogBusy.of(context)?.value = value;
  }

  Future<void> _submit() async {
    final problem = templateNameProblem(_name.text);
    if (problem.isNotEmpty) {
      setState(() => _error = problem);
      return;
    }
    _setBusy(true);
    setState(() => _error = '');
    final product = widget.product;
    try {
      final data = await ref.read(apiClientProvider).post(
            '${product.apiRoot}/templates/${Uri.encodeComponent(widget.template.slug)}/use',
            body: {'name': _name.text.trim()},
            fallback: 'Could not copy this template.'.tr,
          );
      final record = data is Map ? data[product.recordKey] : null;
      final slug = record is Map ? record['slug'] : null;
      if (slug == null || '$slug'.isEmpty) throw ApiException('The backend answered: {data}'.trf({'data': data}));
      // The copy is a new project: the lists that show it reload.
      ref.invalidate(recentProjectsProvider);
      ref.invalidate(modeHistoryProvider);
      if (!mounted) return;
      WoxeloDialogBusy.of(context)?.value = false;
      final navigator = Navigator.of(context);
      await AppLinks.open(context, '${product.builderPath}/$slug');
      navigator.pop();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      _setBusy(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      width: 448,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: Tw.shadow2xl,
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Use this template'.tr, style: twText(16, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
        const SizedBox(height: 4),
        Text(
          'Every page of "{name}" is copied into a new {noun} of your own. Change anything in chat afterwards.'
              .trf({'name': widget.template.name, 'noun': widget.product.noun.tr}),
          style: twText(12, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 12 * 1.625),
        ),
        const SizedBox(height: 16),
        Text.rich(
          TextSpan(children: [
            TextSpan(text: 'Name'.tr),
            const TextSpan(text: ' '),
            TextSpan(
              text: "(can't start with a number)".tr,
              style: TextStyle(fontWeight: FontWeight.w400, color: dark ? Tw.gray400 : Tw.gray500),
            ),
          ]),
          style: twText(12, weight: FontWeight.w600, color: dark ? Tw.gray100 : Tw.gray900),
        ),
        const SizedBox(height: 4),
        TextField(
          controller: _name,
          autofocus: true,
          enabled: !_busy,
          maxLength: 120,
          onSubmitted: (_) => _submit(),
          style: twText(14, color: dark ? Tw.white : Tw.gray900),
          decoration: twInputDecoration(context),
        ),
        if (_error.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(_error, style: twText(12, color: dark ? Tw.red400 : Tw.red600)),
        ],
        const SizedBox(height: 20),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TwButton(
            onTap: _busy ? null : () => Navigator.of(context).pop(),
            color: dark ? Tw.gray800 : Tw.white,
            hoverColor: dark ? Tw.gray700 : Tw.gray50,
            border: dark ? Tw.gray700 : Tw.gray200,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text('Cancel'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
          ),
          const SizedBox(width: 8),
          TwButton(
            onTap: _busy ? null : _submit,
            color: Tw.primary600,
            hoverColor: Tw.primary700,
            shadow: Tw.shadowSm,
            disabledOpacity: .6,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (_busy) ...[
                const SpinIcon(size: 16, color: Tw.white),
                const SizedBox(width: 8),
              ],
              Text('Create'.tr, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
            ]),
          ),
        ]),
      ]),
    );
  }
}
