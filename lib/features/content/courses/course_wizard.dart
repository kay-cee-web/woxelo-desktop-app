import 'dart:async';
import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/popover.dart';
import '../../gallery/image_gallery.dart';
import '../../projects/widgets/react_project_card.dart';
import 'course_steps.dart';
import 'course_widgets.dart';
import 'courses_api.dart';

/// CreateCourseModal.jsx: the four-step create / edit drawer.

enum CourseWizardResult { created, updated }

const courseDraftKey = 'course_draft';

Future<CourseWizardResult?> showCourseWizard(BuildContext context, {Json? editCourse}) =>
    showCourseOverlay<CourseWizardResult>(
      context,
      alignment: Alignment.centerRight,
      builder: (_) => CourseWizard(editCourse: editCourse),
    );

Json defaultCourseForm() => {
  'courseTitle': '',
  'project': '',
  'projectType': '',
  'category': '',
  'difficulty': '',
  'projectStatus': null,
  'language': '',
  'description': '',
  'objectives': '',
  'prerequisites': '',
  'tags': '',
  'thumbnail': null,
  'thumbnailPreview': null,
  'coverImage': null,
  'coverImagePreview': null,
  'duration_hours': '',
  'label': 'featured',
};

String _s(Object? v) => v == null ? '' : jsString(v);

/// The edit-mode mapping of a stored course onto the wizard's three states.
({Json form, List<Json> modules, Json pricing}) courseToWizard(Json raw) {
  List<Json> maps(Object? v) => v is List ? v.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : [];
  return (
    form: {
      'courseTitle': _s(firstTruthy([raw['name'], raw['title']])),
      'project': _s(firstTruthy([raw['project_id'], raw['websitebuilder_id']])),
      'projectType': _s(firstTruthy([raw['platform_type']]) ?? 'web'),
      'category': _s(firstTruthy([raw['category_id'], raw['coursecategory_id']])),
      'difficulty': _s(firstTruthy([raw['difficulty']])),
      'projectStatus': raw['status'] == 'published' || raw['status'] == 1 ? 1 : 0,
      'language': _s(firstTruthy([raw['language']])),
      'description': _s(firstTruthy([raw['description']])),
      'objectives': _s(firstTruthy([raw['objectives']])),
      'prerequisites': _s(firstTruthy([raw['prerequisites']])),
      'tags': _s(firstTruthy([raw['tags']])),
      'thumbnail': null,
      'thumbnailPreview': firstTruthy([raw['thumbnail_url'], raw['thumbnail']]),
      'coverImage': null,
      'coverImagePreview': firstTruthy([raw['cover_image_url'], raw['cover_image']]),
      'duration_hours': _s(firstTruthy([raw['duration_hours']])),
      'label': _s(firstTruthy([raw['label'], raw['productlabel']]) ?? 'featured'),
    },
    modules: [
      for (final m in maps(raw['modules']))
        {
          'title': _s(m['title']),
          'description': _s(firstTruthy([m['description']])),
          'lessons': [
            for (final l in maps(m['lessons']))
              {
                'title': _s(l['title']),
                'type': _s(firstTruthy([l['type']]) ?? 'Video'),
                'description': _s(firstTruthy([l['description']])),
                'duration_minutes': _s(firstTruthy([l['duration_minutes'], l['duration']])),
                'previewAccess': truthy(l['preview_access']) || truthy(l['is_preview']),
                'contentUrl': _linkOf(firstTruthy([l['content_url'], l['url']])),
                'content': _s(firstTruthy([l['content']])),
                'fileName': firstTruthy([l['file_name']]),
              },
          ],
        },
    ],
    pricing: {
      'pricingType': _s(firstTruthy([raw['pricing_type']]) ?? 'free'),
      'price': _s(firstTruthy([raw['price']])),
      'salePrice': _s(firstTruthy([raw['sale_price']])),
      'publicationStatus': _s(firstTruthy([raw['publication_status'], raw['status']]) ?? 'Published'),
      'accessLevel': _s(firstTruthy([raw['access_level']]) ?? 'public'),
      'enableComments': truthy(raw['enable_comments']),
      'provideCertificate': truthy(raw['provide_certificate']),
      'courseFormat': _s(firstTruthy([raw['course_format']]) ?? 'self-paced'),
      'maxStudents': '${raw['max_students']}' == '$noStudentLimit' ? '' : _s(firstTruthy([raw['max_students']])),
      'seoTitle': _s(firstTruthy([raw['seo_title']])),
      'seoDescription': _s(firstTruthy([raw['seo_description']])),
      'urlSlug': _s(firstTruthy([raw['slug'], raw['url_slug']])),
      'socialShareText': _s(firstTruthy([raw['social_share_text']])),
    },
  );
}

