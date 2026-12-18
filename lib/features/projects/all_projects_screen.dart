import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/navigation/app_links.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/form_widgets.dart' show showToast;
import '../../core/widgets/hoverable.dart';
import '../../core/widgets/pagination.dart';
import '../../core/widgets/popover.dart';
import '../home/catalog/catalog_section.dart' show CatalogProjectCard;
import '../shell/page_frame.dart';
import '../tools/email/email_api.dart' show EmailRow;
import '../tools/email/email_data_table.dart';
import 'widgets/react_project_card.dart';

/// fetchProjects in the web AuthContext: GET /projects with the page's
/// filters. The API returns every project at once (`projects | data.data |
/// data`), so the grid pages client-side.
class AllProjectsApi {
  AllProjectsApi(this._api);

  final ApiClient _api;

  Future<List<CardProject>> fetch({String search = '', String status = '', String type = ''}) async {
    final result = await _api.get('/projects', query: {
      'page': '1',
      if (status.isNotEmpty) 'status': status,
      if (type.isNotEmpty) 'type': type,
      if (search.isNotEmpty) 'search': search,
      // Never served from cache: a project just created must show.
      '_t': '${DateTime.now().millisecondsSinceEpoch}',
    }, fallback: 'Failed to load projects. Please try again.'.tr);
    Object? list;
    if (result is Map) {
      final data = result['data'];
      list = result['projects'] ?? (data is Map ? data['data'] : null) ?? data;
    }
    if (list is! List) throw ApiException('Unexpected response format: projects is not an array'.tr);
    return [for (final r in list) if (r is Map) CardProject.fromProjectsRow(r)];
  }
}

final allProjectsApiProvider = Provider<AllProjectsApi>((ref) => AllProjectsApi(ref.watch(apiClientProvider)));

/// PROJECT_TYPES in cards/projectCardConfig.js.
const legacyProjectTypes = [
  ('website', /*tr*/ 'Website'),
  ('mobile_app', /*tr*/ 'Mobile App'),
  ('website_to_mobileapp', /*tr*/ 'Website to Mobile App'),
  ('legal_page', /*tr*/ 'Legal Page'),
];

/// StatusDropdown.jsx's options: (value, colour).
const _statusOptions = [/*tr*/ 'All Status', /*tr*/ 'Draft', /*tr*/ 'Published', /*tr*/ 'In Progress', /*tr*/ 'Archived'];

/// (Projects)/all-projects/page.jsx: every project on the older /projects
/// backend (websites, mobile apps, legal pages, converted sites).
class AllProjectsScreen extends ConsumerStatefulWidget {
  const AllProjectsScreen({super.key});

  @override
  ConsumerState<AllProjectsScreen> createState() => _AllProjectsScreenState();
}

