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
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/popover.dart' show Popover;
import '../../gallery/image_gallery.dart';
import '../../projects/widgets/react_project_card.dart' show DashedBorderPainter, SpinIcon, Tw, twText;
import 'blog_api.dart';
import 'blog_form_widgets.dart';
import 'blog_html.dart';
import 'blog_rich_text.dart';

/// blog-post-management/CreateBlogPostModal.jsx — create / edit a post, with
/// the AI writing panel, the inline "New Category" modal and the localStorage
/// draft (kept in shared preferences under the same key).

/// Labels are English; translate them where shown.
const labelOptions = [
  SelectOption('featured', /*tr*/ 'Featured'),
  SelectOption('latest_posts', /*tr*/ 'Latest Posts'),
  SelectOption('popular_posts', /*tr*/ 'Popular Posts'),
  SelectOption('editor_picks', /*tr*/ 'Editor Picks'),
  SelectOption('how_to_guides', /*tr*/ 'How To Guides'),
  SelectOption('industry_news', /*tr*/ 'Industry News'),
];

const blogDraftKey = 'blog_post_draft';

// violet-* / green-* used by the AI panel and the success line.
const _violet50 = Color(0xFFF5F3FF);
const _violet200 = Color(0xFFDDD6FE);
const _violet300 = Color(0xFFC4B5FD);
const _violet400 = Color(0xFFA78BFA);
const _violet600 = Color(0xFF7C3AED);
const _violet700 = Color(0xFF6D28D9);
const _violet800 = Color(0xFF5B21B6);
const _violet950 = Color(0xFF2E1065);

/// Opens the modal; resolves to the saved record (`result.data`) or null.
Future<Map<String, dynamic>?> showBlogPostDialog(BuildContext context, {BlogPost? editing}) =>
    showBlogDialog<Map<String, dynamic>>(context, builder: (_) => BlogPostDialog(editing: editing));

/// failWith(setError): the inline line and a toast, in step.
void _fail(BuildContext context, void Function(String) setError, String message) {
  setError(message);
  showToast(context, message, error: true);
}

class BlogPostDialog extends ConsumerStatefulWidget {
  const BlogPostDialog({super.key, this.editing});

  final BlogPost? editing;

  @override
  ConsumerState<BlogPostDialog> createState() => _BlogPostDialogState();
}

class _BlogPostDialogState extends ConsumerState<BlogPostDialog> {
  final _title = TextEditingController();
  final _tags = TextEditingController();
  final _description = TextEditingController();

  String _status = '';
  String _categoryId = '';
  String _label = '';
  String _projectId = '';
  String _schedule = '';
  String? _imagePreview;

  /// The HTML the editor was filled from, sent back untouched unless edited.
  String _originalHtml = '';
  String _originalMarkdown = '';

  List<BlogCategory> _categories = const [];
  bool _categoriesLoading = false;

  bool _showAI = false;
  bool _submitting = false;
  String? _error;

  bool _draftSaved = false;
  bool _hasDraft = false;
  Timer? _autoSave;
  Timer? _savedFlash;

  bool get _isEdit => widget.editing != null;

  @override
  void initState() {
    super.initState();
    _prefill();
    _loadCategories();
  }

  @override
  void dispose() {
    _autoSave?.cancel();
    _savedFlash?.cancel();
    _title.dispose();
    _tags.dispose();
    _description.dispose();
    super.dispose();
  }

  void _setDescriptionHtml(String html) {
    _originalHtml = html;
    _originalMarkdown = htmlToMarkdown(html);
    _description.text = _originalMarkdown;
  }

  String get _descriptionHtml =>
      _description.text == _originalMarkdown ? _originalHtml : markdownToHtml(_description.text);

