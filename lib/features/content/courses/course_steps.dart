import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart';
import '../../projects/widgets/react_project_card.dart';
import '../../../core/i18n/i18n.dart';
import 'course_widgets.dart';
import 'courses_api.dart';

// ── steps/CourseContentStep.jsx ──────────────────────────────────────────────

const _lessonTypes = [/*tr*/ 'Video', /*tr*/ 'Audio', 'PDF', /*tr*/ 'Text', /*tr*/ 'Quiz'];
const _mediaTypes = {'Video', 'Audio', 'PDF'};

const _typeIcons = {
  'Video': LucideIcons.video,
  'Audio': LucideIcons.music,
  'PDF': LucideIcons.fileText,
  'Text': LucideIcons.fileText,
  'Quiz': LucideIcons.circleQuestionMark,
};

const _typeColors = {
  'Video': (Tc.orange100, Tc.orange600),
  'Audio': (Tc.blue100, Tc.blue600),
  'PDF': (Tc.red100, Tw.red600),
  'Text': (Tc.green100, Tc.green600),
  'Quiz': (Tc.purple100, Tc.purple600),
};

List<Json> _lessonsOf(Json m) =>
    m['lessons'] is List ? (m['lessons'] as List).whereType<Map>().map((l) => Map<String, dynamic>.from(l)).toList() : [];

class CourseContentStep extends StatelessWidget {
  const CourseContentStep({super.key, required this.modules, required this.onChanged});

  final List<Json> modules;
  final ValueChanged<List<Json>> onChanged;

  Future<void> _module(BuildContext context, [int? index]) async {
    final data = await showCourseOverlay<Json>(
      context,
      alignment: Alignment.centerRight,
      margin: const EdgeInsets.symmetric(horizontal: 16),
      builder: (_) => AddModuleModal(editData: index == null ? null : modules[index]),
    );
    if (data == null) return;
    if (index != null) {
      onChanged([for (final (i, m) in modules.indexed) i == index ? {...m, ...data} : m]);
    } else {
      onChanged([...modules, {...data, 'lessons': <Json>[]}]);
    }
  }

  Future<void> _lesson(BuildContext context, int moduleIndex, [int? lessonIndex]) async {
    final lessons = _lessonsOf(modules[moduleIndex]);
    final data = await showCourseOverlay<Json>(
      context,
      alignment: Alignment.centerRight,
      margin: const EdgeInsets.symmetric(horizontal: 16),
      builder: (_) => AddLessonModal(editData: lessonIndex == null ? null : lessons[lessonIndex]),
    );
    if (data == null) return;
    onChanged([
      for (final (mi, m) in modules.indexed)
        if (mi != moduleIndex)
          m
        else
          {
            ...m,
            'lessons': lessonIndex == null
                ? [...lessons, data]
                : [for (final (li, l) in lessons.indexed) li == lessonIndex ? {...l, ...data} : l],
          },
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final lessonTotal = modules.fold<int>(0, (a, m) => a + _lessonsOf(m).length);
    final clickParts = 'Click {button} to get started'.tr.split('{button}');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Course Content Structure'.tr,
                style: twText(20, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
            const SizedBox(height: 2),
            Text(
              '${modules.length == 1 ? '1 module'.tr : '{n} modules'.trf({'n': modules.length})} · '
              '${lessonTotal == 1 ? '1 lesson'.tr : '{n} lessons'.trf({'n': lessonTotal})}',
              style: twText(14, color: dark ? Tw.gray400 : Tw.gray500),
            ),
          ]),
        ),
        TwButton(
          onTap: () => _module(context),
          radius: 6,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          color: Tw.primary600,
          hoverColor: Tw.primary700,
          shadow: Tw.shadowSm,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(LucideIcons.plus, size: 16, color: Tw.white),
            const SizedBox(width: 8),
            Text('Add Module'.tr, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
          ]),
        ),
      ]),
      const SizedBox(height: 24),
      if (modules.isEmpty)
        DashedBox(
          color: dark ? Tw.darkBorder : Tw.gray200,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 80),
            child: Column(children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(LucideIcons.video, size: 28, color: Tw.primary400),
              ),
              const SizedBox(height: 16),
              Text('No modules yet'.tr, style: twText(16, weight: FontWeight.w500, color: dark ? Tw.gray400 : Tw.gray500)),
              const SizedBox(height: 4),
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: clickParts.first),
                  TextSpan(text: 'Add Module'.tr, style: const TextStyle(fontWeight: FontWeight.w600, color: Tw.primary500)),
                  TextSpan(text: clickParts.length > 1 ? clickParts[1] : ''),
                ]),
                style: twText(14, color: dark ? Tw.gray500 : Tw.gray400),
              ),
            ]),
          ),
        )
      else
        for (final (mi, module) in modules.indexed) ...[
          if (mi > 0) const SizedBox(height: 16),
          _ModuleCard(
            index: mi,
            module: module,
            onAddLesson: () => _lesson(context, mi),
            onEdit: () => _module(context, mi),
            onDelete: () => onChanged([for (final (i, m) in modules.indexed) if (i != mi) m]),
            onEditLesson: (li) => _lesson(context, mi, li),
            onDeleteLesson: (li) => onChanged([
              for (final (i, m) in modules.indexed)
                if (i != mi) m else {...m, 'lessons': [for (final (j, l) in _lessonsOf(m).indexed) if (j != li) l]},
            ]),
          ),
        ],
    ]);
  }
}

