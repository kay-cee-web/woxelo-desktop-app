import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../projects/widgets/react_project_card.dart';
import '../../shell/page_frame.dart';
import '../../../core/i18n/i18n.dart';
import '../widgets/content_collection.dart';
import 'course_widgets.dart';
import 'courses_api.dart';

/// course-category/page.jsx and CreateCourseCategoryModal.jsx.

class CategoryRow {
  CategoryRow(this.raw)
      : id = raw['id'],
        name = '${firstTruthy([raw['name']]) ?? 'Untitled'.tr}',
        description = raw['description'],
        website = '${firstTruthy([raw['platform_type']]) ?? '—'}',
        status = raw['status'] == 'Published' || raw['status'] == 'published' ? 'Published' : 'Pending',
        dateCreated = formatWebDate(raw['created_at'], longMonth: true) ?? 'N/A'.tr;

  final Json raw;
  final Object? id;
  final String name;
  final Object? description;
  final String website;
  final String status;
  final String dateCreated;
}

ContentItem categoryItem(CategoryRow c, {required VoidCallback onEdit, required VoidCallback onDelete, bool busy = false}) =>
    ContentItem(
      id: c.id ?? c.name,
      raw: c,
      title: c.name,
      subtitle: c.website != '—' ? c.website : null,
      excerpt: truthy(c.description) ? '${c.description}' : null,
      status: c.status,
      date: c.dateCreated,
      actions: [
        ContentAction(label: 'Edit category'.tr, icon: LucideIcons.pencil, onTap: onEdit),
        ContentAction(label: 'Delete category'.tr, icon: LucideIcons.trash2, danger: true, busy: busy, onTap: onDelete),
      ],
    );

class CourseCategoriesScreen extends ConsumerStatefulWidget {
  const CourseCategoriesScreen({super.key});

  @override
  ConsumerState<CourseCategoriesScreen> createState() => _CourseCategoriesScreenState();
}

class _CourseCategoriesScreenState extends ConsumerState<CourseCategoriesScreen> {
  String _status = 'All';
  Object? _deletingId;

  Future<void> _openModal([CategoryRow? edit]) async {
    final saved = await showCourseOverlay<bool>(
      context,
      alignment: Alignment.centerRight,
      builder: (_) => CreateCourseCategoryDrawer(editCategory: edit),
    );
    if (saved == true && mounted) ref.read(courseCategoriesProvider.notifier).reload();
  }