  void _prefill() {
    final post = widget.editing;
    if (post != null) {
      final raw = post.raw;
      String pick(Object? a, String b) => a != null && '$a'.isNotEmpty ? '$a' : b;
      _title.text = pick(raw['title'], post.title);
      _setDescriptionHtml(pick(raw['description'], post.description));
      _status = switch (post.status) {
        'Published' => 'published',
        'Draft' => 'draft',
        'Pending' => 'pending',
        _ => raw['status'] == true || raw['status'] == 1 ? 'published' : 'pending',
      };
      _categoryId = post.categoryId;
      _label = pick(raw['label'], post.label);
      _tags.text = pick(raw['tags'], post.tags);
      _projectId = post.projectId;
      final rawSchedule = pick(raw['schedule_datetime'], post.scheduleDatetime);
      _schedule = rawSchedule.isEmpty
          ? ''
          : (rawSchedule.replaceFirst(' ', 'T').length > 16
              ? rawSchedule.replaceFirst(' ', 'T').substring(0, 16)
              : rawSchedule.replaceFirst(' ', 'T'));
      _imagePreview = post.image.isEmpty ? null : post.image;
      return;
    }
    try {
      final saved = ref.read(sharedPreferencesProvider).getString(blogDraftKey);
      if (saved == null) return;
      final parsed = jsonDecode(saved);
      if (parsed is! Map) return;
      final form = parsed['formData'];
      if (form is Map) {
        String s(String k) => form[k] == null ? '' : '${form[k]}';
        _title.text = s('title');
        _setDescriptionHtml(s('description'));
        _status = s('status');
        _categoryId = s('category_id');
        _label = s('label');
        _tags.text = s('tags');
        _projectId = s('project_id');
        _schedule = s('schedule_datetime');
      }
      final preview = parsed['imagePreview'];
      _imagePreview = preview is String && preview.isNotEmpty ? preview : null;
      _hasDraft = true;
    } catch (_) {
      // A corrupt draft just means an empty form.
    }
  }

  Future<void> _loadCategories() async {
    setState(() => _categoriesLoading = true);
    try {
      final list = await ref.read(blogApiProvider).fetchCategories();
      if (mounted) setState(() => _categories = list);
    } on ApiException {
      // The web keeps the list empty on failure.
    } finally {
      if (mounted) setState(() => _categoriesLoading = false);
    }
  }

  Map<String, String> get _formData => {
        'title': _title.text,
        'description': _descriptionHtml,
        'status': _status,
        'category_id': _categoryId,
        'label': _label,
        'tags': _tags.text,
        'project_id': _projectId,
        'schedule_datetime': _schedule,
      };

  /// persistDraft(): debounced 800 ms, "Draft saved" for 2 s. Create mode only.
  void _persist() {
    if (_isEdit) return;
    _autoSave?.cancel();
    _autoSave = Timer(const Duration(milliseconds: 800), () {
      try {
        ref
            .read(sharedPreferencesProvider)
            .setString(blogDraftKey, jsonEncode({'formData': _formData, 'imagePreview': _imagePreview}));
        if (!mounted) return;
        setState(() => _draftSaved = true);
        _savedFlash?.cancel();
        _savedFlash = Timer(const Duration(seconds: 2), () {
          if (mounted) setState(() => _draftSaved = false);
        });
      } catch (_) {}
    });
  }

  void _change(VoidCallback update) {
    setState(update);
    _persist();
  }

  void _categoryChanged(String id) {
    final cat = _categories.where((c) => '${c.id}' == id).firstOrNull;
    _change(() {
      _categoryId = id;
      if (cat != null && cat.projectId.isNotEmpty) _projectId = cat.projectId;
    });
  }

  void _aiInsert(String text) {
    final md = htmlToMarkdown(aiTextToHtml(text));
    final current = _description.text.trimRight();
    _change(() {
      _description.text = current.isEmpty ? md : '$current\n\n$md';
      _description.selection = TextSelection.collapsed(offset: _description.text.length);
    });
  }

  Future<void> _openCategoryModal() async {
    final created = await showBlogDialog<Map<String, dynamic>>(context, builder: (_) => const NewCategoryDialog());
    if (created == null || !mounted) return;
    final cat = BlogCategory.fromJson(created);
    _change(() {
      _categories = [..._categories, cat];
      _categoryId = '${cat.id}';
      if (cat.projectId.isNotEmpty) _projectId = cat.projectId;
    });
  }

  Future<void> _openGallery() async {
    final image = await showImageGallery(context);
    if (image == null || !mounted) return;
    _change(() => _imagePreview = image.url);
  }