class _ModuleCard extends StatelessWidget {
  const _ModuleCard({
    required this.index,
    required this.module,
    required this.onAddLesson,
    required this.onEdit,
    required this.onDelete,
    required this.onEditLesson,
    required this.onDeleteLesson,
  });

  final int index;
  final Json module;
  final VoidCallback onAddLesson;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ValueChanged<int> onEditLesson;
  final ValueChanged<int> onDeleteLesson;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final lessons = _lessonsOf(module);
    final description = '${module['description'] ?? ''}';
    final soft = dark ? Tw.darkBorder : Tw.gray100;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
        boxShadow: Tw.shadowSm,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: BoxDecoration(
            color: dark ? Tw.darkBg : Tw.gray50,
            border: Border(bottom: BorderSide(color: soft)),
          ),
          child: Row(children: [
            const MouseRegion(
              cursor: SystemMouseCursors.grab,
              child: Icon(LucideIcons.gripVertical, size: 20, color: Tw.gray300),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Module {n}: {title}'.trf({'n': index + 1, 'title': module['title'] ?? ''}),
                    style: twText(16, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
                ],
              ]),
            ),
            const SizedBox(width: 12),
            TwButton(
              onTap: onAddLesson,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              border: dark ? Tw.primary400 : Tw.primary300,
              hoverColor: dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(LucideIcons.plus, size: 14, color: dark ? Tw.primary500 : Tw.primary700),
                const SizedBox(width: 6),
                Text('Add Lesson'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.primary500 : Tw.primary700)),
              ]),
            ),
            const SizedBox(width: 8),
            CIconButton(
              icon: LucideIcons.pencil,
              tooltip: 'Edit module'.tr,
              onTap: onEdit,
              color: Tw.gray400,
              hoverColor: dark ? Tw.gray200 : Tw.gray600,
              hoverBg: dark ? Tw.gray700 : Tw.gray200,
            ),
            const SizedBox(width: 8),
            CIconButton(
              icon: LucideIcons.trash2,
              tooltip: 'Delete module'.tr,
              onTap: onDelete,
              color: Tw.red400,
              hoverColor: Tw.red600,
              hoverBg: dark ? Tw.red900.withValues(alpha: .2) : Tw.red50,
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: lessons.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(20),
                  child: Row(children: [
                    Opacity(opacity: .4, child: Icon(LucideIcons.video, size: 20, color: dark ? Tw.gray500 : Tw.gray400)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text('No lessons added yet. Click "Add Lesson" to get started.'.tr,
                          style: twText(14, color: dark ? Tw.gray500 : Tw.gray400)),
                    ),
                  ]),
                )
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final (li, lesson) in lessons.indexed) ...[
                    if (li > 0) Divider(height: 1, thickness: 1, color: soft),
                    _LessonRow(lesson: lesson, onEdit: () => onEditLesson(li), onDelete: () => onDeleteLesson(li)),
                  ],
                ]),
        ),
      ]),
    );
  }
}

class _LessonRow extends StatelessWidget {
  const _LessonRow({required this.lesson, required this.onEdit, required this.onDelete});

  final Json lesson;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final type = '${lesson['type'] ?? 'Video'}';
    final (bg, fg) = _typeColors[type] ?? _typeColors['Video']!;
    final description = '${lesson['description'] ?? ''}';
    final duration = lesson['duration_minutes'];
    final fileName = lesson['fileName'];
    final small = twText(12, color: Tw.gray400);
    const dot = Text('·', style: TextStyle(fontSize: 12, color: Tw.gray300));
    return Hoverable(
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        color: hover ? (dark ? Tw.darkBg : Tw.gray50) : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Row(children: [
          MouseRegion(
            cursor: SystemMouseCursors.grab,
            child: Icon(LucideIcons.gripVertical, size: 16, color: hover ? Tw.gray300 : Tw.gray200),
          ),
          const SizedBox(width: 16),
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
            child: Icon(_typeIcons[type] ?? LucideIcons.video, size: 16, color: fg),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${lesson['title'] ?? ''}',
                  style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
              if (description.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(description, maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
              ],
              const SizedBox(height: 4),
              Wrap(spacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(truthy(duration) ? '{n} min'.trf({'n': jsString(duration)}) : 'N/A min'.tr, style: small),
                dot,
                Text(type.tr, style: small),
                if (truthy(lesson['previewAccess'])) ...[
                  dot,
                  Text('Free Preview'.tr, style: twText(12, weight: FontWeight.w500, color: Tc.green500)),
                ],
                if (truthy(fileName)) ...[
                  dot,
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 120),
                    child: Text('$fileName',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: twText(12, color: Tw.primary500)),
                  ),
                ],
              ]),
            ]),
          ),
          AnimatedOpacity(
            opacity: hover || kTouchUi ? 1 : 0,
            duration: const Duration(milliseconds: 150),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              CIconButton(
                icon: LucideIcons.pencil,
                tooltip: 'Edit lesson'.tr,
                onTap: onEdit,
                color: Tw.gray400,
                hoverColor: dark ? Tw.gray200 : Tw.gray700,
                hoverBg: dark ? Tw.gray700 : Tw.gray200,
              ),
              const SizedBox(width: 4),
              CIconButton(
                icon: LucideIcons.trash2,
                tooltip: 'Delete lesson'.tr,
                onTap: onDelete,
                color: Tw.red400,
                hoverColor: Tw.red600,
                hoverBg: dark ? Tw.red900.withValues(alpha: .2) : Tw.red50,
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Shared header row of the module and lesson modals.
class _ModalHeader extends StatelessWidget {
  const _ModalHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: dark ? Tw.darkBorder : Tw.gray100))),
      child: Row(children: [
        Expanded(child: Text(title, style: twText(20, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900))),
        CIconButton(
          icon: LucideIcons.x,
          tooltip: 'Close'.tr,
          size: 20,
          padding: 0,
          onTap: () => Navigator.of(context).maybePop(),
          color: Tw.gray400,
          hoverColor: dark ? Tw.gray200 : Tw.gray600,
        ),
      ]),
    );
  }
}

