import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/navigation/app_links.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/form_widgets.dart' show showToast;
import '../../core/widgets/hoverable.dart';
import '../../core/widgets/popover.dart';
import '../autopilot/settings/team/project_collaborators.dart';
import '../chat/ai_message_text.dart' show chatMonoStyle;
import '../gallery/image_gallery.dart';
import '../home/composer/builder_models.dart';
import '../projects/widgets/react_project_card.dart' show SpinIcon, Tw, TwButton, showConfirmDialog, showWoxeloDialog, twText;
import '../react_builder/builder_chrome.dart' show BuilderHeaderRow, CollapsedChatRail;
import '../react_builder/builder_preview.dart' show ViewportFrame, viewportPresets;
import '../react_builder/react_chat_panel.dart' show ChatPrefill;
import 'legal_builder_api.dart';
import 'legal_builder_session.dart';
import 'legal_chat_panel.dart';
import 'legal_edit_toolbar.dart';
import 'legal_html_format.dart';
import 'legal_page_settings.dart';
import 'legal_preview.dart';

/// Saves the downloaded page. Tests override it.
final legalFileSaverProvider = Provider<Future<void> Function(String fileName, Uint8List bytes)>(
  (ref) => (fileName, bytes) async {
    await FilePicker.saveFile(fileName: fileName, bytes: bytes, mimeType: 'text/html', dialogTitle: 'Download code'.tr);
  },
);

/// Picks an image for the document. Tests override it.
final legalImagePickerProvider = Provider<Future<GalleryImage?> Function(BuildContext context, ImageProperties? current)>(
  (ref) => (context, current) => showImageGallery(context, currentProperties: current),
);

/// legal-page-builder/[slug]/page.jsx: the legal chat on the left, the
/// document on the right, with edit mode, the code view and Page Settings.
///
/// The document's own HTML is drawn in WebView2, as the web draws it in an
/// iframe; see legal_preview.dart. The web page has no publish button, so
/// neither has this.
class LegalPageBuilderScreen extends ConsumerStatefulWidget {
  const LegalPageBuilderScreen({super.key, required this.slug, this.type, this.fromTemplate = false});

  final String slug;

  /// `?type=`.
  final String? type;

  /// `?fromTemplate=1`: just created from a template, so the chat opens with a
  /// success message, saved to the project once.
  final bool fromTemplate;

  @override
  ConsumerState<LegalPageBuilderScreen> createState() => _LegalPageBuilderScreenState();
}

class _LegalPageBuilderScreenState extends ConsumerState<LegalPageBuilderScreen> {
  late LegalBuilderSession _session;
  final _bridge = LegalPreviewBridge();

  bool _chatCollapsed = false;
  bool _showCode = false;
  bool _copied = false;
  String _viewport = 'desktop';
  bool _settingsOpen = false;
  ChatPrefill? _prefill;

  bool _editMode = false;
  LegalSelection? _selection;
  bool _unsaved = false;
  bool _saving = false;

  bool _previewLoading = true;
  Timer? _previewTimer;
  Timer? _copyTimer;
  LegalPreviewRequest? _drawn;

  /// What the last build drew, so typing out a reply doesn't redraw the page.
  Object? _seen;

  // The rendered documents, kept until the document or the mode changes.
  LegalPageData? _renderedFrom;
  String _previewHtml = '';
  bool _previewEdit = false;
  LegalPageData? _documentFrom;
  String _document = '';
  String? _formatted;

  @override
  void initState() {
    super.initState();
    _bridge
      ..onDirty = () {
        if (mounted && _editMode && !_unsaved) setState(() => _unsaved = true);
      }
      ..onSelect = (s) {
        if (mounted && _editMode) setState(() => _selection = s);
      };
    _start();
  }