  void _discardDraft() {
    ref.read(sharedPreferencesProvider).remove(blogDraftKey);
    _autoSave?.cancel();
    setState(() {
      _title.clear();
      _tags.clear();
      _setDescriptionHtml('');
      _status = '';
      _categoryId = '';
      _label = '';
      _projectId = '';
      _schedule = '';
      _imagePreview = null;
      _hasDraft = false;
    });
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() => _error = null);
    void setError(String m) => setState(() => _error = m);

    if (_title.text.trim().isEmpty) return _fail(context, setError, 'Title is required.'.tr);
    if (_imagePreview == null) return _fail(context, setError, 'Please add a feature image.'.tr);
    if (_projectId.isEmpty) {
      return _fail(context, setError, 'Please select a category — this determines which project the post belongs to.'.tr);
    }

    setState(() => _submitting = true);
    setDialogBusy(context, true);
    final payload = <String, Object?>{
      ..._formData,
      'image_url': _imagePreview,
      'status': _status == 'published' ? 'Published' : 'Pending',
    };
    final api = ref.read(blogApiProvider);
    try {
      final saved = _isEdit ? await api.updatePost(widget.editing!.id!, payload) : await api.createPost(payload);
      _autoSave?.cancel();
      await ref.read(sharedPreferencesProvider).remove(blogDraftKey);
      if (!mounted) return;
      setDialogBusy(context, false);
      Navigator.of(context).pop(saved);
      return;
    } on ApiException catch (e) {
      if (!mounted) return;
      _fail(context, setError,
          e.message.isNotEmpty ? e.message : (_isEdit ? 'Failed to update blog post.'.tr : 'Failed to create blog post.'.tr));
    }
    if (!mounted) return;
    setDialogBusy(context, false);
    setState(() => _submitting = false);
  }

  void _close() {
    if (_submitting) return;
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final height = MediaQuery.sizeOf(context).height;
    return Container(
      width: 672,
      constraints: BoxConstraints(maxHeight: height * .98),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(4),
        boxShadow: Tw.shadow2xl,
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _header(dark),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: _form(dark),
          ),
        ),
      ]),
    );
  }

  Widget _header(bool dark) {
    final muted = dark ? Tw.gray500 : Tw.gray400;
    final subtitle = _draftSaved
        ? [
            const Icon(LucideIcons.check, size: 12, color: Color(0xFF22C55E)),
            const SizedBox(width: 4),
            Text('Draft saved'.tr, style: twText(12, color: const Color(0xFF22C55E))),
          ]
        : _hasDraft
            ? [
                Icon(LucideIcons.save, size: 12, color: muted),
                const SizedBox(width: 4),
                Text('Draft restored  ·  '.tr, style: twText(12, color: muted)),
                Hoverable(
                  onTap: _discardDraft,
                  builder: (hover) => Text('Discard'.tr,
                      style: twText(12, color: hover ? Tw.red500 : muted, decoration: TextDecoration.underline)),
                ),
              ]
            : [
                Icon(LucideIcons.save, size: 12, color: muted),
                const SizedBox(width: 4),
                Text('Auto-saves as you type'.tr, style: twText(12, color: muted)),
              ];
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: dark ? Tw.darkBorder : Tw.gray200))),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_isEdit ? 'Edit Blog Post'.tr : 'Create Blog Post'.tr,
                style: twText(20, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
            if (!_isEdit) ...[
              const SizedBox(height: 2),
              Row(children: subtitle),
            ],
          ]),
        ),
        BlogCloseButton(onTap: _submitting ? null : _close),
      ]),
    );
  }

  Widget _form(bool dark) {
    Widget gap() => const SizedBox(height: 20);
    Widget twoCols(Widget a, Widget b) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: a),
          const SizedBox(width: 16),
          Expanded(child: b),
        ]);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_error != null) ...[BlogErrorBox(_error!), gap()],

      // Title
      BlogLabel('Title'.tr, required: true),
      BlogTextField(
        controller: _title,
        placeholder: 'Enter blog post title'.tr,
        onChanged: (_) => _change(() {}),
        onSubmitted: (_) => _submit(),
      ),
      gap(),

      // Description + AI button
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(children: [
          Expanded(child: BlogLabel('Description'.tr, bottom: 0)),
          _AiWriteButton(active: _showAI, onTap: () => setState(() => _showAI = !_showAI)),
        ]),
      ),
      if (_showAI) ...[
        const SizedBox(height: 8),
        AIWritingPanel(
          context: _title.text,
          onInsert: _aiInsert,
          onClose: () => setState(() => _showAI = false),
        ),
        const SizedBox(height: 8),
      ],
      BlogRichTextEditor(
        controller: _description,
        placeholder: 'Short description / excerpt…'.tr,
        minHeight: 200,
        onChanged: _persist,
      ),
      gap(),

      // Status + Category
      twoCols(
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          BlogLabel('Status'.tr),
          BlogSelect(
            value: _status,
            options: [
              SelectOption('draft', 'Draft'.tr),
              SelectOption('published', 'Published'.tr),
              SelectOption('pending', 'Pending'.tr),
            ],
            onChanged: (v) => _change(() => _status = v),
          ),
        ]),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          BlogLabel('Category'.tr, required: true),
          // flex items stretch: the + button is as tall as the 42px select.
          SizedBox(
            height: 42,
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: BlogSelect(
                  value: _categoryId,
                  options: [
                    SelectOption('', _categoriesLoading ? 'Loading...'.tr : 'Select category'.tr),
                    for (final c in _categories) SelectOption('${c.id}', c.name),
                  ],
                  onChanged: _categoryChanged,
                ),
              ),
              const SizedBox(width: 8),
              Hoverable(
                tooltip: 'Add new category'.tr,
                onTap: _openCategoryModal,
                builder: (hover) => AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: hover ? (dark ? const Color(0x33020617) : Tw.primary50) : null,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: dark ? Tw.darkBorder : Tw.gray300),
                  ),
                  child: Icon(LucideIcons.plus, size: 16, color: dark ? Tw.primary400 : Tw.primary600),
                ),
              ),
            ]),
          ),
        ]),
      ),
      gap(),

      // Label + Tags
      twoCols(
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          BlogLabel('Label'.tr),
          BlogSelect(
            value: _label,
            options: [
              SelectOption('', 'Select label'.tr),
              for (final o in labelOptions) SelectOption(o.value, o.label.tr),
            ],
            onChanged: (v) => _change(() => _label = v),
          ),
        ]),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          BlogLabel('Tags'.tr),
          BlogTextField(
            controller: _tags,
            placeholder: 'comma, separated, tags'.tr,
            onChanged: (_) => _change(() {}),
            onSubmitted: (_) => _submit(),
          ),
        ]),
      ),
      gap(),

      // Schedule (optional)
      BlogLabel('Schedule Date & Time'.tr),
      BlogDateTimeField(value: _schedule, onChanged: (v) => _change(() => _schedule = v)),
      BlogHint('Set when this post should be published or scheduled.'.tr),
      gap(),

      // Feature image
      BlogLabel('Feature Image'.tr),
      _imagePreview != null
          ? _ImagePreview(
              url: _imagePreview!,
              onChange: _openGallery,
              onRemove: () => _change(() => _imagePreview = null),
            )
          : _ImagePicker(onTap: _openGallery),
      gap(),

      // Footer
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(children: [
          _FooterButton(
            label: 'Cancel'.tr,
            onTap: _submitting ? null : _close,
          ),
          const SizedBox(width: 12),
          _FooterButton(
            primary: true,
            busy: _submitting,
            label: _submitting
                ? (_isEdit ? 'Saving...'.tr : 'Creating...'.tr)
                : (_isEdit ? 'Save Changes'.tr : 'Create Post'.tr),
            onTap: _submitting ? null : _submit,
          ),
        ]),
      ),
    ]);
  }
}