Widget _modalButtons(BuildContext context,
    {required String primary, required VoidCallback? onPrimary, required double radius}) {
  final dark = context.isDark;
  return Row(mainAxisAlignment: MainAxisAlignment.end, children: [
    TwButton(
      onTap: () => Navigator.of(context).maybePop(),
      radius: radius,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      color: dark ? Tw.gray700 : Tw.gray100,
      hoverColor: dark ? Tw.gray600 : Tw.gray200,
      child: Text('Cancel'.tr, style: twText(16, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray700)),
    ),
    const SizedBox(width: 12),
    TwButton(
      onTap: onPrimary,
      radius: radius,
      disabledOpacity: .4,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      color: Tw.primary600,
      hoverColor: Tw.primary700,
      child: Text(primary, style: twText(16, weight: FontWeight.w600, color: Tw.white)),
    ),
  ]);
}

Color _modalLabel(bool dark) => dark ? Tw.gray200 : Tw.gray700;

/// AddModuleModal.jsx. Pops `{title, description}`.
class AddModuleModal extends StatefulWidget {
  const AddModuleModal({super.key, this.editData});

  final Json? editData;

  @override
  State<AddModuleModal> createState() => _AddModuleModalState();
}

class _AddModuleModalState extends State<AddModuleModal> {
  late String _title = '${widget.editData?['title'] ?? ''}';
  late String _description = '${widget.editData?['description'] ?? ''}';

  void _submit() {
    if (_title.trim().isEmpty) return;
    Navigator.of(context).pop({'title': _title.trim(), 'description': _description.trim()});
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final skin = FieldSkin.soft(dark);
    return Container(
      width: 512,
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: dark ? Tw.gray500 : Tw.gray200),
        boxShadow: Tw.shadow2xl,
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _ModalHeader(widget.editData != null ? 'Edit Module'.tr : 'Add New Module'.tr),
        Padding(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            CLabel('Module Title'.tr, color: _modalLabel(dark)),
            CInput(
              value: _title,
              skin: skin,
              autofocus: true,
              hint: 'Enter module title'.tr,
              onChanged: (v) => setState(() => _title = v),
              onSubmitted: _submit,
            ),
            const SizedBox(height: 20),
            CLabel('Module Description'.tr, color: _modalLabel(dark)),
            CInput(
              value: _description,
              skin: skin,
              lines: 4,
              hint: 'Brief description of this module'.tr,
              onChanged: (v) => setState(() => _description = v),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: _modalButtons(context,
              primary: widget.editData != null ? 'Save Changes'.tr : 'Add Module'.tr,
              onPrimary: _title.trim().isEmpty ? null : _submit,
              radius: 6),
        ),
      ]),
    );
  }
}

/// AddLessonModal.jsx. Pops the lesson map the web's `lessonData` holds.
class AddLessonModal extends StatefulWidget {
  const AddLessonModal({super.key, this.editData});

  final Json? editData;

  @override
  State<AddLessonModal> createState() => _AddLessonModalState();
}

class _AddLessonModalState extends State<AddLessonModal> {
  late final Json _form = {
    'title': '${widget.editData?['title'] ?? ''}',
    'type': '${firstTruthy([widget.editData?['type']]) ?? 'Video'}',
    'description': '${widget.editData?['description'] ?? ''}',
    'duration_minutes': jsString(firstTruthy([widget.editData?['duration_minutes'], widget.editData?['duration']]) ?? ''),
    'previewAccess': truthy(widget.editData?['previewAccess']),
    'contentUrl': '${firstTruthy([widget.editData?['contentUrl'], widget.editData?['url']]) ?? ''}',
    'content': '${widget.editData?['content'] ?? ''}',
    'fileName': firstTruthy([widget.editData?['fileName']]),
  };

  String _v(String k) => '${_form[k] ?? ''}';
  bool get _isMedia => _mediaTypes.contains(_form['type']);
  bool get _valid =>
      _v('title').trim().isNotEmpty && (_isMedia ? _v('contentUrl').trim().isNotEmpty : _v('content').trim().isNotEmpty);

  void _set(String k, Object? v) => setState(() => _form[k] = v);