/// `stepRequirements` in CreateCourseModal.jsx: the labels still missing.
List<String> missingForStep(int step, Json form, List<Json> modules, Json pricing) {
  bool filled(Object? v) => '${v ?? ''}'.trim().isNotEmpty;
  final reqs = switch (step) {
    1 => [
      ('Course title'.tr, filled(form['courseTitle'])),
      ('Project'.tr, truthy(form['project'])),
      ('Category'.tr, truthy(form['category'])),
      ('Difficulty level'.tr, truthy(form['difficulty'])),
      ('Course language'.tr, truthy(form['language'])),
      ('Course description'.tr, filled(form['description'])),
    ],
    2 => [
      ('At least one module'.tr, modules.isNotEmpty),
      ('A lesson in every module'.tr, modules.isEmpty || modules.every((m) => (m['lessons'] as List? ?? []).isNotEmpty)),
    ],
    3 => [
      ('Pricing type'.tr, truthy(pricing['pricingType'])),
      ('A price above 0'.tr, pricing['pricingType'] != 'paid' || jsNumber(pricing['price']) > 0),
    ],
    _ => <(String, bool)>[],
  };
  return [
    for (final (label, done) in reqs)
      if (!done) label,
  ];
}

class CourseWizard extends ConsumerStatefulWidget {
  const CourseWizard({super.key, this.editCourse});

  final Json? editCourse;

  @override
  ConsumerState<CourseWizard> createState() => _CourseWizardState();
}

class _CourseWizardState extends ConsumerState<CourseWizard> {
  late final bool _edit = widget.editCourse != null;
  int _step = 1;
  List<Json> _categories = [];
  bool _categoriesLoading = true;
  List<Json> _projects = [];
  bool _projectsLoading = true;
  String? _activeAI;
  bool _draftSaved = false;
  bool _hasDraft = false;
  Timer? _autoSave;
  Timer? _savedTimer;
  final _scroll = ScrollController();

  Json _form = defaultCourseForm();
  List<Json> _modules = [];
  Json _pricing = {};

  @override
  void initState() {
    super.initState();
    _load();
    if (_edit) {
      final w = courseToWizard(widget.editCourse!);
      _form = w.form;
      _modules = w.modules;
      _pricing = w.pricing;
    } else {
      try {
        final saved = ref.read(sharedPreferencesProvider).getString(courseDraftKey);
        if (saved != null) {
          final parsed = jsonDecode(saved) as Map;
          _form = parsed['formData'] is Map
              ? Map<String, dynamic>.from(parsed['formData'] as Map)
              : defaultCourseForm();
          _modules = parsed['modules'] is List
              ? (parsed['modules'] as List).whereType<Map>().map((m) => _deepJson(m)).toList()
              : [];
          _pricing = parsed['pricingData'] is Map ? Map<String, dynamic>.from(parsed['pricingData'] as Map) : {};
          _hasDraft = true;
        }
      } catch (_) {
        _form = defaultCourseForm();
      }
    }
  }

  static Json _deepJson(Map m) => {
    for (final e in m.entries)
      '${e.key}': e.value is List
          ? (e.value as List).map((x) => x is Map ? _deepJson(x) : x).toList()
          : (e.value is Map ? _deepJson(e.value as Map) : e.value),
  };

  Future<void> _load() async {
    final api = ref.read(coursesApiProvider);
    unawaited(
      api
          .fetchProjects()
          .then((p) {
            if (mounted) setState(() => _projects = p);
          })
          .catchError((_) {})
          .whenComplete(() {
            if (mounted) setState(() => _projectsLoading = false);
          }),
    );
    try {
      final c = await api.fetchCourseCategories();
      if (mounted) setState(() => _categories = c);
    } catch (_) {
      // console.error in the web; the select just stays empty.
    } finally {
      if (mounted) setState(() => _categoriesLoading = false);
    }
  }