class _AiWriteButton extends StatelessWidget {
  const _AiWriteButton({required this.active, required this.onTap});

  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: onTap,
      builder: (hover) {
        final fg = active ? Tw.white : (dark ? _violet400 : _violet600);
        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: active
                ? _violet600
                : hover
                    ? (dark ? _violet950.withValues(alpha: .3) : _violet50)
                    : null,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: active ? _violet600 : (dark ? _violet700 : _violet300)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(LucideIcons.sparkles, size: 14, color: fg),
            const SizedBox(width: 6),
            Text('AI Write'.tr, style: twText(12, weight: FontWeight.w600, color: fg)),
          ]),
        );
      },
    );
  }
}

class _ImagePreview extends StatelessWidget {
  const _ImagePreview({required this.url, required this.onChange, required this.onRemove});

  final String url;
  final VoidCallback onChange;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    Widget chip(String label, IconData icon, Color bg, Color hoverBg, Color fg, VoidCallback onTap) => Hoverable(
          onTap: onTap,
          builder: (hover) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: hover ? hoverBg : bg,
              borderRadius: BorderRadius.circular(8),
              boxShadow: Tw.shadow,
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 14, color: fg),
              const SizedBox(width: 6),
              Text(label, style: twText(12, weight: FontWeight.w600, color: fg)),
            ]),
          ),
        );
    return Hoverable(
      builder: (hover) => Container(
        height: 192,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
        ),
        child: Stack(fit: StackFit.expand, children: [
          CachedNetworkImage(
            imageUrl: url,
            fit: BoxFit.cover,
            errorWidget: (_, _, _) => ColoredBox(
              color: dark ? Tw.darkBg : Tw.gray100,
              child: const Icon(LucideIcons.imageOff, size: 24, color: Tw.gray400),
            ),
          ),
          AnimatedOpacity(
            opacity: hover || kTouchUi ? 1 : 0,
            duration: const Duration(milliseconds: 150),
            child: ColoredBox(
              color: const Color(0x66000000),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                chip('Change'.tr, LucideIcons.pencil, const Color(0xE6FFFFFF), Tw.white, Tw.gray800, onChange),
                const SizedBox(width: 12),
                chip('Remove'.tr, LucideIcons.x, Tw.red500.withValues(alpha: .9), Tw.red600, Tw.white, onRemove),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

class _ImagePicker extends StatelessWidget {
  const _ImagePicker({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: onTap,
      builder: (hover) {
        final fg = hover ? Tw.primary500 : Tw.gray400;
        return CustomPaint(
          painter: DashedBorderPainter(
            color: hover ? Tw.primary400 : (dark ? Tw.darkBorder : Tw.gray300),
            radius: 12,
            strokeWidth: 2,
          ),
          child: SizedBox(
            height: 128,
            width: double.infinity,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(LucideIcons.image, size: 24, color: fg),
              const SizedBox(height: 8),
              Text('Click to open Image Library'.tr, style: twText(14, weight: FontWeight.w500, color: fg)),
              const SizedBox(height: 8),
              Text('Search Pexels, upload, or use your gallery'.tr, style: twText(12, color: fg)),
            ]),
          ),
        );
      },
    );
  }
}

/// Footer buttons: `px-5 py-2.5 text-sm font-semibold rounded-xl`.
class _FooterButton extends StatelessWidget {
  const _FooterButton({
    required this.label,
    required this.onTap,
    this.primary = false,
    this.busy = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
    this.icon,
    this.disabledOpacity = .6,
  });

  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final bool busy;
  final EdgeInsets padding;
  final IconData? icon;
  final double disabledOpacity;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled || !primary ? 1 : disabledOpacity,
      child: Hoverable(
        onTap: onTap,
        builder: (hover) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: padding,
          decoration: BoxDecoration(
            color: primary
                ? (hover && enabled ? Tw.primary700 : Tw.primary600)
                : (hover && enabled
                    ? (dark ? Tw.darkBorder.withValues(alpha: .7) : Tw.gray200)
                    : (dark ? Tw.darkBorder : Tw.gray100)),
            borderRadius: BorderRadius.circular(12),
            boxShadow: primary && padding.vertical > 16 ? Tw.shadowLg : null,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (busy) ...[
              SpinIcon(size: padding.vertical > 16 ? 16 : 14, color: Tw.white),
              const SizedBox(width: 8),
            ] else if (icon != null) ...[
              Icon(icon, size: 14, color: Tw.white),
              const SizedBox(width: 8),
            ],
            Text(label,
                style: twText(14,
                    weight: FontWeight.w600, color: primary ? Tw.white : (dark ? Tw.gray300 : Tw.gray600))),
          ]),
        ),
      ),
    );
  }
}