  void _submit() {
    if (_v('title').trim().isEmpty) {
      showToast(context, 'Lesson title is required.'.tr, error: true);
      return;
    }
    if (_isMedia && _v('contentUrl').trim().isEmpty) {
      showToast(context, 'Please provide a valid media URL (YouTube, Vimeo, PDF link, etc.).'.tr, error: true);
      return;
    }
    if (!_isMedia && _v('content').trim().isEmpty) {
      showToast(context, 'Please enter content/notes for this lesson type.'.tr, error: true);
      return;
    }
    final url = _v('contentUrl').trim();
    Navigator.of(context).pop(<String, dynamic>{
      ..._form,
      'title': _v('title').trim(),
      'content_url': url.isEmpty ? null : url,
      'url': url.isEmpty ? null : url,
      'content': _v('content').trim().isNotEmpty ? _v('content').trim() : (_isMedia ? url : ''),
      'duration_minutes': _v('duration_minutes').isNotEmpty ? jsNumber(_v('duration_minutes')) : 0,
    });
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final skin = FieldSkin.soft(dark);
    final label = _modalLabel(dark);
    final help = twText(12, color: dark ? Tw.gray400 : Tw.gray500);
    const emoji = {'Video': '🎬', 'Audio': '🎵', 'PDF': '📄', 'Text': '📝', 'Quiz': '❓'};
    final type = _v('type');
    final preview = _form['previewAccess'] == true;

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: 672, maxHeight: MediaQuery.sizeOf(context).height * .9),
      child: Container(
        width: 672,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: dark ? Tw.darkCard : Tw.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Tw.gray200),
          boxShadow: Tw.shadow2xl,
        ),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _ModalHeader(widget.editData != null ? 'Edit Lesson'.tr : 'Add New Lesson'.tr),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      CLabel('Lesson Title'.tr, required: true, color: label),
                      CInput(
                        value: _v('title'),
                        skin: skin,
                        autofocus: true,
                        hint: 'Enter lesson title'.tr,
                        onChanged: (v) => _set('title', v),
                        onSubmitted: _valid ? _submit : null,
                      ),
                    ]),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      CLabel('Lesson Type'.tr, color: label),
                      CSelect(
                        value: type,
                        skin: skin,
                        chevron: false,
                        onChanged: (v) => _set('type', v),
                        options: [for (final t in _lessonTypes) CSelectOption(t, '${emoji[t]} ${t.tr}')],
                      ),
                    ]),
                  ),
                ]),
                const SizedBox(height: 24),
                CLabel('Lesson Description'.tr, color: label),
                CInput(
                  value: _v('description'),
                  skin: skin,
                  lines: 3,
                  hint: 'Brief description of this lesson'.tr,
                  onChanged: (v) => _set('description', v),
                ),
                const SizedBox(height: 24),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      CLabel('Duration (minutes)'.tr, required: true, color: label),
                      CInput(
                        value: _v('duration_minutes'),
                        skin: skin,
                        number: true,
                        hint: 'e.g. 15'.tr,
                        onChanged: (v) => _set('duration_minutes', v),
                      ),
                    ]),
                  ),
                  const SizedBox(width: 24),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 24),
                      child: Hoverable(
                        onTap: () => _set('previewAccess', !preview),
                        builder: (_) => Row(children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            width: 44,
                            height: 24,
                            padding: const EdgeInsets.all(2),
                            alignment: preview ? Alignment.centerRight : Alignment.centerLeft,
                            decoration: BoxDecoration(
                              color: preview ? Tw.primary600 : (dark ? Tw.gray600 : Tw.gray200),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Container(
                              width: 20,
                              height: 20,
                              decoration: const BoxDecoration(color: Tw.white, shape: BoxShape.circle, boxShadow: Tw.shadow),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Text('Allow preview (free access)'.tr,
                                style: twText(14, color: dark ? Tw.gray400 : Tw.gray600)),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ]),
                if (_isMedia) ...[
                  const SizedBox(height: 24),
                  CLabel('Media URL (YouTube, Vimeo, PDF link, etc.)'.tr, required: true, color: label),
                  CInput(
                    value: _v('contentUrl'),
                    skin: skin,
                    hint: 'https://www.youtube.com/watch?v=...',
                    prefix: const Icon(LucideIcons.link, size: 20, color: Tw.gray400),
                    prefixLeft: 12,
                    prefixWidth: 40,
                    onChanged: (v) => _set('contentUrl', v),
                    onSubmitted: _valid ? _submit : null,
                  ),
                  const SizedBox(height: 8),
                  Text('Required for Video, Audio, PDF lessons'.tr, style: help),
                ],
                const SizedBox(height: 24),
                CLabel('Lesson Content / Notes / Transcript'.tr, required: !_isMedia, color: label),
                CInput(
                  value: _v('content'),
                  skin: skin,
                  lines: 6,
                  grow: true,
                  hint: type == 'Quiz'
                      ? 'Enter quiz questions, options, correct answers, explanation...'.tr
                      : type == 'Text'
                          ? 'Write your full lesson notes, article, explanation, or instructions here...'.tr
                          : 'Optional: Add transcript, chapter summary, additional notes, timestamps, or description...'.tr,
                  onChanged: (v) => _set('content', v),
                ),
                const SizedBox(height: 8),
                Text(
                  _isMedia
                      ? 'Optional — useful for transcript, summary, timestamps, or extra context.'.tr
                      : 'Required — this is the main content saved in the lesson.'.tr,
                  style: help,
                ),
              ]),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: dark ? Tw.darkBorder : Tw.gray100))),
            child: _modalButtons(context,
                primary: widget.editData != null ? 'Save Changes'.tr : 'Add Lesson'.tr,
                onPrimary: _valid ? _submit : null,
                radius: 12),
          ),
        ]),
      ),
    );
  }
}