class _AllProjectsScreenState extends ConsumerState<AllProjectsScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _status = 'All Status';
  String _type = 'all';
  bool _grid = true;
  int _gridPage = 1;
  int _perPage = 12;

  List<CardProject> _projects = const [];
  bool _loading = true;
  String? _error;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  /// Search waits 500 ms after typing stops; filters load at once.
  void _onSearch(String _) {
    _debounce?.cancel();
    setState(() => _gridPage = 1);
    _debounce = Timer(const Duration(milliseconds: 500), _load);
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await ref.read(allProjectsApiProvider).fetch(
            search: _search.text,
            status: _status == 'All Status' ? '' : _status.toLowerCase(),
            type: _type == 'all' ? '' : _type,
          );
      if (!mounted || request != _request) return;
      setState(() {
        _projects = rows;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _projects = const [];
        _error = e.message.isNotEmpty ? e.message : 'Failed to load projects. Please try again.'.tr;
        _loading = false;
      });
    }
  }

  void _removed(CardProject p) => setState(() => _projects = _projects.where((x) => x.id != p.id).toList());

  /// The list view's rows: the table filters, sorts and searches by these keys.
  List<EmailRow> _rows() => [
        for (final p in _projects)
          {
            'id': p.id,
            'name': p.name,
            'type': p.type,
            'status': p.status,
            'url': p.url,
            'created_at': p.createdAt?.toIso8601String(),
            '_project': p,
          },
      ];

  bool get _filtering => _search.text.isNotEmpty || _status != 'All Status' || _type != 'all';

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final total = _projects.length;
    final lastPage = total == 0 ? 1 : (total / _perPage).ceil();
    final page = _gridPage.clamp(1, lastPage);
    final start = (page - 1) * _perPage;
    final visible = _projects.skip(start).take(_perPage).toList();

    return PageFrame(children: [
      Row(children: [
        Expanded(
          child: Text('All Projects'.tr,
              style: twText(36, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900, lineHeight: 40)),
        ),
        // Not on the web, which reaches this from a dashboard card the desktop
        // doesn't have.
        if (_type == 'legal_page')
          TwButton(
            onTap: () => AppLinks.open(context, '/legal-pages-interface'),
            color: Tw.primary600,
            hoverColor: Tw.primary700,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(LucideIcons.plus, size: 16, color: Tw.white),
              const SizedBox(width: 8),
              Text('New legal page'.tr, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
            ]),
          ),
      ]),
      const SizedBox(height: 8),
      Text('Manage all your website and mobile app projects'.tr,
          style: twText(16, color: dark ? Tw.gray400 : Tw.gray700)),
      const SizedBox(height: 32),
      PhoneStack(phoneStretch: true, gap: 12, children: [
        Expanded(child: _searchBox(dark)),
        const SizedBox(width: 16),
        SizedBox(
          width: 220,
          child: TwSelect(
            value: _type,
            options: ['all', for (final t in legacyProjectTypes) t.$1],
            labelOf: (v) => v == 'all' ? 'Project Types'.tr : legacyProjectTypes.firstWhere((t) => t.$1 == v).$2.tr,
            onChanged: (v) {
              setState(() {
                _type = v;
                _gridPage = 1;
              });
              _load();
            },
          ),
        ),
        const SizedBox(width: 16),
        _StatusDropdown(
          value: _status,
          onChanged: (v) {
            setState(() {
              _status = v;
              _gridPage = 1;
            });
            _load();
          },
        ),
        const SizedBox(width: 16),
        _ViewSwitch(grid: _grid, onChanged: (g) => setState(() => _grid = g)),
      ]),
      const SizedBox(height: 24),
      if (_error != null) ...[
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: dark ? Tw.red900.withValues(alpha: .2) : Tw.red50,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: dark ? Tw.red800 : Tw.red200),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Error loading projects: {error}'.trf({'error': _error}), style: twText(16, color: dark ? Tw.red400 : Tw.red600)),
            const SizedBox(height: 8),
            HoverLink(
              text: 'Try again'.tr,
              style: twText(14, color: dark ? Tw.red400 : Tw.red600, decoration: TextDecoration.underline),
              onTap: _load,
            ),
          ]),
        ),
        const SizedBox(height: 24),
      ],
      if (_loading)
        Padding(
          padding: const EdgeInsets.only(top: 144),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const SpinIcon(size: 32, color: Tw.primary700),
            const SizedBox(width: 12),
            Flexible(child: Text('Loading projects...'.tr, style: twText(16, color: dark ? Tw.gray400 : Tw.gray600))),
          ]),
        )
      else ...[
        if (_grid && visible.isNotEmpty) _Grid(children: [
          for (final p in visible)
            CatalogProjectCard(key: ValueKey(p.id), project: p, showTypeBadge: true, onDeleted: _removed),
        ]),
        if (_grid && total > 0) _gridFooter(dark, page, lastPage, start, total),
        if (!_grid && total > 0)
          EmailDataTable(
            data: _rows(),
            listByDefault: true,
            shouldHaveHeader: false,
            showViewToggle: false,
            columns: _columns(dark),
            rowActions: _rowActions(),
          ),
        if (total == 0) _empty(dark),
      ],
      const SizedBox(height: 32),
    ]);
  }

  Widget _searchBox(bool dark) => Container(
        height: 38,
        decoration: BoxDecoration(
          color: dark ? Tw.gray800 : Tw.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
        ),
        child: Row(children: [
          const SizedBox(width: 16),
          const Icon(LucideIcons.search, size: 20, color: Tw.gray400),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _search,
              onChanged: _onSearch,
              style: twText(14, color: dark ? Tw.white : Tw.gray900),
              decoration: InputDecoration(
                isCollapsed: true, contentPadding: EdgeInsets.zero,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hintText: 'Search projects...'.tr,
                hintStyle: twText(14, color: Tw.gray400),
              ),
            ),
          ),
          const SizedBox(width: 16),
        ]),
      );

  Widget _gridFooter(bool dark, int page, int lastPage, int start, int total) => Container(
        margin: const EdgeInsets.only(top: 32),
        padding: const EdgeInsets.only(top: 16),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: dark ? Tw.darkBorder : Tw.gray200))),
        child: Row(children: [
          SizedBox(
            width: 84,
            child: TwSelect(
              value: '$_perPage',
              options: const ['12', '24', '48'],
              labelOf: (v) => v,
              onChanged: (v) => setState(() {
                _perPage = int.parse(v);
                _gridPage = 1;
              }),
            ),
          ),
          const SizedBox(width: 8),
          Text('entries per page'.tr, style: twText(14, color: dark ? Tw.gray400 : Tw.gray600)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              'Showing {from} to {to} of {total} entries'
                  .trf({'from': start + 1, 'to': (start + _perPage).clamp(0, total), 'total': total}),
              overflow: TextOverflow.ellipsis,
              style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray400 : Tw.gray700),
            ),
          ),
          const Spacer(),
          Pagination(
            page: page,
            lastPage: lastPage,
            onChange: (p) => setState(() => _gridPage = p),
            primaryAccent: true,
            topMargin: 0,
          ),
        ]),
      );

  Widget _empty(bool dark) {
    final faint = dark ? Tw.gray600 : Tw.gray300;
    return Padding(
      padding: const EdgeInsets.only(top: 144),
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(LucideIcons.globe, size: 64, color: faint),
          const SizedBox(width: 8),
          Icon(LucideIcons.smartphone, size: 64, color: faint),
          const SizedBox(width: 8),
          Icon(LucideIcons.scale, size: 64, color: faint),
        ]),
        const SizedBox(height: 16),
        Text('No projects found'.tr, style: twText(20, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
        const SizedBox(height: 8),
        Text(_filtering ? 'Try adjusting your search criteria'.tr : 'No projects here yet'.tr,
            style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
      ]),
    );
  }

  CardProject _project(EmailRow row) => row['_project'] as CardProject;

  List<EmailColumn> _columns(bool dark) => [
        EmailColumn(
          key: 'name',
          label: 'Project'.tr,
          sortable: true,
          render: (row) {
            final p = _project(row);
            return Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: dark ? Tw.primary900 : Tw.primary100),
                child: Text(p.name.isEmpty ? '' : p.name[0].toUpperCase(),
                    style: twText(14, weight: FontWeight.w700, color: dark ? Tw.primary400 : Tw.primary600)),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(p.name,
                      overflow: TextOverflow.ellipsis,
                      style: twText(16, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
                  if (p.url.isNotEmpty)
                    HoverLink(
                      text: p.url,
                      style: twText(14, color: dark ? Tw.primary400 : Tw.primary600),
                      onTap: () => AppLinks.openExternal(p.url.startsWith('http') ? p.url : 'https://${p.url}'),
                    )
                  else
                    Text('No URL set'.tr, style: twText(14, color: Tw.gray400)),
                ]),
              ),
            ]);
          },
        ),
        EmailColumn(
          key: 'type',
          label: 'Type'.tr,
          sortable: true,
          render: (row) => Text(
            (legacyProjectTypes.where((t) => t.$1 == row['type']).firstOrNull?.$2 ?? 'Website').tr,
            style: twText(16, color: dark ? Tw.white : Tw.gray900),
          ),
        ),
        EmailColumn(
          key: 'status',
          label: 'Status'.tr,
          sortable: true,
          render: (row) {
            final published = row['status'] == 'published';
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: published ? Tw.emerald500 : const Color(0xFFF97316),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(published ? 'Published'.tr : 'Unpublished'.tr,
                  style: twText(12, weight: FontWeight.w600, color: Tw.white)),
            );
          },
        ),
        EmailColumn(
          key: 'created_at',
          label: 'Date Created'.tr,
          sortable: true,
          render: (row) => Text(allProjectsDate(_project(row).createdAt),
              style: twText(14, color: dark ? Tw.white : Tw.gray900)),
        ),
      ];

  List<EmailRowAction> _rowActions() {
    bool hasSlug(CardProject p) {
      if ((p.slug ?? '').isNotEmpty) return true;
      showToast(context, 'This project does not have a valid slug yet.'.tr, error: true);
      return false;
    }

    return [
      EmailRowAction(
        'Custom Edit'.tr,
        (row) {
          final p = _project(row);
          if (hasSlug(p)) AppLinks.open(context, customEditUrl(p));
        },
        // Hidden for mobile apps, like the grid card.
        hidden: (row) => row['type'] == 'mobile_app',
        labelOf: (row) => row['type'] == 'website_to_mobileapp' ? 'Settings'.tr : 'Custom Edit'.tr,
      ),
      EmailRowAction('Edit with AI'.tr, (row) {
        final p = _project(row);
        if (hasSlug(p)) AppLinks.open(context, aiEditUrl(p));
      }),
      EmailRowAction('Statistics'.tr, (row) => ProjectCardActions.viewStatistics(context, _project(row))),
      EmailRowAction('Delete'.tr, (row) async {
        final p = _project(row);
        if (await ProjectCardActions.delete(context, ref, p)) _removed(p);
      }),
    ];
  }
}