// ── AIWritingPanel ───────────────────────────────────────────────────────────

class AIWritingPanel extends ConsumerStatefulWidget {
  const AIWritingPanel({super.key, required this.context, required this.onInsert, required this.onClose});

  /// The post title, appended to the prompt.
  final String context;
  final ValueChanged<String> onInsert;
  final VoidCallback onClose;

  @override
  ConsumerState<AIWritingPanel> createState() => _AIWritingPanelState();
}

class _AIWritingPanelState extends ConsumerState<AIWritingPanel> {
  final _prompt = TextEditingController();
  String _result = '';
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _prompt.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _prompt.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    if (_prompt.text.trim().isEmpty || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
      _result = '';
    });
    try {
      final text = await ref.read(blogApiProvider).generateContent(prompt: _prompt.text, title: widget.context);
      if (mounted) setState(() => _result = text);
    } on ApiException catch (e) {
      if (mounted) {
        _fail(context, (m) => setState(() => _error = m),
            e.message.isNotEmpty ? e.message : 'Failed to generate content. Please try again.'.tr);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final canRun = !_loading && _prompt.text.trim().isNotEmpty;
    Widget smallButton(String label, {IconData? icon, required bool primary, required VoidCallback onTap}) => Hoverable(
          onTap: onTap,
          builder: (hover) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: primary
                  ? (hover ? _violet700 : _violet600)
                  : (hover ? Tw.gray200 : (dark ? Tw.darkBorder : Tw.gray100)),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[Icon(icon, size: 14, color: Tw.white), const SizedBox(width: 6)],
              Text(label,
                  style: twText(12,
                      weight: FontWeight.w600,
                      color: primary ? Tw.white : (dark && !hover ? Tw.gray200 : Tw.gray700))),
            ]),
          ),
        );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: dark ? _violet950.withValues(alpha: .4) : _violet50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? _violet800 : _violet200),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(LucideIcons.sparkles, size: 16, color: dark ? _violet300 : _violet700),
          const SizedBox(width: 6),
          Expanded(
            child: Text('AI Writing Assistant'.tr,
                style: twText(14, weight: FontWeight.w600, color: dark ? _violet300 : _violet700)),
          ),
          Hoverable(
            tooltip: 'Close'.tr,
            onTap: widget.onClose,
            builder: (hover) =>
                Icon(LucideIcons.x, size: 16, color: hover ? (dark ? Tw.gray200 : Tw.gray600) : Tw.gray400),
          ),
        ]),
        const SizedBox(height: 12),
        SizedBox(
          height: 38,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: BlogTextField(
                controller: _prompt,
                style: FieldStyle.ai,
                placeholder: 'e.g. "Write an engaging intro about this topic" or "Suggest 3 key points"'.tr,
                onSubmitted: (_) => _run(),
              ),
            ),
            const SizedBox(width: 8),
            Opacity(
              opacity: canRun ? 1 : .5,
              child: Hoverable(
                onTap: canRun ? _run : null,
                builder: (hover) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: hover && canRun ? _violet700 : _violet600,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    _loading
                        ? const SpinIcon(size: 14, color: Tw.white)
                        : const Icon(LucideIcons.sparkles, size: 14, color: Tw.white),
                    const SizedBox(width: 6),
                    Text(_loading ? 'Writing…'.tr : 'Generate'.tr,
                        style: twText(14, weight: FontWeight.w600, color: Tw.white)),
                  ]),
                ),
              ),
            ),
          ]),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: twText(12, color: dark ? Tw.red400 : Tw.red500)),
        ],
        if (_result.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            constraints: const BoxConstraints(maxHeight: 192),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: dark ? Tw.darkBg : Tw.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: dark ? _violet700 : _violet200),
            ),
            child: SingleChildScrollView(
              child: SelectableText(_result, style: twText(14, color: dark ? Tw.gray200 : Tw.gray800)),
            ),
          ),
          const SizedBox(height: 8),
          Row(children: [
            smallButton('Use this'.tr, icon: LucideIcons.check, primary: true, onTap: () {
              widget.onInsert(_result);
              widget.onClose();
            }),
            const SizedBox(width: 8),
            smallButton('Use & keep editing'.tr, primary: false, onTap: () {
              widget.onInsert(_result);
              setState(() => _result = '');
              _prompt.clear();
            }),
          ]),
        ],
      ]),
    );
  }
}

