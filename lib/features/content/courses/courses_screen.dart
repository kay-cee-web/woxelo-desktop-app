import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../projects/widgets/react_project_card.dart';
import '../../shell/page_frame.dart';
import '../../../core/i18n/i18n.dart';
import '../widgets/content_collection.dart';
import 'course_widgets.dart';
import 'course_wizard.dart';
import 'courses_api.dart';

/// course-management/page.jsx: header, four stat cards and the course
/// collection, with the create/edit wizard and the delete confirmation.

String normalizeCourseStatus(Object? status) {
  if (!truthy(status)) return 'Pending';
  final s = '$status'.toLowerCase();
  return s == 'published' || s == 'publish' ? 'Published' : 'Pending';
}

/// The page's `normalized` course row.
class CourseRow {
  CourseRow(this.raw)
      : id = raw['id'],
        name = '${firstTruthy([raw['name'], raw['title']]) ?? 'Untitled'.tr}',
        difficulty = '${firstTruthy([raw['difficulty']]) ?? '—'}',
        language = '${firstTruthy([raw['language']]) ?? '—'}',
        pricingType = '${firstTruthy([raw['pricing_type']]) ?? 'free'}',
        price = firstTruthy([raw['price']]) ?? 0,
        status = normalizeCourseStatus(firstTruthy([raw['publish_status'], raw['status']])),
        createdAt = raw['created_at'];

  final Json raw;
  final Object? id;
  final String name;
  final String difficulty;
  final String language;
  final String pricingType;
  final Object price;
  final String status;
  final Object? createdAt;
}

const _difficultyTone = {'beginner': ChipTone.success, 'intermediate': ChipTone.warning, 'advanced': ChipTone.danger};

/// `collectionItems` in page.jsx.
ContentItem courseItem(CourseRow course, {required VoidCallback onEdit, required VoidCallback onDelete, bool busy = false}) {
  final raw = course.raw;
  final modules = raw['modules'] is List ? (raw['modules'] as List).whereType<Map>().toList() : const <Map>[];
  final lessonCount = modules.fold<int>(0, (acc, m) => acc + (m['lessons'] is List ? (m['lessons'] as List).length : 0));
  final description = raw['description'];
  final image = firstTruthy([raw['cover_image_url'], raw['cover_image'], raw['thumbnail_url'], raw['thumbnail']]);
  return ContentItem(
    id: course.id ?? course.name,
    raw: course,
    title: course.name,
    excerpt: truthy(description) ? '$description' : null,
    image: image == null ? '' : '$image',
    placeholderIcon: LucideIcons.graduationCap,
    status: course.status,
    badges: truthy(raw['label']) ? [ContentChip('${raw['label']}'.replaceAll('_', ' '), ChipTone.purple)] : const [],
    chips: [
      if (course.difficulty != '—')
        ContentChip(course.difficulty, _difficultyTone[course.difficulty.toLowerCase()] ?? ChipTone.neutral),
      if (course.language != '—') ContentChip(course.language),
    ],
    meta: [
      if (modules.isNotEmpty)
        ContentMeta(
          '${modules.length == 1 ? '1 module'.tr : '{n} modules'.trf({'n': modules.length})} · '
              '${lessonCount == 1 ? '1 lesson'.tr : '{n} lessons'.trf({'n': lessonCount})}',
          LucideIcons.layers,
        ),
      if (truthy(raw['course_format'])) ContentMeta('${raw['course_format']}'.replaceAll('_', ' '), LucideIcons.clock),
    ],
    price: ContentPrice(course.pricingType == 'free' ? 'Free'.tr : '\$${jsString(truthy(course.price) ? course.price : 0)}'),
    date: formatWebDate(course.createdAt) ?? '',
    actions: [
      ContentAction(label: 'Edit course'.tr, icon: LucideIcons.pencil, onTap: onEdit),
      ContentAction(label: 'Delete course'.tr, icon: LucideIcons.trash2, danger: true, busy: busy, onTap: onDelete),
    ],
  );
}

class CoursesScreen extends ConsumerStatefulWidget {
  const CoursesScreen({super.key});

  @override
  ConsumerState<CoursesScreen> createState() => _CoursesScreenState();
}

class _CoursesScreenState extends ConsumerState<CoursesScreen> {
  String _status = 'All';
  String _pricing = 'All';
  Object? _deletingId;

  Future<void> _openWizard([CourseRow? edit]) async {
    final result = await showCourseWizard(context, editCourse: edit?.raw);
    if (!mounted || result == null) return;
    // handleCourseCreated / handleCourseUpdated.
    showToast(context, result == CourseWizardResult.created ? 'Course created successfully!'.tr : 'Course updated successfully!'.tr);
    ref.read(coursesProvider.notifier).reload();
  }