  @override
  void dispose() {
    _autoSave?.cancel();
    _savedTimer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  // ── Auto-save ─────────────────────────────────────────────────────────────

  void _persistDraft() {
    if (_edit) return;
    _autoSave?.cancel();
    _autoSave = Timer(const Duration(milliseconds: 800), () {
      try {
        ref
            .read(sharedPreferencesProvider)
            .setString(courseDraftKey, jsonEncode({'formData': _form, 'modules': _modules, 'pricingData': _pricing}));
        if (!mounted) return;
        setState(() => _draftSaved = true);
        _savedTimer?.cancel();
        _savedTimer = Timer(const Duration(seconds: 2), () {
          if (mounted) setState(() => _draftSaved = false);
        });
      } catch (_) {}
    });
  }

  void _update(Json patch) {
    setState(() => _form = {..._form, ...patch});
    _persistDraft();
  }

  void _removeDraft() {
    try {
      ref.read(sharedPreferencesProvider).remove(courseDraftKey);
    } catch (_) {}
  }

  void _discardDraft() {
    _autoSave?.cancel();
    _removeDraft();
    setState(() {
      _form = defaultCourseForm();
      _modules = [];
      _pricing = {};
      _hasDraft = false;
    });
  }

  void _goTo(int step) {
    setState(() {
      _step = step;
      if (step == 3) {
        // PricingSettingsStep reports its defaults (under the saved values) on mount.
        _pricing = {...pricingDefaults, ..._pricing};
      }
    });
    if (step == 3) _persistDraft();
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _openLibrary(String target) async {
    final image = await showImageGallery(context);
    if (image == null || !mounted) return;
    if (target == 'thumbnail') {
      _update({'thumbnail': image.url, 'thumbnailPreview': image.url});
    } else {
      _update({'coverImage': image.url, 'coverImagePreview': image.url});
    }
  }

  Future<void> _newCategory() async {
    final created = await showCourseOverlay<Json>(context, builder: (_) => const NewCourseCategoryModal());
    if (created == null || created.isEmpty || !mounted) return;
    setState(() => _categories = [..._categories, created]);
    _update({'category': '${created['id']}'});
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final missing = missingForStep(_step, _form, _modules, _pricing);
    final canAdvance = missing.isEmpty;
    final divider = dark ? Tw.darkBorder : Tw.gray200;
    final width = MediaQuery.sizeOf(context).width / 2;

    return Container(
      width: width,
      height: double.infinity,
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard : Tw.white,
        border: Border.all(color: dark ? Tw.gray500 : Tw.gray200, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: divider)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(LucideIcons.graduationCap, size: 32, color: dark ? Tw.white : Tw.gray900),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Text(
                              _edit ? 'Edit Course'.tr : 'Create New Course'.tr,
                              style: twText(
                                30,
                                lineHeight: 36,
                                weight: FontWeight.w700,
                                color: dark ? Tw.white : Tw.gray900,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (!_edit) Padding(padding: const EdgeInsets.only(left: 44, top: 2), child: _draftLine(dark)),
                    ],
                  ),
                ),
                CIconButton(
                  icon: LucideIcons.x,
                  tooltip: 'Close'.tr,
                  size: 24,
                  padding: 0,
                  onTap: () => Navigator.of(context).maybePop(),
                  color: dark ? Tw.gray400 : Tw.gray500,
                  hoverColor: dark ? Tw.gray200 : Tw.gray700,
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              controller: _scroll,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _stepper(dark, divider),
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: switch (_step) {
                      1 => _basicInfo(dark),
                      2 => CourseContentStep(
                        modules: _modules,
                        onChanged: (m) {
                          setState(() => _modules = m);
                          _persistDraft();
                        },
                      ),
                      3 => PricingSettingsStep(
                        data: _pricing,
                        onChanged: (p) {
                          setState(() => _pricing = p);
                          _persistDraft();
                        },
                      ),
                      _ => PreviewPublishStep(
                        form: _form,
                        modules: _modules,
                        pricing: _pricing,
                        editCourse: widget.editCourse,
                        onSaveAsDraft: () => Navigator.of(context).maybePop(),
                        onPublished: () {
                          // handleSubmit: drop the draft, then onCourseCreated.
                          _autoSave?.cancel();
                          _removeDraft();
                          Navigator.of(context).pop(CourseWizardResult.created);
                        },
                        onUpdated: () => Navigator.of(context).pop(CourseWizardResult.updated),
                      ),
                    },
                  ),
                ],
              ),
            ),
          ),
          // Footer
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: dark ? Tw.darkCard : Tw.white,
              border: Border(top: BorderSide(color: divider)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!canAdvance)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Icon(LucideIcons.circleAlert, size: 16, color: dark ? Tw.amber400 : Tw.amber600),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(text: 'Still needed before the next step: '.tr),
                                TextSpan(
                                  text: missing.join(', '),
                                  style: const TextStyle(fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                            style: twText(14, color: dark ? Tw.amber400 : Tw.amber600),
                          ),
                        ),
                      ],
                    ),
                  ),
                Row(
                  children: [
                    _navButton('First'.tr, _step == 1 ? null : () => _goTo(1), dark),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 12,
                        runSpacing: 8,
                        children: [
                          _navButton(
                            'Back To Previous'.tr,
                            _step == 1 ? null : () => _goTo((_step - 1).clamp(1, 4)),
                            dark,
                          ),
                          if (_step < 4)
                            TwButton(
                              tooltip: canAdvance ? null : 'Still needed: {fields}'.trf({'fields': missing.join(', ')}),
                              onTap: canAdvance ? () => _goTo((_step + 1).clamp(1, 4)) : null,
                              disabledOpacity: 1,
                              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                              color: canAdvance ? Tw.gray600 : (dark ? Tw.gray700 : Tw.gray200),
                              hoverColor: Tw.gray700,
                              child: Text(
                                'Next Step'.tr,
                                style: twText(16, weight: FontWeight.w600, color: canAdvance ? Tw.white : Tw.gray400),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _draftLine(bool dark) {
    final muted = dark ? Tw.gray500 : Tw.gray400;
    final style = twText(12, color: muted);
    if (_draftSaved) {
      return Row(
        children: [
          const Icon(LucideIcons.check, size: 12, color: Tc.green500),
          const SizedBox(width: 4),
          Text('Draft saved'.tr, style: twText(12, color: Tc.green500)),
        ],
      );
    }
    if (_hasDraft) {
      return Row(
        children: [
          Icon(LucideIcons.save, size: 12, color: muted),
          const SizedBox(width: 4),
          Text('Draft restored  ·  '.tr, style: style),
          Hoverable(
            onTap: _discardDraft,
            builder: (hover) => Text(
              'Discard'.tr,
              style: twText(12, color: hover ? Tw.red500 : muted, decoration: TextDecoration.underline),
            ),
          ),
        ],
      );
    }
    return Row(
      children: [
        Icon(LucideIcons.save, size: 12, color: muted),
        const SizedBox(width: 4),
        Text('Auto-saves as you type'.tr, style: style),
      ],
    );
  }

  Widget _navButton(String label, VoidCallback? onTap, bool dark) => TwButton(
    onTap: onTap,
    disabledOpacity: 1,
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
    color: dark ? Tw.gray700 : Tw.gray200,
    hoverColor: dark ? Tw.gray600 : Tw.gray300,
    child: Text(
      label,
      style: twText(16, weight: FontWeight.w600, color: onTap == null ? Tw.gray400 : (dark ? Tw.gray300 : Tw.gray700)),
    ),
  );

  Widget _stepper(bool dark, Color divider) {
    const labels = [/*tr*/ 'Basic Info', /*tr*/ 'Course Content', /*tr*/ 'Pricing & Settings', /*tr*/ 'Preview & Publish'];
    final track = dark ? Tw.gray700 : Tw.gray200;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: divider)),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < 4; i++) ...[
                  if (i > 0) const SizedBox(width: 16),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Flexible(
                          flex: 3,
                          child: Column(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: _step == i + 1 ? Tw.primary600 : (_step > i + 1 ? Tc.green500 : track),
                                ),
                                child: Text(
                                  '${i + 1}',
                                  style: twText(
                                    16,
                                    weight: FontWeight.w700,
                                    color: _step >= i + 1 ? Tw.white : (dark ? Tw.gray400 : Tw.gray600),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                labels[i].tr,
                                textAlign: TextAlign.center,
                                style: twText(
                                  14,
                                  weight: FontWeight.w500,
                                  color: _step == i + 1
                                      ? (dark ? Tw.primary400 : Tw.primary600)
                                      : (dark ? Tw.gray400 : Tw.gray600),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (i < 3)
                          Expanded(
                            child: Container(
                              height: 4,
                              margin: const EdgeInsets.fromLTRB(8, 18, 8, 0),
                              color: _step > i + 1 ? Tc.green500 : track,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Container(
              height: 8,
              color: track,
              alignment: Alignment.centerLeft,
              child: AnimatedFractionallySizedBox(
                duration: const Duration(milliseconds: 300),
                widthFactor: _step / 4,
                heightFactor: 1,
                child: const ColoredBox(color: Tc.teal400),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Step 1 ────────────────────────────────────────────────────────────────

  Widget _basicInfo(bool dark) {
    final skin = FieldSkin.wizard(dark);
    String v(String k) => '${_form[k] ?? ''}';
    final h3 = twText(20, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900);
    final loading = twText(14, color: dark ? Tw.gray400 : Tw.gray500);

    Widget aiField(String field, String label, {bool required = false, String? hint}) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: CLabel(label, required: required, gap: 0)),
            _AIButton(
              active: _activeAI == field,
              onTap: () => setState(() => _activeAI = _activeAI == field ? null : field),
            ),
          ],
        ),
        if (_activeAI == field) ...[
          const SizedBox(height: 8),
          AIWritingPanel(
            context: v('courseTitle'),
            field: field,
            onInsert: (text) => _update({field: (v(field).isNotEmpty ? '${v(field)}\n\n' : '') + text}),
            onClose: () => setState(() => _activeAI = null),
          ),
        ],
        const SizedBox(height: 8),
        CInput(
          value: v(field),
          skin: skin,
          hint: hint,
          grow: true,
          lines: 3,
          minHeight: 100,
          onChanged: (t) => _update({field: t}),
        ),
      ],
    );

    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Course Basic Information'.tr, style: h3),
        const SizedBox(height: 24),
        CLabel('Course Title'.tr, required: true),
        CInput(value: v('courseTitle'), skin: skin, onChanged: (t) => _update({'courseTitle': t})),
        const SizedBox(height: 24),
        CLabel('Label'.tr),
        CSelect(
          value: v('label'),
          skin: skin,
          onChanged: (t) => _update({'label': t}),
          options: [
            CSelectOption('featured', 'Featured'.tr),
            CSelectOption('bestsellers', 'Bestsellers'.tr),
            CSelectOption('trending', 'Trending'.tr),
            CSelectOption('new_courses', 'New Courses'.tr),
            CSelectOption('staff_picks', 'Staff Picks'.tr),
            CSelectOption('top_rated', 'Top Rated'.tr),
            CSelectOption('free_courses', 'Free Courses'.tr),
          ],
        ),
        const SizedBox(height: 24),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CLabel('Project'.tr, required: true),
                  if (_projectsLoading)
                    Text('Loading projects...'.tr, style: loading)
                  else
                    CSelect(
                      value: v('project'),
                      skin: skin,
                      onChanged: (id) {
                        final p = _projects.where((p) => '${p['id']}' == id).firstOrNull;
                        _update({
                          'project': id,
                          'projectType': _s(firstTruthy([p?['type']])),
                          'projectStatus': p?['status'],
                        });
                      },
                      options: [
                        CSelectOption('', 'Select Project'.tr),
                        for (final p in _projects)
                          CSelectOption(
                            '${p['id']}',
                            '${firstTruthy([p['name'], p['title']]) ?? 'Project ${p['id']}'}',
                          ),
                      ],
                    ),
                  const SizedBox(height: 8),
                  // The web's "New Project" button has no handler.
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.plus, size: 16, color: dark ? Tw.primary400 : Tw.primary600),
                        const SizedBox(width: 4),
                        Text(
                          'New Project'.tr,
                          style: twText(14, weight: FontWeight.w600, color: dark ? Tw.primary400 : Tw.primary600),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CLabel('Category'.tr, required: true),
                  if (_categoriesLoading)
                    Text('Loading categories...'.tr, style: loading)
                  else
                    Row(
                      children: [
                        Expanded(
                          child: CSelect(
                            value: v('category'),
                            skin: skin,
                            onChanged: (t) => _update({'category': t}),
                            options: [
                              CSelectOption('', 'Select Category'.tr),
                              for (final c in _categories)
                                CSelectOption(
                                  '${firstTruthy([c['id'], c['name']]) ?? ''}',
                                  '${firstTruthy([c['name'], c['title']]) ?? 'Unnamed Category'.tr}',
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        TwButton(
                          tooltip: 'Add new category'.tr,
                          onTap: _newCategory,
                          padding: const EdgeInsets.all(12),
                          border: dark ? Tw.darkBorder : Tw.gray300,
                          hoverColor: dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50,
                          child: Icon(LucideIcons.plus, size: 16, color: dark ? Tw.primary400 : Tw.primary600),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CLabel('Difficulty Level'.tr, required: true),
                  CSelect(
                    value: v('difficulty'),
                    skin: skin,
                    onChanged: (t) => _update({'difficulty': t}),
                    options: [
                      CSelectOption('', 'Select Difficulty'.tr),
                      CSelectOption('beginner', 'Beginner'.tr),
                      CSelectOption('intermediate', 'Intermediate'.tr),
                      CSelectOption('advanced', 'Advanced'.tr),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CLabel('Course Language'.tr, required: true),
                  CSelect(
                    value: v('language'),
                    skin: skin,
                    onChanged: (t) => _update({'language': t}),
                    options: [
                      CSelectOption('', 'Select Language'.tr),
                      CSelectOption('english', 'English'.tr),
                      CSelectOption('spanish', 'Spanish'.tr),
                      CSelectOption('french', 'French'.tr),
                      CSelectOption('chinese', 'Chinese'.tr),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        aiField('description', 'Course Description'.tr, required: true),
        const SizedBox(height: 24),
        aiField(
          'objectives',
          'Learning Objectives'.tr,
          hint: 'Describe what students will be able to do after completing this course'.tr,
        ),
        const SizedBox(height: 24),
        aiField('prerequisites', 'Prerequisites'.tr, hint: 'What should students know before taking this course?'.tr),
        const SizedBox(height: 24),
        CLabel('Tags (SEO Keywords)'.tr),
        CInput(value: v('tags'), skin: skin, onChanged: (t) => _update({'tags': t})),
      ],
    );

    final right = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Course Images'.tr, style: h3),
        const SizedBox(height: 24),
        CLabel('Course Thumbnail'.tr, required: true, note: _edit ? '(leave blank to keep current)'.tr : null),
        _ImageSlot(
          preview: _form['thumbnailPreview'] as String?,
          hint: 'Recommended: 300×200px, max 2MB'.tr,
          onPick: () => _openLibrary('thumbnail'),
          onRemove: () => _update({'thumbnail': null, 'thumbnailPreview': null}),
        ),
        const SizedBox(height: 24),
        CLabel('Course Cover Image'.tr, note: _edit ? '(leave blank to keep current)'.tr : null),
        _ImageSlot(
          preview: _form['coverImagePreview'] as String?,
          hint: 'Recommended: 1200×600px, max 5MB'.tr,
          onPick: () => _openLibrary('cover'),
          onRemove: () => _update({'coverImage': null, 'coverImagePreview': null}),
        ),
        const SizedBox(height: 24),
        CLabel('Estimated (hours)'.tr),
        CInput(
          value: v('duration_hours'),
          skin: skin,
          number: true,
          decimal: true,
          onChanged: (t) => _update({'duration_hours': t}),
        ),
      ],
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 2, child: left),
        const SizedBox(width: 24),
        Expanded(child: right),
      ],
    );
  }
}

/// Thumbnail / cover picker: a dashed "open Image Library" button, or the
/// preview with Change / Remove on hover.
class _ImageSlot extends StatelessWidget {
  const _ImageSlot({required this.preview, required this.hint, required this.onPick, required this.onRemove});

  final String? preview;
  final String hint;
  final VoidCallback onPick;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    if (preview != null && preview!.isNotEmpty) {
      return Hoverable(
        builder: (hover) => Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: dark ? Tw.primary700 : AppColors.primary200, width: 2),
          ),
          child: Stack(
            children: [
              CachedNetworkImage(
                imageUrl: preview!,
                width: double.infinity,
                fit: BoxFit.fitWidth,
                placeholder: (_, _) => const SizedBox(height: 120),
                errorWidget: (_, _, _) => SizedBox(
                  height: 120,
                  child: Center(child: Icon(LucideIcons.imageOff, color: dark ? Tw.gray600 : Tw.gray300)),
                ),
              ),
              Positioned.fill(
                child: AnimatedOpacity(
                  opacity: hover || kTouchUi ? 1 : 0,
                  duration: const Duration(milliseconds: 150),
                  child: Container(
                    color: const Color(0x66000000),
                    alignment: Alignment.center,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        TwButton(
                          onTap: hover ? onPick : null,
                          disabledOpacity: 1,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          color: Tw.white.withValues(alpha: .9),
                          hoverColor: Tw.white,
                          shadow: Tw.shadow,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(LucideIcons.pencil, size: 14, color: Tw.gray800),
                              const SizedBox(width: 6),
                              Text(
                                'Change'.tr,
                                style: twText(12, weight: FontWeight.w600, color: Tw.gray800),
                              ),
                            ],
                          ),
                        ),
                        TwButton(
                          onTap: hover ? onRemove : null,
                          disabledOpacity: 1,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          color: Tw.red500.withValues(alpha: .9),
                          hoverColor: Tw.red600,
                          shadow: Tw.shadow,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(LucideIcons.x, size: 14, color: Tw.white),
                              const SizedBox(width: 6),
                              Text(
                                'Remove'.tr,
                                style: twText(12, weight: FontWeight.w600, color: Tw.white),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Hoverable(
      onTap: onPick,
      builder: (hover) => DashedBox(
        color: dark ? Tw.primary700 : Tw.primary300,
        radius: 8,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: double.infinity,
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(
            color: dark ? Tw.primary900.withValues(alpha: hover ? .2 : .1) : (hover ? Tw.primary50 : Tw.gray50),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            children: [
              Icon(LucideIcons.image, size: 40, color: dark ? Tw.primary400 : Tw.primary600),
              const SizedBox(height: 8),
              Text(
                'Click to open Image Library'.tr,
                textAlign: TextAlign.center,
                style: twText(14, weight: FontWeight.w600, color: dark ? Tw.primary400 : Tw.primary600),
              ),
              const SizedBox(height: 8),
              Text(
                hint,
                textAlign: TextAlign.center,
                style: twText(12, color: dark ? Tw.gray400 : Tw.gray500),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── AI Write ─────────────────────────────────────────────────────────────────

class _AIButton extends StatelessWidget {
  const _AIButton({required this.active, required this.onTap});

  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final fg = active ? Tw.white : (dark ? Tc.violet400 : Tc.violet600);
    return TwButton(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      color: active ? Tc.violet600 : null,
      border: active ? Tc.violet600 : (dark ? Tc.violet700 : Tc.violet300),
      hoverColor: active ? Tc.violet600 : (dark ? Tc.violet950.withValues(alpha: .3) : Tc.violet50),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.sparkles, size: 14, color: fg),
          const SizedBox(width: 6),
          Text(
            'AI Write'.tr,
            style: twText(12, weight: FontWeight.w600, color: fg),
          ),
        ],
      ),
    );
  }
}

const _aiTypeLabels = {
  'description': 'course Description',
  'objectives': 'course Learning Objectives',
  'prerequisites': 'course Prerequisites',
};

const _aiPlaceholders = {
  'description': /*tr*/ 'e.g. "Write a compelling course description"',
  'objectives': /*tr*/ 'e.g. "List clear learning objectives as bullet points"',
  'prerequisites': /*tr*/ 'e.g. "Describe what prior knowledge students need"',
};

/// AIWritingPanel in CreateCourseModal.jsx.
class AIWritingPanel extends ConsumerStatefulWidget {
  const AIWritingPanel({
    super.key,
    required this.context,
    required this.field,
    required this.onInsert,
    required this.onClose,
  });

  /// The course title, appended to the prompt.
  final String context;
  final String field;
  final ValueChanged<String> onInsert;
  final VoidCallback onClose;

  @override
  ConsumerState<AIWritingPanel> createState() => _AIWritingPanelState();
}

class _AIWritingPanelState extends ConsumerState<AIWritingPanel> {
  String _prompt = '';
  String _result = '';
  bool _loading = false;
  String? _error;

  Future<void> _run() async {
    if (_prompt.trim().isEmpty || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
      _result = '';
    });
    try {
      final text = await ref
          .read(coursesApiProvider)
          .generateContent(
            prompt: widget.context.isNotEmpty ? '$_prompt || The course is titled: "${widget.context}"' : _prompt,
            type: _aiTypeLabels[widget.field] ?? widget.field,
          );
      if (mounted) setState(() => _result = text);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Failed to generate content. Please try again.'.tr);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final canRun = !_loading && _prompt.trim().isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: dark ? Tc.violet950.withValues(alpha: .4) : Tc.violet50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? Tc.violet800 : Tc.violet200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(LucideIcons.sparkles, size: 16, color: dark ? Tc.violet300 : Tc.violet700),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'AI Writing Assistant'.tr,
                  style: twText(14, weight: FontWeight.w600, color: dark ? Tc.violet300 : Tc.violet700),
                ),
              ),
              CIconButton(
                icon: LucideIcons.x,
                tooltip: 'Close AI assistant'.tr,
                padding: 0,
                onTap: widget.onClose,
                color: Tw.gray400,
                hoverColor: dark ? Tw.gray200 : Tw.gray600,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: CInput(
                  value: _prompt,
                  autofocus: true,
                  skin: FieldSkin(
                    fill: dark ? Tw.darkBg : Tw.white,
                    border: dark ? Tc.violet700 : Tc.violet300,
                    text: dark ? Tw.white : Tw.gray900,
                    fontSize: 14,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ring: Tc.violet400,
                  ),
                  hint: _aiPlaceholders[widget.field]?.tr ?? 'Describe what you want to write…'.tr,
                  onChanged: (t) => setState(() => _prompt = t),
                  onSubmitted: _run,
                ),
              ),
              const SizedBox(width: 8),
              TwButton(
                onTap: canRun ? _run : null,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                color: Tc.violet600,
                hoverColor: Tc.violet700,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _loading
                        ? const SpinIcon(size: 14, color: Tw.white)
                        : const Icon(LucideIcons.sparkles, size: 14, color: Tw.white),
                    const SizedBox(width: 6),
                    Text(
                      _loading ? 'Writing…'.tr : 'Generate'.tr,
                      style: twText(14, weight: FontWeight.w600, color: Tw.white),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_error != null) ...[const SizedBox(height: 12), Text(_error!, style: twText(12, color: Tw.red500))],
          if (_result.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              constraints: const BoxConstraints(maxHeight: 192),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: dark ? Tw.darkBg : Tw.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: dark ? Tc.violet700 : Tc.violet200),
              ),
              child: SingleChildScrollView(
                child: SelectableText(_result, style: twText(14, color: dark ? Tw.gray200 : Tw.gray800)),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                TwButton(
                  onTap: () {
                    widget.onInsert(_result);
                    widget.onClose();
                  },
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  color: Tc.violet600,
                  hoverColor: Tc.violet700,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(LucideIcons.check, size: 14, color: Tw.white),
                      const SizedBox(width: 6),
                      Text(
                        'Use this'.tr,
                        style: twText(12, weight: FontWeight.w600, color: Tw.white),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                TwButton(
                  onTap: () {
                    widget.onInsert(_result);
                    setState(() {
                      _result = '';
                      _prompt = '';
                    });
                  },
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  color: dark ? Tw.darkBorder : Tw.gray100,
                  hoverColor: Tw.gray200,
                  child: Text(
                    'Use & keep editing'.tr,
                    style: twText(12, weight: FontWeight.w600, color: dark ? Tw.gray200 : Tw.gray700),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ── The wizard's "New Category" modal ────────────────────────────────────────

/// CreateCourseCategoryModal inside CreateCourseModal.jsx: name + searchable
/// project picker. Pops the created category.
class NewCourseCategoryModal extends ConsumerStatefulWidget {
  const NewCourseCategoryModal({super.key});

  @override
  ConsumerState<NewCourseCategoryModal> createState() => _NewCourseCategoryModalState();
}

class _NewCourseCategoryModalState extends ConsumerState<NewCourseCategoryModal> {
  String _name = '';
  String _projectId = '';
  List<Json> _projects = [];
  bool _projectsLoading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    ref
        .read(coursesApiProvider)
        .fetchProjects()
        .then((p) {
          if (mounted) setState(() => _projects = p);
        })
        .catchError((_) {
          if (mounted) setState(() => _projects = []);
        })
        .whenComplete(() {
          if (mounted) setState(() => _projectsLoading = false);
        });
  }

  Future<void> _save() async {
    if (_name.trim().isEmpty) {
      setState(() => _error = 'Category name is required.'.tr);
      return;
    }
    if (_projectId.isEmpty) {
      setState(() => _error = 'Please select a project.'.tr);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final created = await ref.read(coursesApiProvider).createCourseCategory({
        'name': _name.trim(),
        'project_id': _projectId,
        'description': _name.trim(),
      });
      // handleCategoryCreated closes this modal at once.
      if (mounted) Navigator.of(context).pop(created);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message.isEmpty ? 'Failed to create category.'.tr : e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Failed to create category.'.tr);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final divider = dark ? Tw.darkBorder : Tw.gray200;
    final labelColor = dark ? Tw.gray300 : Tw.gray700;
    final canSave = !_saving && _name.trim().isNotEmpty && _projectId.isNotEmpty;
    return Container(
      width: 448,
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: Tw.shadow2xl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: divider)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'New Category'.tr,
                    style: twText(16, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900),
                  ),
                ),
                CIconButton(
                  icon: LucideIcons.x,
                  tooltip: 'Close'.tr,
                  onTap: () => Navigator.of(context).maybePop(),
                  color: Tw.gray400,
                  hoverColor: Tw.gray600,
                  hoverBg: dark ? Tw.darkBorder : Tw.gray100,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_error != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: dark ? Tw.red900.withValues(alpha: .2) : Tw.red50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(_error!, style: twText(14, color: dark ? Tw.red400 : Tw.red600)),
                  ),
                CLabel('Category Name'.tr, required: true, color: labelColor, gap: 6),
                CInput(
                  value: _name,
                  autofocus: true,
                  skin: FieldSkin.compact(dark),
                  hint: 'e.g. Web Development, Design…'.tr,
                  onChanged: (t) => setState(() => _name = t),
                  onSubmitted: _save,
                ),
                const SizedBox(height: 16),
                CLabel('Project'.tr, required: true, color: labelColor, gap: 6),
                _ProjectDropdown(
                  projects: _projects,
                  value: _projectId,
                  loading: _projectsLoading,
                  onChanged: (id) => setState(() => _projectId = id),
                ),
                const SizedBox(height: 4),
                Text(
                  'Courses in this category will be linked to the selected project.'.tr,
                  style: twText(12, color: dark ? Tw.gray500 : Tw.gray400),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: divider)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TwButton(
                  onTap: () => Navigator.of(context).maybePop(),
                  radius: 12,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  color: dark ? Tw.darkBorder : Tw.gray100,
                  hoverColor: dark ? Tw.darkBorder.withValues(alpha: .7) : Tw.gray200,
                  child: Text(
                    'Cancel'.tr,
                    style: twText(14, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray600),
                  ),
                ),
                const SizedBox(width: 12),
                TwButton(
                  onTap: canSave ? _save : null,
                  radius: 12,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  color: Tw.primary600,
                  hoverColor: Tw.primary700,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _saving
                          ? const SpinIcon(size: 14, color: Tw.white)
                          : const Icon(LucideIcons.check, size: 14, color: Tw.white),
                      const SizedBox(width: 8),
                      Text(
                        _saving ? 'Creating…'.tr : 'Create Category'.tr,
                        style: twText(14, weight: FontWeight.w600, color: Tw.white),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// ProjectDropdown: a searchable select.
class _ProjectDropdown extends StatefulWidget {
  const _ProjectDropdown({required this.projects, required this.value, required this.loading, required this.onChanged});

  final List<Json> projects;
  final String value;
  final bool loading;
  final ValueChanged<String> onChanged;

  @override
  State<_ProjectDropdown> createState() => _ProjectDropdownState();
}

class _ProjectDropdownState extends State<_ProjectDropdown> {
  String _search = '';
  double _width = 400;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final selected = widget.projects.where((p) => '${p['id']}' == widget.value).firstOrNull;
    return Popover(
      offset: const Offset(0, 4),
      onOpenChanged: (open) {
        if (!open) setState(() => _search = '');
      },
      anchor: (context, toggle, open) => LayoutBuilder(
        builder: (context, box) {
          if (box.maxWidth.isFinite) _width = box.maxWidth;
          return Hoverable(
            onTap: toggle,
            builder: (_) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: dark ? Tw.darkBg : Tw.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: dark ? Tw.darkBorder : Tw.gray300),
                boxShadow: open ? const [BoxShadow(color: AppColors.primary500, spreadRadius: 2)] : null,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.loading
                          ? 'Loading projects…'.tr
                          : (selected != null ? '${selected['name'] ?? ''}' : 'Select a project'.tr),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: twText(
                        14,
                        color: selected != null && !widget.loading ? (dark ? Tw.white : Tw.gray900) : Tw.gray400,
                      ),
                    ),
                  ),
                  AnimatedRotation(
                    turns: open ? .5 : 0,
                    duration: const Duration(milliseconds: 150),
                    child: const Icon(LucideIcons.chevronDown, size: 16, color: Tw.gray400),
                  ),
                ],
              ),
            ),
          );
        },
      ),
      panel: (context, close) => StatefulBuilder(
        builder: (context, setPanel) {
          final filtered = widget.projects
              .where((p) => '${p['name'] ?? ''}'.toLowerCase().contains(_search.toLowerCase()))
              .toList();
          return PopoverCard(
            width: _width,
            radius: 12,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: dark ? Tw.darkBorder : Tw.gray100)),
                  ),
                  child: Row(
                    children: [
                      const Icon(LucideIcons.search, size: 14, color: Tw.gray400),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          autofocus: true,
                          onChanged: (t) => setPanel(() => _search = t),
                          style: twText(14, color: dark ? Tw.white : Tw.gray900),
                          decoration: InputDecoration(
                            isCollapsed: true, contentPadding: EdgeInsets.zero,
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            hintText: 'Search projects…'.tr,
                            hintStyle: twText(14, color: Tw.gray400),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 192),
                  child: filtered.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          child: Text(
                            'No projects found'.tr,
                            textAlign: TextAlign.center,
                            style: twText(14, color: Tw.gray400),
                          ),
                        )
                      : ListView(
                          shrinkWrap: true,
                          padding: EdgeInsets.zero,
                          children: [
                            for (final p in filtered)
                              Builder(
                                builder: (context) {
                                  final active = '${p['id']}' == widget.value;
                                  return TwButton(
                                    onTap: () {
                                      widget.onChanged('${p['id']}');
                                      close();
                                    },
                                    radius: 0,
                                    color: active ? (dark ? Tw.primary900.withValues(alpha: .3) : Tw.primary50) : null,
                                    hoverColor: dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50,
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '${p['name'] ?? ''}',
                                            style: twText(
                                              14,
                                              weight: active ? FontWeight.w600 : null,
                                              color: active
                                                  ? (dark ? Tw.primary300 : Tw.primary700)
                                                  : (dark ? Tw.gray200 : Tw.gray800),
                                            ),
                                          ),
                                        ),
                                        if (active)
                                          Icon(
                                            LucideIcons.check,
                                            size: 14,
                                            color: dark ? Tw.primary300 : Tw.primary700,
                                          ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// A lesson's link, without the stand-in for "none" ([noLessonUrl]).
String _linkOf(Object? value) => '${value ?? ''}' == noLessonUrl ? '' : _s(value);