// ── CreateCategoryModal (inline "New Category") ──────────────────────────────

class NewCategoryDialog extends ConsumerStatefulWidget {
  const NewCategoryDialog({super.key});

  @override
  ConsumerState<NewCategoryDialog> createState() => _NewCategoryDialogState();
}

class _NewCategoryDialogState extends ConsumerState<NewCategoryDialog> {
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _nameFocus = FocusNode();
  String _projectId = '';
  List<BlogProject> _projects = const [];
  bool _projectsLoading = false;
  bool _saving = false;
  bool _success = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _nameFocus.requestFocus();
    });
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _projectsLoading = true);
    try {
      final list = await ref.read(blogApiProvider).fetchProjects();
      if (mounted) setState(() => _projects = list);
    } catch (_) {
      if (mounted) setState(() => _projects = const []);
    } finally {
      if (mounted) setState(() => _projectsLoading = false);
    }
  }

  Future<void> _save() async {
    if (_saving || _success) return;
    void setError(String m) => setState(() => _error = m);
    if (_name.text.trim().isEmpty) return _fail(context, setError, 'Category name is required.'.tr);
    if (_projectId.isEmpty) return _fail(context, setError, 'Please select a project.'.tr);

    setState(() {
      _saving = true;
      _error = null;
    });
    setDialogBusy(context, true);
    try {
      final created = await ref.read(blogApiProvider).createCategory({
        'name': _name.text.trim(),
        'description': _description.text.trim(),
        'project_id': _projectId,
        'status': 'Published',
      });
      if (!mounted) return;
      setState(() {
        _saving = false;
        _success = true;
      });
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      if (!mounted) return;
      setDialogBusy(context, false);
      Navigator.of(context).pop(created);
      return;
    } on ApiException catch (e) {
      if (mounted) _fail(context, setError, e.message.isNotEmpty ? e.message : 'Failed to create category.'.tr);
    }
    if (!mounted) return;
    setDialogBusy(context, false);
    setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final divider = dark ? Tw.darkBorder : Tw.gray200;
    final canSave = !_saving && _name.text.trim().isNotEmpty && _projectId.isNotEmpty;
    return Container(
      width: 448,
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: Tw.shadow2xl,
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: divider))),
          child: Row(children: [
            Expanded(
              child: Text('New Category'.tr, style: twText(16, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
            ),
            BlogCloseButton(
              onTap: _saving ? null : () => Navigator.of(context).maybePop(),
              size: 16,
              padding: 6,
            ),
          ]),
        ),
        // Body
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (_error != null) ...[
                BlogErrorBox(_error!, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10)),
                const SizedBox(height: 16),
              ],
              if (_success) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: dark ? const Color(0x3314532D) : const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: dark ? const Color(0xFF166534) : const Color(0xFFBBF7D0)),
                  ),
                  child: Row(children: [
                    Icon(LucideIcons.check, size: 16, color: dark ? const Color(0xFF4ADE80) : const Color(0xFF15803D)),
                    const SizedBox(width: 8),
                    Text('Category created successfully!'.tr,
                        style: twText(14,
                            weight: FontWeight.w600, color: dark ? const Color(0xFF4ADE80) : const Color(0xFF15803D))),
                  ]),
                ),
                const SizedBox(height: 16),
              ],
              BlogLabel('Category Name'.tr, required: true),
              BlogTextField(
                controller: _name,
                focusNode: _nameFocus,
                placeholder: 'e.g. Technology, Marketing…'.tr,
                onSubmitted: (_) => _save(),
              ),
              const SizedBox(height: 16),
              BlogLabel('Description'.tr),
              BlogTextField(controller: _description, lines: 3, placeholder: 'Short description of this category…'.tr),
              const SizedBox(height: 16),
              BlogLabel('Project'.tr, required: true),
              ProjectDropdown(
                projects: _projects,
                value: _projectId,
                loading: _projectsLoading,
                onChanged: (v) => setState(() => _projectId = v),
              ),
              BlogHint('Blog posts in this category will be linked to the selected project.'.tr),
            ]),
          ),
        ),
        // Footer
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: divider))),
          child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            _FooterButton(
              label: 'Cancel'.tr,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              onTap: _saving ? null : () => Navigator.of(context).maybePop(),
            ),
            const SizedBox(width: 12),
            _FooterButton(
              primary: true,
              busy: _saving,
              icon: LucideIcons.check,
              disabledOpacity: .5,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              label: _saving ? 'Creating…'.tr : 'Create Category'.tr,
              onTap: canSave ? _save : null,
            ),
          ]),
        ),
      ]),
    );
  }
}