  Future<void> _delete(CourseRow course) async {
    await showConfirmDialog(
      context,
      title: 'Delete course'.tr,
      message:
          'This will permanently delete {name}, along with its modules and lessons. This action cannot be undone.'
              .trf({'name': course.name}),
      confirmLabel: 'Delete course'.tr,
      onConfirm: () async {
        setState(() => _deletingId = course.id);
        try {
          await ref.read(coursesApiProvider).deleteCourse(course.id!);
          if (!mounted) return;
          showToast(context, 'Course deleted successfully!'.tr);
          ref.read(coursesProvider.notifier).remove(course.id);
        } on ApiException catch (e) {
          if (mounted) showToast(context, e.message.isEmpty ? 'Failed to delete course'.tr : e.message, error: true);
        } catch (e) {
          if (mounted) showToast(context, 'Something went wrong'.tr, error: true);
        } finally {
          if (mounted) setState(() => _deletingId = null);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(coursesProvider, (prev, next) {
      if (next is AsyncError && !next.isLoading) {
        final e = next.error;
        showToast(context, e is ApiException ? e.message : 'Failed to load courses'.tr, error: true);
      }
    });
    final state = ref.watch(coursesProvider);
    final courses = (state.hasError ? const <Json>[] : (state.value ?? const <Json>[])).map(CourseRow.new).toList();
    final published = courses.where((c) => c.status == 'Published').length;
    final pending = courses.where((c) => c.status == 'Pending').length;

    final filtered = courses.where((c) {
      final statusMatch = _status == 'All' || c.status == _status;
      final pricingMatch = _pricing == 'All' || (_pricing == 'Free' ? c.pricingType == 'free' : c.pricingType != 'free');
      return statusMatch && pricingMatch;
    });

    return PageFrame(children: [
      CourseHeader(
        crumbs: [Crumb('Course Management'.tr)],
        title: 'Course Management'.tr,
        subtitle: 'Centralized tools to create, manage, and optimize your courses.'.tr,
        secondary: HeaderButton(
          label: 'Course Categories'.tr,
          icon: LucideIcons.list,
          onTap: () => context.go('/course-category'),
        ),
        primary: HeaderButton(label: 'Create Course'.tr, icon: LucideIcons.squarePen, onTap: () => _openWizard()),
      ),
      StatCards(cards: [
        StatCardData(
          title: 'Courses'.tr,
          value: '${courses.length}',
          icon: Icons.school,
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
          title: 'Enrollments'.tr,
          value: '0',
          icon: Icons.person,
          bg: Tc.cyan100,
          darkBg: Tc.cyan900.withValues(alpha: .3),
          fg: Tc.cyan600,
          darkFg: Tc.cyan400,
        ),
      ]),
      const SizedBox(height: 24),
      ContentCollection(
        items: [
          for (final c in filtered)
            courseItem(c, onEdit: () => _openWizard(c), onDelete: () => _delete(c), busy: _deletingId == c.id),
        ],
        loading: state.isLoading,
        filters: [
          ContentFilter(
            key: 'status',
            value: _status,
            onChanged: (v) => setState(() => _status = v),
            options: [
              FilterOption(label: 'All'.tr, value: 'All', count: courses.length),
              FilterOption(label: 'Published'.tr, value: 'Published', count: published),
              FilterOption(label: 'Pending'.tr, value: 'Pending', count: pending),
            ],
          ),
          ContentFilter(
            key: 'pricing',
            value: _pricing,
            onChanged: (v) => setState(() => _pricing = v),
            options: [
              FilterOption(label: 'Any price'.tr, value: 'All'),
              FilterOption(label: 'Free'.tr, value: 'Free'),
              FilterOption(label: 'Paid'.tr, value: 'Paid'),
            ],
          ),
        ],
        onClearFilters: () => setState(() {
          _status = 'All';
          _pricing = 'All';
        }),
        onOpen: (item) => _openWizard(item.raw as CourseRow),
        searchPlaceholder: 'Search courses by name or description…'.tr,
        perPage: 8,
        emptyState: EmptyState(
          icon: LucideIcons.graduationCap,
          title: 'No courses yet'.tr,
          description:
              'Build your first course — add modules and lessons, set your pricing, and publish it to your site.'.tr,
          action: EmptyAction(label: 'Create Course'.tr, icon: LucideIcons.squarePen, onTap: () => _openWizard()),
        ),
      ),
    ]);
  }
}