  void _start() {
    final prompt = ref.read(pendingLegalPromptProvider);
    if (prompt != null) {
      // Read once; a provider can't change while the tree builds.
      final pending = ref.read(pendingLegalPromptProvider.notifier);
      unawaited(Future.microtask(pending.take));
    }
    _session = LegalBuilderSession(
      api: ref.read(legalBuilderApiProvider),
      slug: widget.slug,
      type: widget.type,
      pendingPrompt: prompt,
      fromTemplate: widget.fromTemplate,
    )
      ..currentModel = (() => mounted ? ref.read(builderModelProvider) : '')
      ..addListener(_onSession);
    unawaited(_session.load());
  }

  void _onSession() {
    final now = (_session.data, _session.loading, _session.pageError, _session.isGeneratingPage, _session.previewKey);
    if (!mounted || now == _seen) return;
    setState(() => _seen = now);
  }

  @override
  void didUpdateWidget(LegalPageBuilderScreen old) {
    super.didUpdateWidget(old);
    if (old.slug == widget.slug) return;
    _session
      ..removeListener(_onSession)
      ..dispose();
    _leaveEditing();
    _editMode = _showCode = _settingsOpen = false;
    _drawn = null;
    _start();
  }

  @override
  void dispose() {
    _previewTimer?.cancel();
    _copyTimer?.cancel();
    _bridge
      ..onDirty = null
      ..onSelect = null;
    _session
      ..removeListener(_onSession)
      ..dispose();
    super.dispose();
  }

  void _toast(String message, {bool error = false}) {
    if (mounted && message.isNotEmpty) showToast(context, message, error: error);
  }

  // ── The document ─────────────────────────────────────────────────────────

  String _render(LegalPageData d, {bool editMode = false}) => renderLegalPageHtml(
        htmlContent: d.htmlContent,
        title: d.title.isNotEmpty ? d.title : (d.type.isNotEmpty ? d.type : 'Legal Document'),
        customCss: d.customCss,
        customJs: d.customJs,
        editMode: editMode,
      );

  /// `fullDocument`: the standalone page behind the code view, Copy and Download.
  String get _fullDocument {
    if (!identical(_documentFrom, _session.data)) {
      _documentFrom = _session.data;
      _document = _render(_session.data);
      _formatted = null;
    }
    return _document;
  }

  LegalPreviewRequest _previewRequest() {
    if (!identical(_renderedFrom, _session.data) || _previewEdit != _editMode) {
      _renderedFrom = _session.data;
      _previewEdit = _editMode;
      _previewHtml = _render(_session.data, editMode: _editMode);
    }
    final request = LegalPreviewRequest(html: _previewHtml, editMode: _editMode, revision: _session.previewKey);
    if (request != _drawn) {
      // A fresh page: the old selection is gone, and the cover stays up for
      // the web's second and a half.
      _drawn = request;
      _selection = null;
      _previewLoading = true;
      _previewTimer?.cancel();
      _previewTimer = Timer(const Duration(milliseconds: 1500), () {
        if (mounted) setState(() => _previewLoading = false);
      });
    }
    return request;
  }

  // ── Header actions ───────────────────────────────────────────────────────