// ── steps/PricingSettingsStep.jsx ────────────────────────────────────────────

const pricingDefaults = <String, dynamic>{
  'pricingType': 'free',
  'price': '',
  'salePrice': '',
  'publicationStatus': 'Published',
  'accessLevel': 'public',
  'enableComments': true,
  'provideCertificate': false,
  'seoTitle': '',
  'seoDescription': '',
  'urlSlug': '',
  'socialShareText': '',
  'maxStudents': '',
  'courseFormat': 'self-paced',
};

String sanitizeSlugInput(String v) =>
    v.toLowerCase().replaceAll(RegExp(r'\s+'), '-').replaceAll(RegExp(r'[^a-z0-9-]'), '');

class PricingSettingsStep extends StatelessWidget {
  const PricingSettingsStep({super.key, required this.data, required this.onChanged});

  final Json data;
  final ValueChanged<Json> onChanged;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final skin = FieldSkin.pricing(dark);
    final labelColor = dark ? Tw.gray300 : Tw.gray700;
    String v(String k) => '${data[k] ?? ''}';
    void update(String k, Object? value) => onChanged({...data, k: value});
    Widget label(String t, {bool required = false, String? note}) =>
        CLabel(t, required: required, note: note, color: labelColor, gap: 6);

    Widget card({required IconData icon, required Color bg, required Color fg, required String title, required Widget child}) =>
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: dark ? Tw.gray900 : Tw.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
                child: Icon(icon, size: 16, color: fg),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(title, style: twText(16, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
              ),
            ]),
            const SizedBox(height: 20),
            child,
          ]),
        );

    Widget helper(String text, {String? counter, bool over = false}) => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(children: [
            const Icon(LucideIcons.info, size: 12, color: Tw.gray400),
            const SizedBox(width: 4),
            Expanded(child: Text(text, style: twText(12, color: Tw.gray400))),
            if (counter != null)
              Text(counter, style: twText(12, weight: FontWeight.w500, color: over ? Tw.red500 : Tw.gray400)),
          ]),
        );

    Widget radio(String value, String text) {
      final on = data['pricingType'] == value;
      return Hoverable(
        onTap: () => update('pricingType', value),
        builder: (hover) => Row(children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 20,
            height: 20,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: on ? Tw.primary600 : null,
              border: Border.all(
                  width: 2, color: on ? Tw.primary600 : (hover ? Tw.primary400 : (dark ? Tw.gray600 : Tw.gray300))),
            ),
            child: on ? Container(width: 8, height: 8, decoration: const BoxDecoration(color: Tw.white, shape: BoxShape.circle)) : null,
          ),
          const SizedBox(width: 12),
          Text(text, style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700)),
        ]),
      );
    }

    Widget checkbox(String field, String text) {
      final on = data[field] == true;
      return Hoverable(
        onTap: () => update(field, !on),
        builder: (hover) => Row(children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: on ? Tw.primary600 : null,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                  width: 2, color: on ? Tw.primary600 : (hover ? Tw.primary400 : (dark ? Tw.gray600 : Tw.gray300))),
            ),
            child: on ? const Icon(LucideIcons.check, size: 12, color: Tw.white) : null,
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700))),
        ]),
      );
    }

    final dollar = Text('\$', style: twText(14, weight: FontWeight.w600, color: Tw.gray400));

    final leftColumn = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      card(
        icon: LucideIcons.dollarSign,
        bg: dark ? Tw.primary900.withValues(alpha: .3) : Tw.primary100,
        fg: dark ? Tw.primary400 : Tw.primary600,
        title: 'Pricing Settings'.tr,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          radio('free', 'Free Course'.tr),
          const SizedBox(height: 12),
          radio('paid', 'Paid Course'.tr),
          if (data['pricingType'] == 'paid')
            Container(
              margin: const EdgeInsets.only(top: 20),
              padding: const EdgeInsets.only(top: 16),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: dark ? Tw.gray800 : Tw.gray100))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                label('Price'.tr, required: true),
                CInput(
                  value: v('price'),
                  skin: skin,
                  number: true,
                  decimal: true,
                  hint: '0.00',
                  prefix: dollar,
                  prefixWidth: 32,
                  onChanged: (t) => update('price', t),
                ),
                const SizedBox(height: 16),
                label('Sale Price'.tr, note: '(Optional)'.tr),
                CInput(
                  value: v('salePrice'),
                  skin: skin,
                  number: true,
                  decimal: true,
                  hint: '0.00',
                  prefix: dollar,
                  prefixWidth: 32,
                  onChanged: (t) => update('salePrice', t),
                ),
              ]),
            ),
        ]),
      ),
      const SizedBox(height: 24),
      card(
        icon: LucideIcons.settings,
        bg: dark ? Tc.blue900.withValues(alpha: .3) : Tc.blue100,
        fg: dark ? Tc.blue400 : Tc.blue600,
        title: 'Course Settings'.tr,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          label('Publication Status'.tr),
          CSelect(
            value: v('publicationStatus'),
            skin: skin,
            chevron: false,
            onChanged: (t) => update('publicationStatus', t),
            options: [CSelectOption('Published', 'Published'.tr), CSelectOption('Pending', 'Draft'.tr)],
          ),
          const SizedBox(height: 16),
          label('Course Access Level'.tr),
          CSelect(
            value: v('accessLevel'),
            skin: skin,
            chevron: false,
            onChanged: (t) => update('accessLevel', t),
            options: [
              CSelectOption('public', 'Public (Anyone can enroll)'.tr),
              CSelectOption('private', 'Private (Invite only)'.tr),
              CSelectOption('password', 'Password Protected'.tr),
            ],
          ),
          const SizedBox(height: 20),
          checkbox('enableComments', 'Enable Comments & Discussions'.tr),
          const SizedBox(height: 12),
          checkbox('provideCertificate', 'Provide Certificate of Completion'.tr),
        ]),
      ),
    ]);

    final seoTitle = v('seoTitle');
    final seoDescription = v('seoDescription');
    final rightColumn = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      card(
        icon: LucideIcons.search,
        bg: dark ? Tc.emerald900.withValues(alpha: .3) : Tc.emerald100,
        fg: dark ? Tc.emerald400 : Tc.emerald600,
        title: 'SEO & Marketing'.tr,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          label('SEO Title'.tr),
          CInput(value: seoTitle, skin: skin, hint: 'SEO Title'.tr, onChanged: (t) => update('seoTitle', t)),
          helper('Recommended: 50–60 characters'.tr, counter: '${seoTitle.length}/60', over: seoTitle.length > 60),
          const SizedBox(height: 16),
          label('SEO Meta Description'.tr),
          CInput(
            value: seoDescription,
            skin: skin,
            lines: 3,
            hint: 'SEO Meta Description'.tr,
            onChanged: (t) => update('seoDescription', t),
          ),
          helper('Recommended: 150–160 characters'.tr,
              counter: '${seoDescription.length}/160', over: seoDescription.length > 160),
          const SizedBox(height: 16),
          label('URL Slug'.tr),
          CInput(
            value: v('urlSlug'),
            skin: skin,
            hint: 'course-name',
            onChanged: (t) => update('urlSlug', sanitizeSlugInput(t)),
          ),
          const SizedBox(height: 6),
          Text.rich(
            TextSpan(children: [
              TextSpan(text: 'This will be your course URL: '.tr),
              TextSpan(
                text: '/courses/${v('urlSlug').isEmpty ? 'course-name' : v('urlSlug')}',
                style: TextStyle(color: dark ? Tw.primary400 : Tw.primary600),
              ),
            ]),
            style: twText(12, color: Tw.gray400),
          ),
          const SizedBox(height: 16),
          label('Social Media Share Text'.tr),
          CInput(
            value: v('socialShareText'),
            skin: skin,
            hint: 'Share this course on social media...'.tr,
            onChanged: (t) => update('socialShareText', t),
          ),
        ]),
      ),
      const SizedBox(height: 24),
      card(
        icon: LucideIcons.info,
        bg: dark ? Tw.amber900.withValues(alpha: .3) : Tc.amber100,
        fg: dark ? Tw.amber400 : Tw.amber600,
        title: 'Additional Information'.tr,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          label('Maximum Students'.tr),
          CInput(
            value: v('maxStudents'),
            skin: skin,
            number: true,
            hint: 'Leave empty for unlimited enrollment'.tr,
            onChanged: (t) => update('maxStudents', t),
          ),
          helper('Leave empty for unlimited enrollment'.tr),
          const SizedBox(height: 16),
          label('Course Format'.tr),
          CSelect(
            value: v('courseFormat'),
            skin: skin,
            chevron: false,
            onChanged: (t) => update('courseFormat', t),
            options: [
              CSelectOption('instructor-led', 'Instructor-Led'.tr),
              CSelectOption('self-paced', 'Self-Paced'.tr),
              CSelectOption('cohort', 'Cohort-Based'.tr),
              CSelectOption('hybrid', 'Hybrid'.tr),
            ],
          ),
        ]),
      ),
    ]);

    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: leftColumn),
      const SizedBox(width: 24),
      Expanded(child: rightColumn),
    ]);
  }
}