/// toLocaleString('en-US', { year, month: 'short', day, hour: '2-digit',
/// minute: '2-digit' }): "Nov 20, 2026, 09:05 AM".
String allProjectsDate(DateTime? d) =>
    d == null ? 'Invalid Date'.tr : DateFormat("MMM d, y, hh:mm a").format(d.toLocal());

/// grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-6.
class _Grid extends StatelessWidget {
  const _Grid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final cols = w >= 1024 ? 4 : w >= 768 ? 2 : 1;
    const gap = 24.0;
    return Column(children: [
      for (var r = 0; r < children.length; r += cols) ...[
        if (r > 0) const SizedBox(height: gap),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var c = 0; c < cols; c++) ...[
            if (c > 0) const SizedBox(width: gap),
            Expanded(child: r + c < children.length ? children[r + c] : const SizedBox()),
          ],
        ]),
      ],
    ]);
  }
}

class _ViewSwitch extends StatelessWidget {
  const _ViewSwitch({required this.grid, required this.onChanged});

  final bool grid;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    Widget button(bool isGrid, IconData icon, String tip) => Hoverable(
          tooltip: tip,
          onTap: () => onChanged(isGrid),
          builder: (hover) {
            final on = grid == isGrid;
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: on
                    ? (dark ? Tw.gray700 : Tw.primary100)
                    : (hover ? (dark ? Tw.gray700 : Tw.gray100) : null),
                borderRadius: BorderRadius.circular(isGrid ? 4 : 8),
              ),
              child: Icon(icon,
                  size: 16, color: on ? (dark ? Tw.primary400 : Tw.primary600) : (dark ? Tw.gray400 : Tw.gray600)),
            );
          },
        );
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: dark ? Tw.gray800 : Tw.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        button(true, LucideIcons.grid3x3, 'Grid view'.tr),
        const SizedBox(width: 8),
        button(false, LucideIcons.list, 'List view'.tr),
      ]),
    );
  }
}