  Future<void> _copyCode() async {
    await Clipboard.setData(ClipboardData(text: _fullDocument));
    if (!mounted) return;
    setState(() => _copied = true);
    _copyTimer?.cancel();
    _copyTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  Future<void> _download() async {
    final d = _session.data;
    final name = d.slug.isNotEmpty ? d.slug : (d.type.isNotEmpty ? d.type : 'legal-page');
    try {
      await ref.read(legalFileSaverProvider)('$name.html', utf8.encode(_fullDocument));
    } catch (e) {
      _toast('$e', error: true);
    }
  }

  void _back() {
    if (!_session.isGeneratingPage) return _leave();
    unawaited(showConfirmDialog(
      context,
      title: 'Leave this page?'.tr,
      message: 'Your document is still being written. Are you sure you want to leave? You can continue later.'.tr,
      confirmLabel: 'Leave'.tr,
      cancelLabel: 'Stay'.tr,
      onConfirm: () async {},
    ).then((leave) {
      if (leave && mounted) _leave();
    }));
  }

  void _leave() => context.canPop() ? context.pop() : context.go('/new-project');

  // ── Edit mode ────────────────────────────────────────────────────────────

  void _leaveEditing() {
    _unsaved = false;
    _selection = null;
  }

  void _toggleEdit() => setState(() {
        _editMode = !_editMode;
        if (!_editMode) _leaveEditing();
      });

  /// Runs something on the drawn page, which can go away under the call.
  Future<void> _onPage(Future<void> Function(LegalPreviewEditor editor) run) async {
    final editor = _bridge.editor;
    if (editor == null) return;
    try {
      await run(editor);
    } catch (e) {
      debugPrint('[legal-edit] $e');
    }
  }

  /// dismissSelection.
  void _closeEditor() {
    if (_selection == null) return;
    setState(() => _selection = null);
    unawaited(_onPage((e) => e.dismiss()));
  }

  /// handleSaveChanges.
  Future<void> _save() async {
    if (!_unsaved || _saving) return;
    final editor = _bridge.editor;
    if (editor == null) return;
    final session = _session;
    final data = session.data;
    if (data.slug.isEmpty) {
      _toast('This document has no slug to save against.'.tr, error: true);
      return;
    }
    setState(() => _saving = true);
    String? body;
    LegalSaveResult result;
    try {
      body = await editor.serialize(data.customJs);
      result = body == null
          ? LegalSaveResult(success: false, error: 'Failed to save changes.'.tr)
          : await session.api.savePage(
              slug: data.slug,
              pageName: data.name.isNotEmpty ? data.name : (data.title.isNotEmpty ? data.title : 'Untitled'),
              htmlContent: body,
              customCss: data.customCss,
              customJs: data.customJs,
            );
    } catch (e) {
      result = LegalSaveResult(success: false, error: extractLegalError(e, 'Failed to save changes.'.tr).message);
    }
    if (!mounted || !identical(session, _session)) return;
    setState(() => _saving = false);

    if (!result.success || body == null) {
      // The edit stays pending: nothing reads as saved when it wasn't stored.
      _closeEditor();
      _toast([result.error ?? 'Failed to save changes.'.tr, ...result.details].join('\n'), error: true);
      return;
    }
    setState(_leaveEditing);
    session.applySavedBody(body);
    _toast(result.unverified
        ? "Changes sent. Couldn't confirm the save — reload to check it stuck.".tr
        : 'Changes saved.'.tr);
  }

  /// handleInsertImage + handleImageUpload: changes the selected image or
  /// video, or adds one after the selected element.
  Future<void> _insertImage() async {
    final target = _selection;
    if (target == null) return;
    final media = target.media;
    _closeEditor();
    final picked = await ref.read(legalImagePickerProvider)(
      context,
      media == null
          ? null
          : ImageProperties(
              url: media['url'] ?? '',
              alt: media['alt'] ?? '',
              width: media['width'] ?? 'auto',
              height: media['height'] ?? 'auto',
              align: media['align'] ?? 'center',
            ),
    );
    if (picked == null || !mounted) return;
    final props = picked is GalleryImageWithProperties ? picked.properties : null;
    await _onPage((e) => e.placeMedia(
          target.id,
          {
            'url': picked.url,
            'alt': picked.alt,
            'width': props?.width ?? 'auto',
            'height': props?.height ?? 'auto',
            'align': props?.align ?? 'center',
          },
          edit: media != null,
        ));
  }

  /// convertToLink, whose `window.prompt('Enter URL')` is a dialog here.
  Future<void> _link() async {
    final url = await showWoxeloDialog<String>(context, builder: (_) => const _UrlDialog());
    if (url == null || url.isEmpty) return;
    await _onPage((e) => e.modify('link', url));
  }

  // ── Page ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final page = dark ? AppColors.darkPage : Tw.gray50;
    if (_session.loading) {
      return Scaffold(
        backgroundColor: page,
        body: _message(
          dark,
          const SpinIcon(size: 48, color: Tw.primary600),
          'Loading legal page...'.tr,
          'Please wait'.tr,
        ),
      );
    }
    if (_session.pageError != null) {
      return Scaffold(
        backgroundColor: page,
        body: _message(
          dark,
          const Icon(LucideIcons.x, size: 48, color: Tw.red600),
          'Failed to load legal page'.tr,
          _session.pageError!,
          action: TwButton(
            onTap: () => unawaited(AppLinks.open(context, '/legal-pages-interface')),
            color: Tw.primary600,
            hoverColor: Tw.primary700,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text('Back to Legal Pages'.tr, style: twText(16, color: Tw.white)),
          ),
        ),
      );
    }

    final data = _session.data;
    return Scaffold(
      backgroundColor: page,
      body: Stack(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          LegalChatPanel(
            session: _session,
            collapsed: _chatCollapsed,
            onCollapse: () => setState(() => _chatCollapsed = true),
            onBack: _back,
            onNotify: (m) => _toast(m, error: true),
            prefill: _prefill,
          ),
          CollapsedChatRail(collapsed: _chatCollapsed, onExpand: () => setState(() => _chatCollapsed = false)),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _header(dark, data),
              Expanded(
                child: ColoredBox(
                  color: dark ? AppColors.darkPage : Tw.white,
                  child: _showCode ? _codeView(dark) : (data.htmlContent.isEmpty ? _empty(dark) : _preview(dark)),
                ),
              ),
            ]),
          ),
        ]),
        Positioned.fill(
          child: LegalSettingsDrawer(
            open: _settingsOpen,
            onClose: () => setState(() => _settingsOpen = false),
            data: data,
            onSendToChat: (prompt) => setState(() {
              _prefill = ChatPrefill(prompt);
              _settingsOpen = false;
            }),
            onToast: _toast,
            onVersionRestored: () {
              // The edit in progress belongs to the version just replaced.
              setState(_leaveEditing);
              unawaited(_session.load(force: true));
            },
          ),
        ),
      ]),
    );
  }

  Widget _message(bool dark, Widget icon, String title, String text, {Widget? action}) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 448),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              icon,
              const SizedBox(height: 16),
              Text(title,
                  textAlign: TextAlign.center,
                  style: twText(18, weight: FontWeight.w500, color: dark ? Tw.white : Tw.gray900)),
              const SizedBox(height: 8),
              Text(text, textAlign: TextAlign.center, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
              if (action != null) ...[const SizedBox(height: 16), action],
            ]),
          ),
        ),
      );

  Widget _header(bool dark, LegalPageData data) {
    final hasDocument = data.htmlContent.isNotEmpty;
    final hasProject = data.projectId != null;
    return BuilderHeaderRow(
      left: [
        if (hasDocument && !_showCode) ...[
          _ViewportPicker(value: _viewport, onChanged: (v) => setState(() => _viewport = v)),
          const SizedBox(width: 8),
          Text('Edit Mode'.tr, style: twText(14, weight: FontWeight.w500, color: dark ? Tw.white : Tw.gray900)),
          _EditSwitch(on: _editMode, onTap: _toggleEdit),
          if (_editMode) _saveButton(dark),
        ],
      ],
      right: [
        if (MediaQuery.sizeOf(context).width >= 1400) const ProjectCollaborators(),
        TwButton(
          onTap: hasProject ? () => setState(() => _settingsOpen = true) : null,
          tooltip: hasProject ? 'Page settings'.tr : 'Available once the document is saved'.tr,
          color: Tw.primary600,
          hoverColor: Tw.primary700,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(LucideIcons.settings, size: 16, color: Tw.white),
            const SizedBox(width: 8),
            Text('Page Settings'.tr, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
          ]),
        ),
        if (hasDocument) _actionMenu(dark, data),
      ],
    );
  }

  Widget _saveButton(bool dark) {
    final on = _unsaved && !_saving;
    final fg = on ? Tw.white : (dark ? Tw.gray500 : Tw.gray400);
    return TwButton(
      onTap: on ? () => unawaited(_save()) : null,
      disabledOpacity: 1,
      color: on ? const Color(0xFF16A34A) : (dark ? Tw.gray700 : Tw.gray200),
      hoverColor: const Color(0xFF15803D),
      border: dark ? AppColors.darkBorder : Tw.gray200,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        _saving ? SpinIcon(size: 16, color: fg) : Icon(LucideIcons.save, size: 16, color: fg),
        const SizedBox(width: 8),
        Text(_saving ? 'Saving…'.tr : 'Save Changes'.tr, style: twText(14, weight: FontWeight.w500, color: fg)),
      ]),
    );
  }

  /// ActionMenu.jsx with this page's items.
  Widget _actionMenu(bool dark, LegalPageData data) => Popover(
        targetAnchor: Alignment.bottomRight,
        followerAnchor: Alignment.topRight,
        offset: const Offset(0, 4),
        anchor: (context, toggle, open) => Semantics(
          button: true,
          label: 'Action'.tr,
          child: Hoverable(
            onTap: toggle,
            builder: (h) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: h ? const [Tw.primary700, Tw.blue700] : const [Tw.primary600, Color(0xFF2563EB)]),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(LucideIcons.zap, size: 16, color: Tw.white),
                const SizedBox(width: 8),
                Text('Action'.tr, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
                const SizedBox(width: 8),
                AnimatedRotation(
                  turns: open ? .5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: const Icon(LucideIcons.chevronDown, size: 14, color: Tw.white),
                ),
              ]),
            ),
          ),
        ),
        panel: (_, close) => _MenuCard(width: 240, children: [
          // Stays open to say "Copied!".
          _MenuRow(
            icon: _copied ? LucideIcons.check : LucideIcons.copy,
            label: _copied ? 'Copied!'.tr : 'Copy code'.tr,
            onTap: () => unawaited(_copyCode()),
          ),
          _MenuRow(
            icon: LucideIcons.download,
            label: 'Download code'.tr,
            onTap: () {
              close();
              unawaited(_download());
            },
          ),
          _MenuRow(
            icon: LucideIcons.code,
            label: _showCode ? 'Hide code'.tr : 'Show code'.tr,
            onTap: () {
              close();
              setState(() {
                _showCode = !_showCode;
                // The preview goes away with the code view and is drawn anew.
                _drawn = null;
                _selection = null;
              });
            },
          ),
          Divider(height: 9, thickness: 1, color: dark ? AppColors.darkBorder : Tw.gray200),
          _MenuRow(
            icon: LucideIcons.circleHelp,
            label: 'Community and Support'.tr,
            onTap: () {
              close();
              final id = data.projectId;
              unawaited(AppLinks.open(
                context,
                id == null ? '/community-and-support' : '/community-and-support?project=${Uri.encodeComponent('$id')}',
              ));
            },
          ),
        ]),
      );

  // ── Preview area ─────────────────────────────────────────────────────────

  Widget _codeView(bool dark) {
    final document = _fullDocument;
    final code = _session.data.htmlContent.isEmpty ? '' : (_formatted ??= formatLegalHtml(document));
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: dark ? AppColors.darkCard : Tw.gray100, borderRadius: BorderRadius.circular(8)),
        child: SelectableText(code, style: chatMonoStyle(twText(12, color: dark ? Tw.gray200 : Tw.gray800))),
      ),
    );
  }

  Widget _empty(bool dark) {
    final fg = dark ? Tw.gray400 : Tw.gray500;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Opacity(opacity: .5, child: Icon(LucideIcons.code, size: 64, color: fg)),
          const SizedBox(height: 16),
          Text('No content yet'.tr, textAlign: TextAlign.center, style: twText(18, weight: FontWeight.w500, color: fg)),
          const SizedBox(height: 8),
          Text('Start chatting to generate your legal document'.tr,
              textAlign: TextAlign.center, style: twText(14, color: fg)),
        ]),
      ),
    );
  }

  Widget _preview(bool dark) {
    final surface = ref.watch(legalPreviewSurfaceProvider);
    final request = _previewRequest();
    final selection = _selection;
    final preset = viewportPresets.firstWhere((p) => p.id == _viewport).width;
    return LayoutBuilder(
      builder: (context, box) {
        // Where the page sits when the size picker narrows it.
        final inset = preset == null ? 0.0 : max(0.0, (box.maxWidth - preset) / 2);
        return Stack(fit: StackFit.expand, children: [
          ViewportFrame(
            preset: _viewport,
            child: Builder(builder: (context) => surface(context, request, _bridge)),
          ),
          if (_editMode) Positioned(top: 16, left: 16, right: 16, child: IgnorePointer(child: _hint(dark))),
          if (_editMode && selection != null)
            CustomSingleChildLayout(
              delegate: LegalToolbarPlacement(selection.rect.translate(inset, 0)),
              child: LegalEditToolbar(
                selection: selection,
                onModify: (op, [value]) => unawaited(_onPage((e) => e.modify(op, value))),
                onInsertImage: () => unawaited(_insertImage()),
                onLink: () => unawaited(_link()),
                onClose: _closeEditor,
              ),
            ),
          if (_session.isGeneratingPage)
            _cover(dark, 'Generating Document'.tr, 'Please wait...'.tr)
          else if (_previewLoading)
            _cover(dark, 'Loading preview'.tr, 'Hold on...'.tr),
        ]);
      },
    );
  }

  Widget _hint(bool dark) {
    final fg = dark ? const Color(0xFFA5B4FC) : const Color(0xFF4338CA);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1E1B4B) : const Color(0xFFEEF2FF),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: dark ? const Color(0xFF3730A3) : const Color(0xFFC7D2FE)),
        boxShadow: Tw.shadowSm,
      ),
      child: Row(children: [
        Icon(LucideIcons.lightbulb, size: 14, color: fg),
        const SizedBox(width: 6),
        Expanded(
          child: Text('Double-click any text to edit it directly. A formatting toolbar will appear.'.tr, style: twText(12, color: fg)),
        ),
      ]),
    );
  }

  Widget _cover(bool dark, String title, String text) => ColoredBox(
        color: const Color(0x80000000),
        child: Center(
          child: Container(
            constraints: const BoxConstraints(minWidth: 280),
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: dark ? AppColors.darkCard : Tw.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: Tw.shadow2xl,
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const SizedBox(width: 64, height: 64, child: CircularProgressIndicator(strokeWidth: 4, color: Tw.primary600)),
              const SizedBox(height: 16),
              Text(title, style: twText(18, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
              const SizedBox(height: 4),
              Text(text, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
            ]),
          ),
        ),
      );
}