// ── steps/PreviewPublishStep.jsx ─────────────────────────────────────────────

class PreviewPublishStep extends ConsumerStatefulWidget {
  const PreviewPublishStep({
    super.key,
    required this.form,
    required this.modules,
    required this.pricing,
    required this.onSaveAsDraft,
    required this.onPublished,
    required this.onUpdated,
    this.editCourse,
  });

  final Json form;
  final List<Json> modules;
  final Json pricing;
  final Json? editCourse;
  final VoidCallback onSaveAsDraft;
  final VoidCallback onPublished;
  final VoidCallback onUpdated;

  @override
  ConsumerState<PreviewPublishStep> createState() => _PreviewPublishStepState();
}

/// The completion checklist in PreviewPublishStep.jsx.
List<(String, bool)> publishChecks(Json form, List<Json> modules, Json pricing) {
  bool filled(Object? v) => '${v ?? ''}'.trim().isNotEmpty;
  final lessons = modules.fold<int>(0, (a, m) => a + _lessonsOf(m).length);
  return [
    ('Course title'.tr, filled(form['courseTitle'])),
    ('Course description'.tr, filled(form['description'])),
    ('Category & difficulty'.tr, truthy(form['category']) && truthy(form['difficulty'])),
    ('At least one module'.tr, modules.isNotEmpty),
    ('At least one lesson'.tr, lessons > 0),
    ('Pricing set'.tr, truthy(pricing['pricingType'])),
  ];
}