/// ProjectDropdown: searchable project picker.
class ProjectDropdown extends StatelessWidget {
  const ProjectDropdown({
    super.key,
    required this.projects,
    required this.value,
    required this.onChanged,
    required this.loading,
  });

  final List<BlogProject> projects;
  final String value;
  final ValueChanged<String> onChanged;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final selected = projects.where((p) => p.id == value).firstOrNull;
    return LayoutBuilder(
      builder: (context, box) => Popover(
        offset: const Offset(0, 4),
        anchor: (context, toggle, open) => Hoverable(
          onTap: toggle,
          builder: (_) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: dark ? Tw.darkBg : Tw.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: dark ? Tw.darkBorder : Tw.gray300),
              boxShadow: open ? const [BoxShadow(color: Tw.primary500, spreadRadius: 2)] : null,
            ),
            child: Row(children: [
              Expanded(
                child: Text(
                  loading ? 'Loading projects…'.tr : (selected?.name ?? 'Select a project'.tr),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: twText(14, color: selected != null ? (dark ? Tw.white : Tw.gray900) : Tw.gray400),
                ),
              ),
              AnimatedRotation(
                turns: open ? .5 : 0,
                duration: const Duration(milliseconds: 150),
                child: const Icon(LucideIcons.chevronDown, size: 16, color: Tw.gray400),
              ),
            ]),
          ),
        ),
        panel: (context, close) => SizedBox(
          width: box.maxWidth,
          child: _ProjectPanel(
            projects: projects,
            value: value,
            onPick: (id) {
              close();
              onChanged(id);
            },
          ),
        ),
      ),
    );
  }
}