/// The Edit Mode switch.
class _EditSwitch extends StatelessWidget {
  const _EditSwitch({required this.on, required this.onTap});

  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        toggled: on,
        label: 'Edit Mode'.tr,
        child: Hoverable(
          onTap: onTap,
          builder: (_) => AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 44,
            height: 24,
            padding: const EdgeInsets.all(2),
            alignment: on ? Alignment.centerRight : Alignment.centerLeft,
            decoration: BoxDecoration(
              color: on ? const Color(0xFF4F46E5) : (context.isDark ? Tw.gray600 : Tw.gray300),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Container(
              width: 20,
              height: 20,
              decoration: const BoxDecoration(color: Tw.white, shape: BoxShape.circle),
            ),
          ),
        ),
      );
}

/// builder-preview/ViewportPicker.jsx.
class _ViewportPicker extends StatelessWidget {
  const _ViewportPicker({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final active = viewportPresets.firstWhere((p) => p.id == value, orElse: () => viewportPresets.first);
    return Popover(
      offset: const Offset(0, 6),
      anchor: (context, toggle, open) => TwButton(
        onTap: toggle,
        tooltip: 'Choose the preview size'.tr,
        height: 36,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        color: dark ? AppColors.darkCard : Tw.white,
        hoverColor: dark ? Tw.gray800 : Tw.gray50,
        border: dark ? AppColors.darkBorder : Tw.gray200,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(active.icon, size: 16, color: dark ? Tw.gray400 : Tw.gray500),
          const SizedBox(width: 8),
          Text('Preview'.tr, style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray200 : Tw.gray700)),
          const SizedBox(width: 8),
          AnimatedRotation(
            turns: open ? .5 : 0,
            duration: const Duration(milliseconds: 200),
            child: const Icon(LucideIcons.chevronDown, size: 14, color: Tw.gray400),
          ),
        ]),
      ),
      panel: (context, close) => _MenuCard(width: 200, children: [
        for (final p in viewportPresets)
          _MenuRow(
            icon: p.icon,
            label: p.label.tr,
            detail: p.description.tr,
            chosen: p.id == active.id,
            onTap: () {
              close();
              onChanged(p.id);
            },
          ),
      ]),
    );
  }
}