class _PreviewPublishStepState extends ConsumerState<PreviewPublishStep> {
  bool _publishing = false;
  bool _saving = false;
  bool _success = false;
  Timer? _done;

  bool get _edit => widget.editCourse != null;

  @override
  void dispose() {
    _done?.cancel();
    super.dispose();
  }

  Future<void> _publish() async {
    setState(() => _publishing = true);
    try {
      final body = courseFormData(widget.form, widget.modules, widget.pricing);
      final api = ref.read(coursesApiProvider);
      final result = _edit ? await api.updateCourse(widget.editCourse!['id'], body) : await api.createCourse(body);
      if (!mounted) return;
      setState(() => _success = true);
      showToast(context, result.message.isNotEmpty
          ? result.message
          : (_edit ? 'Course updated successfully'.tr : 'Course published successfully'.tr));
      _done = Timer(const Duration(milliseconds: 1500), () {
        if (!mounted) return;
        _edit ? widget.onUpdated() : widget.onPublished();
      });
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message.isEmpty ? 'Failed to save course'.tr : e.message, error: true);
    } catch (e) {
      if (mounted) showToast(context, 'An unexpected error occurred'.tr, error: true);
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  Future<void> _draft() async {
    setState(() => _saving = true);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;
    setState(() => _saving = false);
    widget.onSaveAsDraft();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final form = widget.form;
    final pricing = widget.pricing;
    final modules = widget.modules;
    final checks = publishChecks(form, modules, pricing);
    final allDone = checks.every((c) => c.$2);
    final totalLessons = modules.fold<int>(0, (a, m) => a + _lessonsOf(m).length);
    final isFree = pricing['pricingType'] != 'paid';
    final price = isFree ? 'Free'.tr : '\$${truthy(pricing['price']) ? pricing['price'] : '0'}';
    final status = '${firstTruthy([pricing['publicationStatus']]) ?? 'draft'}';
    final difficulty = '${form['difficulty'] ?? ''}';
    final language = '${form['language'] ?? ''}';
    final thumb = form['thumbnailPreview'];
    final cardBorder = dark ? Tw.gray700 : Tw.gray200;
    final innerBorder = dark ? Tw.gray800 : Tw.gray100;
    String cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

    BoxDecoration cardDeco() => BoxDecoration(
          color: dark ? Tw.gray900 : Tw.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: cardBorder),
        );

    Widget detail(String label, String value) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text.rich(
            TextSpan(children: [
              TextSpan(
                  text: '$label: ',
                  style: TextStyle(fontWeight: FontWeight.w600, color: dark ? Tw.gray200 : Tw.gray800)),
              TextSpan(text: value),
            ]),
            style: twText(14, color: dark ? Tw.gray400 : Tw.gray600),
          ),
        );