/// StatusDropdown.jsx: a coloured badge for the chosen status, and a menu of
/// badges with a check beside the current one.
class _StatusDropdown extends StatelessWidget {
  const _StatusDropdown({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  static (Color bg, Color fg, Color tint) _colors(String option, bool dark) => switch (option) {
        'Published' => (
            dark ? Tw.emerald900 : AppColors.emerald100,
            dark ? Tw.emerald300 : Tw.emerald700,
            dark ? Tw.emerald900.withValues(alpha: .3) : Tw.emerald50,
          ),
        'In Progress' => (
            dark ? Tw.blue900 : const Color(0xFFDBEAFE),
            dark ? Tw.blue300 : Tw.blue700,
            dark ? Tw.blue900.withValues(alpha: .3) : Tw.blue50,
          ),
        'Archived' => (
            dark ? Tw.amber900 : const Color(0xFFFEF3C7),
            dark ? Tw.amber300 : Tw.amber700,
            dark ? Tw.amber900.withValues(alpha: .3) : Tw.amber50,
          ),
        _ => (dark ? Tw.gray700 : Tw.gray100, dark ? Tw.gray300 : Tw.gray700, dark ? Tw.gray700 : Tw.gray50),
      };

  Widget _badge(String option, bool dark, {double radius = 999}) {
    final (bg, fg, _) = _colors(option, dark);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(radius)),
      child: Text(option.tr, maxLines: 1, overflow: TextOverflow.ellipsis, style: twText(12, weight: FontWeight.w600, color: fg)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Popover(
      offset: const Offset(0, 8),
      anchor: (context, toggle, open) => Hoverable(
        onTap: toggle,
        builder: (hover) => Container(
          // min-w-[180px]; the badges never need more.
          width: 180,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: dark ? Tw.gray800 : Tw.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
                color: hover ? (dark ? Tw.gray600 : Tw.gray300) : (dark ? Tw.gray700 : Tw.gray200)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            // Takes the free width, so the badge is only cut short when it must be.
            Expanded(child: Align(alignment: Alignment.centerLeft, child: _badge(value, dark))),
            const SizedBox(width: 12),
            AnimatedRotation(
              turns: open ? .5 : 0,
              duration: const Duration(milliseconds: 200),
              child: Icon(LucideIcons.chevronDown, size: 16, color: dark ? Tw.gray400 : Tw.gray500),
            ),
          ]),
        ),
      ),
      panel: (context, close) => PopoverCard(
        width: 180,
        radius: 8,
        padding: EdgeInsets.zero,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final option in _statusOptions)
            Hoverable(
              onTap: () {
                close();
                onChanged(option);
              },
              builder: (hover) {
                final (_, _, tint) = _colors(option, dark);
                final selected = option == value;
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  color: selected || hover ? tint : null,
                  child: Row(children: [
                    Expanded(child: Align(alignment: Alignment.centerLeft, child: _badge(option, dark, radius: 4))),
                    if (selected) Icon(LucideIcons.check, size: 16, color: dark ? Tw.primary400 : Tw.primary600),
                  ]),
                );
              },
            ),
        ]),
      ),
    );
  }
}