  Future<void> _delete(CategoryRow c) async {
    await showConfirmDialog(
      context,
      title: 'Delete category'.tr,
      message: 'This will permanently delete {name}. Courses in it will not be deleted. This action cannot be undone.'
          .trf({'name': c.name}),
      confirmLabel: 'Delete category'.tr,
      onConfirm: () async {
        setState(() => _deletingId = c.id);
        try {
          await ref.read(coursesApiProvider).deleteCourseCategory(c.id!);
          if (!mounted) return;
          showToast(context, 'Category deleted successfully!'.tr);
          ref.read(courseCategoriesProvider.notifier).remove(c.id);
        } on ApiException catch (e) {
          if (mounted) showToast(context, e.message.isEmpty ? 'Failed to delete category'.tr : e.message, error: true);
        } catch (_) {
          if (mounted) showToast(context, 'Something went wrong'.tr, error: true);
        } finally {
          if (mounted) setState(() => _deletingId = null);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(courseCategoriesProvider);
    // On a failed load the web page simply stops loading with an empty list.
    final categories = (state.hasError ? const <Json>[] : (state.value ?? const <Json>[])).map(CategoryRow.new).toList();
    final published = categories.where((c) => c.status == 'Published').length;
    final pending = categories.where((c) => c.status == 'Pending').length;

    return PageFrame(children: [
      CourseHeader(
        crumbs: [Crumb('Course Category'.tr)],
        title: 'Course Categories'.tr,
        subtitle: 'Organize Your Content by Categorizing Posts for Better Navigation and Reader Engagement'.tr,
        secondary: HeaderButton(
          label: 'Course Management'.tr,
          icon: LucideIcons.list,
          onTap: () => context.go('/course-management'),
        ),
        primary: HeaderButton(label: 'Create Category'.tr, icon: LucideIcons.squarePen, onTap: () => _openModal()),
      ),
      StatCards(cards: [
        StatCardData(
          title: 'Total Categories'.tr,
          value: '${categories.length}',
          icon: Icons.folder,
          bg: Tc.purple100,
          darkBg: Tc.purple900.withValues(alpha: .3),
          fg: Tc.purple600,
          darkFg: Tc.purple400,
        ),
        StatCardData(
          title: 'Published'.tr,
          value: '$published',
          icon: Icons.check_circle,
          bg: Tc.teal100,
          darkBg: Tc.teal900.withValues(alpha: .3),
          fg: Tc.teal600,
          darkFg: Tc.teal400,
        ),
        StatCardData(
          title: 'Pending'.tr,
          value: '$pending',
          icon: Icons.cancel,
          bg: Tc.orange100,
          darkBg: Tc.orange900.withValues(alpha: .3),
          fg: Tc.orange600,
          darkFg: Tc.orange400,
        ),
        StatCardData(
          title: 'Courses'.tr,
          value: '0',
          icon: Icons.school,
          bg: Tc.cyan100,
          darkBg: Tc.cyan900.withValues(alpha: .3),
          fg: Tc.cyan600,
          darkFg: Tc.cyan400,
        ),
      ]),
      const SizedBox(height: 24),
      ContentCollection(
        variant: ContentVariant.compact,
        items: [
          for (final c in categories.where((c) => _status == 'All' || c.status == _status))
            categoryItem(c, onEdit: () => _openModal(c), onDelete: () => _delete(c), busy: _deletingId == c.id),
        ],
        loading: state.isLoading,
        filters: [
          ContentFilter(
            key: 'status',
            value: _status,
            onChanged: (v) => setState(() => _status = v),
            options: [
              FilterOption(label: 'All'.tr, value: 'All', count: categories.length),
              FilterOption(label: 'Published'.tr, value: 'Published', count: published),
              FilterOption(label: 'Pending'.tr, value: 'Pending', count: pending),
            ],
          ),
        ],
        onClearFilters: () => setState(() => _status = 'All'),
        onOpen: (item) => _openModal(item.raw as CategoryRow),
        searchPlaceholder: 'Search categories…'.tr,
        perPage: 12,
        emptyState: EmptyState(
          icon: LucideIcons.folderTree,
          title: 'No categories yet'.tr,
          description: 'Group your courses into categories so learners can find what they are looking for faster.'.tr,
          action: EmptyAction(label: 'Create Category'.tr, icon: LucideIcons.squarePen, onTap: () => _openModal()),
        ),
      ),
    ]);
  }
}

// ── CreateCourseCategoryModal.jsx ────────────────────────────────────────────

/// Right-hand drawer (`max-w-3xl h-full`). Pops `true` once saved, 1.8 s after
/// the success toast, so the page reloads its list.
class CreateCourseCategoryDrawer extends ConsumerStatefulWidget {
  const CreateCourseCategoryDrawer({super.key, this.editCategory});

  final CategoryRow? editCategory;

  @override
  ConsumerState<CreateCourseCategoryDrawer> createState() => _CreateCourseCategoryDrawerState();
}

class _CreateCourseCategoryDrawerState extends ConsumerState<CreateCourseCategoryDrawer> {
  late final bool _edit = widget.editCategory != null;
  List<Json> _projects = const [];
  bool _projectsLoading = true;
  bool _loading = false;
  String _projectId = '';
  String _name = '';
  String _description = '';
  String _status = 'Published';
  Timer? _closeTimer;

  @override
  void initState() {
    super.initState();
    final raw = widget.editCategory?.raw;
    if (raw != null) {
      _projectId = truthy(raw['project_id']) ? '${raw['project_id']}' : '';
      _name = '${raw['name'] ?? ''}';
      _description = '${raw['description'] ?? ''}';
      _status = raw['status'] == 'published' || raw['status'] == 'Published' ? 'Published' : 'Pending';
    }
    _loadProjects();
  }

  @override
  void dispose() {
    _closeTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadProjects() async {
    try {
      final list = await ref.read(coursesApiProvider).fetchProjects();
      if (mounted) setState(() => _projects = list);
    } catch (_) {
      if (mounted) setState(() => _projects = const []);
    } finally {
      if (mounted) setState(() => _projectsLoading = false);
    }
  }

  Future<void> _submit() async {
    if (_name.trim().isEmpty) {
      showToast(context, 'Category name is required'.tr, error: true);
      return;
    }
    if (_projectId.isEmpty && !_edit) {
      showToast(context, 'Please select a project'.tr, error: true);
      return;
    }
    setState(() => _loading = true);
    try {
      final selected = _projects.where((p) => '${p['id']}' == _projectId).firstOrNull;
      final item = selected?['item'];
      final editRaw = widget.editCategory?.raw;
      final payload = <String, dynamic>{
        'name': _name.trim(),
        'description': _description.trim(),
        'project_id': _projectId.isNotEmpty ? _projectId : editRaw?['project_id'],
        'platform_type': firstTruthy([item is Map ? item['website_type'] : null, selected?['type'], editRaw?['platform_type']]) ?? '',
        'status': _status,
      };
      final api = ref.read(coursesApiProvider);
      if (_edit) {
        await api.updateCourseCategory(widget.editCategory!.id!, payload);
      } else {
        await api.createCourseCategory(payload);
      }
      if (!mounted) return;
      showToast(context, _edit ? 'Category updated successfully!'.tr : 'Category created successfully!'.tr);
      _closeTimer = Timer(const Duration(milliseconds: 1800), () {
        if (mounted) Navigator.of(context).pop(true);
      });
    } on ApiException catch (e) {
      if (mounted) {
        showToast(context, e.message.isEmpty
                ? (_edit ? 'Failed to update course category'.tr : 'Failed to create course category'.tr)
                : e.message,
            error: true);
      }
    } catch (e) {
      if (mounted) showToast(context, 'An error occurred'.tr, error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final skin = FieldSkin.category(dark);
    final border = dark ? Tw.darkBorder : Tw.gray300;
    final words = _description.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;

    Widget toolButton(String label, {FontWeight? weight, FontStyle? style, double size = 12}) => Hoverable(
          builder: (hover) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: hover ? (dark ? Tw.gray700 : Tw.gray200) : null,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(label,
                style: TextStyle(
                    fontSize: size, fontWeight: weight, fontStyle: style, color: dark ? Tw.white : Tw.gray900)),
          ),
        );

    return Container(
      width: 768,
      height: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: dark ? Tw.darkCard : Tw.white, borderRadius: BorderRadius.circular(8)),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Align(
              alignment: Alignment.centerRight,
              child: CIconButton(
                icon: LucideIcons.x,
                tooltip: 'Close'.tr,
                size: 24,
                padding: 0,
                onTap: () => Navigator.of(context).maybePop(),
                color: Tw.gray400,
                hoverColor: dark ? Tw.gray300 : Tw.gray600,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: dark ? Tw.darkBorder : Tw.gray200))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_edit ? 'Edit Course Category'.tr : 'Create a New Course Category'.tr,
                  style: twText(30, lineHeight: 36, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
              const SizedBox(height: 4),
              Text('Organize and Classify Your Content for Improved Navigation and Audience Engagement.'.tr,
                  style: twText(14, color: dark ? Tw.gray400 : Tw.gray700)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              CLabel('Project'.tr, required: !_edit),
              if (_projectsLoading)
                Text('Loading projects...'.tr, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500))
              else
                CSelect(
                  value: _projectId,
                  skin: skin,
                  onChanged: (v) => setState(() => _projectId = v),
                  options: [
                    CSelectOption('', 'Select Project'.tr),
                    for (final p in _projects)
                      CSelectOption('${p['id']}', '${firstTruthy([p['name'], p['title']]) ?? 'Project {id}'.trf({'id': p['id']})}'),
                  ],
                ),
              const SizedBox(height: 24),
              CLabel('Category Name'.tr, required: true),
              CInput(
                value: _name,
                skin: skin,
                hint: 'Category Name'.tr,
                onChanged: (v) => setState(() => _name = v),
                onSubmitted: _loading ? null : _submit,
              ),
              const SizedBox(height: 24),
              CLabel('Status'.tr),
              CSelect(
                value: _status,
                skin: skin,
                onChanged: (v) => setState(() => _status = v),
                options: [CSelectOption('Published', 'Published'.tr), CSelectOption('Pending', 'Pending'.tr)],
              ),
              const SizedBox(height: 24),
              CLabel('Category Description'.tr),
              // The web frames a plain <textarea> in a static TinyMCE-look toolbar.
              Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(border: Border.all(color: border), borderRadius: BorderRadius.circular(8)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Container(
                    decoration: BoxDecoration(
                      color: dark ? Tw.gray800 : Tw.gray50,
                      border: Border(bottom: BorderSide(color: border)),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Wrap(spacing: 4, runSpacing: 4, children: [
                          for (final m in const [/*tr*/ 'File', /*tr*/ 'Edit', /*tr*/ 'View', /*tr*/ 'Insert', /*tr*/ 'Format', /*tr*/ 'Tools', /*tr*/ 'Table', /*tr*/ 'Help'])
                            toolButton(m.tr),
                        ]),
                      ),
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(border: Border(top: BorderSide(color: border))),
                        child: Row(children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: dark ? Tw.darkCard : Tw.white,
                              border: Border.all(color: border),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Text('Paragraph'.tr, style: TextStyle(fontSize: 12, color: dark ? Tw.white : Tw.gray900)),
                              const SizedBox(width: 6),
                              Icon(LucideIcons.chevronDown, size: 12, color: dark ? Tw.gray400 : Tw.gray600),
                            ]),
                          ),
                          const SizedBox(width: 8),
                          toolButton('B', weight: FontWeight.w700, size: 16),
                          const SizedBox(width: 8),
                          toolButton('I', style: FontStyle.italic, size: 16),
                          const SizedBox(width: 8),
                          toolButton('≡', size: 16),
                        ]),
                      ),
                    ]),
                  ),
                  CInput(
                    value: _description,
                    skin: FieldSkin.wizard(dark),
                    hint: 'Enter category description...'.tr,
                    grow: true,
                    lines: 11,
                    minHeight: 300,
                    borderless: true,
                    onChanged: (v) => setState(() => _description = v),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(border: Border(top: BorderSide(color: border))),
                    child: Row(children: [
                      Text('{n} WORDS'.trf({'n': words}), style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
                      const Spacer(),
                      Text('POWERED BY TINY'.tr, style: twText(12, color: Tw.gray400)),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 56),
              Row(children: [
                TwButton(
                  onTap: _loading || _name.trim().isEmpty ? null : _submit,
                  disabledOpacity: 1,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                  color: _loading ? Tw.primary400 : Tw.primary600,
                  hoverColor: Tw.primary700,
                  child: Text(
                    _loading ? (_edit ? 'Saving...'.tr : 'Creating...'.tr) : (_edit ? 'Save Changes'.tr : 'Create'.tr),
                    style: twText(16, weight: FontWeight.w600, color: Tw.white),
                  ),
                ),
                const SizedBox(width: 12),
                TwButton(
                  onTap: () => Navigator.of(context).maybePop(),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                  color: Tw.gray500,
                  hoverColor: Tw.gray600,
                  child: Text('Cancel'.tr, style: twText(16, weight: FontWeight.w600, color: Tw.white)),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}