    Widget note(IconData icon, String text, {required bool amber}) => Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: amber
                ? (dark ? Tw.amber900.withValues(alpha: .2) : Tw.amber50)
                : (dark ? Tc.teal900.withValues(alpha: .2) : Tc.teal50),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: amber ? (dark ? Tw.amber800 : Tw.amber200) : (dark ? Tc.teal800 : Tc.teal200)),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(icon,
                  size: 16,
                  color: amber ? (dark ? Tw.amber400 : Tw.amber600) : (dark ? Tc.teal400 : Tc.teal600)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(text,
                  style: twText(12,
                      color: amber ? (dark ? Tw.amber300 : Tw.amber700) : (dark ? Tc.teal300 : Tc.teal700))),
            ),
          ]),
        );

    final left = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(20),
        decoration: cardDeco(),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(allDone ? LucideIcons.circleCheckBig : LucideIcons.circleAlert,
                size: 16, color: allDone ? Tc.green500 : Tw.amber500),
            const SizedBox(width: 8),
            Flexible(
              child: Text('Course Completion Checklist'.tr,
                  style: twText(14, weight: FontWeight.w700, color: dark ? Tw.gray300 : Tw.gray700)),
            ),
          ]),
          const SizedBox(height: 12),
          for (var i = 0; i < checks.length; i += 2) ...[
            if (i > 0) const SizedBox(height: 8),
            Row(children: [
              for (final c in checks.skip(i).take(2)) ...[
                if (c != checks[i]) const SizedBox(width: 8),
                Expanded(
                  child: Row(children: [
                    Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: c.$2 ? Tc.green500 : (dark ? Tw.gray700 : Tw.gray200),
                      ),
                      child: c.$2 ? const Icon(LucideIcons.check, size: 10, color: Tw.white) : null,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(c.$1,
                          style: twText(12,
                              weight: FontWeight.w500,
                              color: c.$2 ? (dark ? Tw.gray300 : Tw.gray700) : (dark ? Tw.gray500 : Tw.gray400))),
                    ),
                  ]),
                ),
              ],
            ]),
          ],
        ]),
      ),
      const SizedBox(height: 20),
      Container(
        clipBehavior: Clip.antiAlias,
        decoration: cardDeco(),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: innerBorder))),
            child: Text('Course Preview'.tr, style: twText(16, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(
                padding: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: innerBorder))),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    width: 144,
                    height: 96,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: dark ? Tw.gray800 : Tw.gray100,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: truthy(thumb)
                        ? CachedNetworkImage(imageUrl: '$thumb', fit: BoxFit.cover)
                        : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Icon(LucideIcons.bookOpen, size: 32, color: dark ? Tw.gray600 : Tw.gray300),
                            const SizedBox(height: 4),
                            Text('No thumbnail'.tr, style: twText(12, color: Tw.gray400)),
                          ]),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      truthy(form['courseTitle'])
                          ? Text('${form['courseTitle']}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: twText(20, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900))
                          : Text('Untitled Course'.tr,
                              style: twText(20, color: Tw.gray400).copyWith(fontStyle: FontStyle.italic)),
                      const SizedBox(height: 4),
                      Text(
                        truthy(form['description']) ? '${form['description']}' : 'No description provided.'.tr,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: twText(14, color: dark ? Tw.gray400 : Tw.gray500).copyWith(
                            fontStyle: truthy(form['description']) ? null : FontStyle.italic),
                      ),
                      const SizedBox(height: 12),
                      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        if (difficulty.isNotEmpty)
                          _pill(cap(difficulty).tr, dark ? Tc.teal900.withValues(alpha: .3) : Tc.teal100,
                              dark ? Tc.teal400 : Tc.teal700),
                        if (language.isNotEmpty) _pill(cap(language).tr, Tw.gray700, Tw.white),
                        if (truthy(form['duration_hours']))
                          Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(LucideIcons.clock, size: 14, color: dark ? Tw.gray400 : Tw.gray500),
                            const SizedBox(width: 4),
                            Text('{n} hours'.trf({'n': form['duration_hours']}),
                                style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
                          ]),
                      ]),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(
                          child: Text(price,
                              style: twText(18,
                                  weight: FontWeight.w700,
                                  color: isFree ? (dark ? Tc.green400 : Tc.green600) : (dark ? Tw.white : Tw.gray900))),
                        ),
                        // statusColors is keyed lower-case while the value is
                        // "Published"/"Pending", so the web always lands on the grey "draft" style.
                        _pill(cap(status).tr, Tw.gray400, Tw.white, bold: true),
                      ]),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 20),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Course Details'.tr, style: twText(14, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
                    const SizedBox(height: 12),
                    detail('Category'.tr, truthy(form['category']) ? '${form['category']}' : '—'),
                    detail('Language'.tr, language.isNotEmpty ? language : '—'),
                    detail('Format'.tr, '${firstTruthy([pricing['courseFormat']]) ?? '—'}'),
                  ]),
                ),
                const SizedBox(width: 24),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Course Structure'.tr,
                        style: twText(14, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
                    const SizedBox(height: 12),
                    detail('Modules'.tr, '${modules.length}'),
                    detail('Lessons'.tr, '$totalLessons'),
                  ]),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    ]);

    final publishLabel = _publishing
        ? (_edit ? 'Saving...'.tr : 'Publishing...'.tr)
        : _success
            ? '✓ Done!'.tr
            : (_edit ? 'Save Changes'.tr : 'Publish Course'.tr);

    final right = Container(
      padding: const EdgeInsets.all(24),
      decoration: cardDeco(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(LucideIcons.rocket, size: 20, color: Tc.violet600),
          const SizedBox(width: 8),
          Expanded(
            child: Text(_edit ? 'Save Changes'.tr : 'Publish Options'.tr,
                style: twText(16, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
          ),
        ]),
        const SizedBox(height: 16),
        TwButton(
          onTap: _publishing || !allDone ? null : _publish,
          radius: 12,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          color: Tc.green600,
          hoverColor: Tc.green700,
          alignment: Alignment.center,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(LucideIcons.rocket, size: 16, color: Tw.white),
            const SizedBox(width: 8),
            Flexible(child: Text(publishLabel, style: twText(16, weight: FontWeight.w700, color: Tw.white))),
          ]),
        ),
        if (!_edit) ...[
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: dark ? Tw.gray700 : Tw.gray300, width: 2),
            ),
            child: TwButton(
              onTap: _saving ? null : _draft,
              radius: 10,
              disabledOpacity: .6,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              hoverColor: dark ? Tw.gray800 : Tw.gray50,
              alignment: Alignment.center,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(LucideIcons.save, size: 16, color: dark ? Tw.gray300 : Tw.gray700),
                const SizedBox(width: 8),
                Text(_saving ? 'Saving...'.tr : 'Save as Draft'.tr,
                    style: twText(16, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray700)),
              ]),
            ),
          ),
        ],
        if (!allDone) ...[
          const SizedBox(height: 16),
          note(
              LucideIcons.circleAlert,
              _edit
                  ? 'Complete all required fields before saving.'.tr
                  : 'Complete all required fields before publishing.'.tr,
              amber: true),
        ],
        const SizedBox(height: 16),
        note(
          LucideIcons.info,
          _edit
              ? 'Review your changes before saving. Students will see the updated version.'.tr
              : 'Review all information before publishing. You can always edit your course later.'.tr,
          amber: false,
        ),
      ]),
    );

    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(flex: 2, child: left),
      const SizedBox(width: 24),
      Expanded(child: right),
    ]);
  }

  Widget _pill(String text, Color bg, Color fg, {bool bold = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
        child: Text(text, style: twText(12, weight: bold ? FontWeight.w700 : FontWeight.w600, color: fg)),
      );
}