class _MenuCard extends StatelessWidget {
  const _MenuCard({required this.width, required this.children});

  final double width;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: dark ? AppColors.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
        boxShadow: Tw.shadowXl,
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label, required this.onTap, this.detail, this.chosen = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? detail;
  final bool chosen;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: onTap,
      builder: (h) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        color: chosen ? (dark ? Tw.gray800 : Tw.gray100) : (h ? (dark ? Tw.gray800 : Tw.gray50) : null),
        child: Row(children: [
          Icon(icon, size: 16, color: dark ? Tw.gray400 : Tw.gray500),
          const SizedBox(width: 10),
          Expanded(
            child: Text(label,
                overflow: TextOverflow.ellipsis,
                style: twText(14,
                    weight: chosen ? FontWeight.w500 : FontWeight.w400, color: dark ? Tw.gray300 : Tw.gray700)),
          ),
          if (detail != null) Text(detail!, style: twText(11, color: Tw.gray400)),
          if (chosen) ...[const SizedBox(width: 6), const Icon(LucideIcons.check, size: 14, color: Tw.primary600)],
        ]),
      ),
    );
  }
}

class _UrlDialog extends StatefulWidget {
  const _UrlDialog();

  @override
  State<_UrlDialog> createState() => _UrlDialogState();
}

class _UrlDialogState extends State<_UrlDialog> {
  final _url = TextEditingController();

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  void _done() => Navigator.of(context).pop(_url.text.trim());

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      width: 420,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: dark ? Tw.gray900 : Tw.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dark ? Tw.gray800 : Tw.gray200),
        boxShadow: Tw.shadow2xl,
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Enter URL'.tr, style: twText(16, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
        const SizedBox(height: 12),
        TextField(
          controller: _url,
          autofocus: true,
          style: twText(14, color: dark ? Tw.white : Tw.gray900),
          onSubmitted: (_) => _done(),
        ),
        const SizedBox(height: 16),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TwButton(
            onTap: () => Navigator.of(context).pop(),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            hoverColor: dark ? Tw.gray800 : Tw.gray100,
            child: Text('Cancel'.tr, style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700)),
          ),
          const SizedBox(width: 8),
          TwButton(
            onTap: _done,
            color: Tw.primary600,
            hoverColor: Tw.primary700,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text('OK'.tr, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
          ),
        ]),
      ]),
    );
  }
}