class _ProjectPanel extends StatefulWidget {
  const _ProjectPanel({required this.projects, required this.value, required this.onPick});

  final List<BlogProject> projects;
  final String value;
  final ValueChanged<String> onPick;

  @override
  State<_ProjectPanel> createState() => _ProjectPanelState();
}

class _ProjectPanelState extends State<_ProjectPanel> {
  final _search = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final q = _search.text.toLowerCase();
    final filtered = widget.projects.where((p) => p.name.toLowerCase().contains(q)).toList();
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
        boxShadow: Tw.shadowXl,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: dark ? Tw.darkBorder : Tw.gray100))),
            child: Row(children: [
              const Icon(LucideIcons.search, size: 14, color: Tw.gray400),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _search,
                  focusNode: _focus,
                  style: twText(14, color: dark ? Tw.white : Tw.gray900),
                  onSubmitted: (_) {
                    if (filtered.isNotEmpty) widget.onPick(filtered.first.id);
                  },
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
            ]),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 192),
            child: filtered.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Text('No projects found'.tr, textAlign: TextAlign.center, style: twText(14, color: Tw.gray400)),
                  )
                : ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
                    for (final p in filtered)
                      Hoverable(
                        onTap: () => widget.onPick(p.id),
                        builder: (hover) {
                          final sel = p.id == widget.value;
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            color: sel
                                ? (dark ? const Color(0x4D020617) : Tw.primary50)
                                : hover
                                    ? (dark ? const Color(0x33020617) : Tw.primary50)
                                    : null,
                            child: Row(children: [
                              Expanded(
                                child: Text(p.name,
                                    style: twText(14,
                                        weight: sel ? FontWeight.w600 : null,
                                        color: sel
                                            ? (dark ? Tw.primary300 : Tw.primary700)
                                            : (dark ? Tw.gray200 : Tw.gray800))),
                              ),
                              if (sel) Icon(LucideIcons.check, size: 14, color: dark ? Tw.primary300 : Tw.primary700),
                            ]),
                          );
                        },
                      ),
                  ]),
          ),
        ]),
      ),
    );
  }
}
