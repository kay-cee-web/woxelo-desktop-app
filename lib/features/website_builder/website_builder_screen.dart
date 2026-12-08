import 'dart:async';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/navigation/app_links.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/form_widgets.dart' show showToast;
import '../../core/widgets/hoverable.dart';
import '../../core/widgets/popover.dart';
import '../autopilot/settings/team/project_collaborators.dart';
import '../gallery/image_gallery.dart';
import '../home/composer/builder_models.dart';
import '../legal_builder/legal_builder_api.dart' show stripStyleTags;
import '../legal_builder/legal_edit_toolbar.dart';
import '../projects/widgets/react_project_card.dart' show SpinIcon, Tw, TwButton, showConfirmDialog, showWoxeloDialog, twText;
import '../react_builder/builder_chrome.dart' show BuilderHeaderRow, BuilderLoader, CollapsedChatRail;
import '../react_builder/builder_preview.dart' show ViewportFrame, viewportPresets;
import '../react_builder/react_chat_panel.dart' show ChatPrefill;
import 'settings/delete_site_dialog.dart';
import 'settings/website_settings_drawer.dart';
import 'website_builder_api.dart';
import 'website_builder_session.dart';
import 'website_chat_panel.dart';
import 'website_dialogs.dart';
import 'website_page_html.dart';
import 'website_preview.dart';
import 'website_settings_bindings.dart';
import 'website_zip.dart';

/// Saves the downloaded ZIP. Tests override it.
final websiteFileSaverProvider = Provider<Future<void> Function(String fileName, Uint8List bytes)>(
  (ref) => (fileName, bytes) async {
    await FilePicker.saveFile(
        fileName: fileName, bytes: bytes, mimeType: 'application/zip', dialogTitle: 'Download ZIP'.tr);
  },
);

/// Picks an image for the page. Tests override it.
final websiteImagePickerProvider = Provider<Future<GalleryImage?> Function(BuildContext context, ImageProperties? current)>(
  (ref) => (context, current) => showImageGallery(context, currentProperties: current),
);

/// Opens a live address. Tests override it.
final websiteLinkOpenerProvider = Provider<Future<void> Function(String url)>(
  (ref) => (url) async => AppLinks.openExternal(url),
);

/// "Build website" is off the web's menu ("Hidden for now") with everything
/// behind it still working. The same switch here.
final websiteBuildActionProvider = Provider<bool>((ref) => false);

/// website-builder-mode/page.jsx: the chat on the left, the site's pages on the
/// right, with visual editing, Site Settings and the Quick Actions menu.
///
/// The web's code view is off its menu, so there is none here either.
class WebsiteBuilderScreen extends ConsumerStatefulWidget {
  const WebsiteBuilderScreen({super.key, required this.slug, this.type, this.isNew = false});

  final String slug;

  /// `?type=`: the project type, 'website' for nearly every one.
  final String? type;

  /// `&new=1`: just created, so the chat opens with a success message, saved
  /// to the project once.
  final bool isNew;

  @override
  ConsumerState<WebsiteBuilderScreen> createState() => _WebsiteBuilderScreenState();
}

class _WebsiteBuilderScreenState extends ConsumerState<WebsiteBuilderScreen> {
  late WebsiteBuilderSession _session;
  bool _chatCollapsed = false;
  bool _settingsOpen = false;
  bool _copied = false;
  bool _zipping = false;
  String _viewport = 'desktop';
  ChatPrefill? _prefill;
  Timer? _copyTimer;
  final _surface = GlobalKey();

  /// What the last build showed, so typing out a reply doesn't rebuild it all.
  Object? _seen;

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _start() {
    final prompt = ref.read(pendingWebsitePromptProvider);
    if (prompt != null) {
      // Read once; a provider can't change while the tree builds.
      final pending = ref.read(pendingWebsitePromptProvider.notifier);
      unawaited(Future.microtask(pending.take));
    }
    _session = WebsiteBuilderSession(
      api: ref.read(websiteBuilderApiProvider),
      slug: widget.slug,
      type: widget.type ?? '',
      pendingPrompt: prompt,
      isNew: widget.isNew,
    )
      ..currentModel = (() => mounted ? ref.read(builderModelProvider) : '')
      ..notify = _toast
      ..addListener(_onSession);
    _session.bridge.onLink = _onLink;
    unawaited(_session.load());
  }

  void _stop() => _session
    ..removeListener(_onSession)
    ..dispose();

  void _onSession() {
    final s = _session;
    final now = (
      (s.loaded, s.projectError, s.preview, s.previewLoading, s.selectedPageName, s.pages, s.name, s.websiteSlug),
      (s.editMode, s.openingEditor, s.selection, s.hasUnsavedChanges, s.isSaving, s.autosaveStatus, s.isTyping, s.isGenerating),
      (s.isPublished, s.isPublishing, s.isOptimizingSeo, s.isViewLiveLoading, s.isDeletingSite, s.isApplying, s.isFetching),
      (s.websiteUrl, s.tempName, s.projectId),
    );
    if (!mounted || now == _seen) return;
    setState(() => _seen = now);
  }

  @override
  void didUpdateWidget(WebsiteBuilderScreen old) {
    super.didUpdateWidget(old);
    if (old.slug == widget.slug && old.type == widget.type) return;
    _stop();
    _settingsOpen = false;
    _start();
  }

  @override
  void dispose() {
    _copyTimer?.cancel();
    _stop();
    super.dispose();
  }

  void _toast(String message, {bool error = false}) {
    if (mounted && message.isNotEmpty) showToast(context, message, error: error);
  }

  // ── Leaving an edit ──────────────────────────────────────────────────────

  /// Runs [then], asking first when an edit isn't saved yet. The web asks only
  /// on its way to another route, and drops the edit without a word when the
  /// page or edit mode is switched.
  void _losingEdits(VoidCallback then) {
    if (!_session.hasUnsavedChanges) return then();
    unawaited(showConfirmDialog(
      context,
      title: 'Unsaved changes'.tr,
      message: 'You have unsaved changes. Are you sure you want to leave this page?'.tr,
      confirmLabel: 'Leave'.tr,
      cancelLabel: 'Stay'.tr,
      onConfirm: () async {},
    ).then((leave) {
      if (leave && mounted) then();
    }));
  }

  /// useLeaveGuard: asks only while a reply is being written (or, here, while
  /// an edit isn't saved).
  void _back() {
    if (!_session.isTyping) return _losingEdits(_leave);
    unawaited(showConfirmDialog(
      context,
      title: 'Leave this page?'.tr,
      message: 'Your work is still in progress. Are you sure you want to leave? You can continue later.'.tr,
      confirmLabel: 'Leave'.tr,
      cancelLabel: 'Stay'.tr,
      onConfirm: () async {},
    ).then((leave) {
      if (leave && mounted) _leave();
    }));
  }

  void _leave([String fallback = '/new-project']) => context.canPop() ? context.pop() : context.go(fallback);

  void _selectPage(String name) => _losingEdits(() => unawaited(_session.selectPage(name)));

  void _toggleEdit() {
    if (_session.isSaving) return;
    _session.editMode ? _losingEdits(_session.stopEditing) : unawaited(_session.startEditing());
  }

  /// handleLinkClick: a link to a page of this site shows that page; anything
  /// else opens in the browser, once the site is live. The preview stays put.
  void _onLink(String href) {
    final s = _session;
    if (!mounted || s.editMode) return;
    final page = findPageByHref(href, s.pageNames);
    if (page != null) return unawaited(s.selectPage(page));
    if (!s.isPublished || s.websiteUrl.isEmpty) return;
    unawaited(ref.read(websiteLinkOpenerProvider)(liveLinkFor(href, s.websiteUrl)));
  }

  // ── Quick Actions ────────────────────────────────────────────────────────

  Future<void> _copyCode() async {
    final s = _session;
    final page = s.pages.where((p) => p.named(s.selectedPageName)).firstOrNull ?? s.currentPage;
    if (page == null) return;
    await Clipboard.setData(ClipboardData(text: stripStyleTags(page.htmlcode)));
    if (!mounted) return;
    setState(() => _copied = true);
    _copyTimer?.cancel();
    _copyTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  /// handleDownloadZip. Pages only known by name are read first; the web puts
  /// them in the ZIP empty.
  Future<void> _downloadZip() async {
    if (_zipping) return;
    if (_session.pages.isEmpty) return _toast('No pages to download yet.'.tr, error: true);
    setState(() => _zipping = true);
    try {
      final bytes = buildStoredZip(websiteZipFiles(await _session.wholePages()));
      if (!mounted) return;
      final name = _session.websiteSlug.isEmpty ? 'website' : _session.websiteSlug;
      await ref.read(websiteFileSaverProvider)('$name.zip', bytes);
    } catch (e) {
      debugPrint('Download ZIP error: $e');
      _toast('Failed to build the ZIP. Please try again.'.tr, error: true);
    } finally {
      if (mounted) setState(() => _zipping = false);
    }
  }

  Future<void> _viewLive() async {
    final open = ref.read(websiteLinkOpenerProvider);
    final url = await _session.liveUrl();
    if (url != null) await open(url);
  }

  Future<bool> _apply(
    String mode,
    List<Map<String, dynamic>> pages,
    List<({String from, String to})> renames,
    Map? site,
    void Function(String label) progress,
  ) =>
      _session.applyPages(mode, pages, renames, site, onProgress: progress);

  void _clone() => _losingEdits(() => unawaited(showCloneWebsiteDialog(
        context,
        existingPages: _session.pageNames,
        onApply: _apply,
        onError: (m) => _toast(m, error: true),
      )));

  void _buildWebsite() => _losingEdits(() => unawaited(showBuildWebsiteDialog(
        context,
        websiteName: _session.name,
        existingPages: _session.pageNames,
        onApply: _apply,
        onError: (m) => _toast(m, error: true),
      )));

  Future<void> _deletePage() async {
    final message = await showDeletePageDialog(
      context,
      pages: _session.pageNames,
      currentPage: _session.selectedPageName,
      onDelete: _session.deletePage,
    );
    if (message != null) _toast(message);
  }

  Future<void> _deleteSite() async {
    final session = _session;
    final gone = await showDeleteSiteDialog(
      context,
      siteName: session.name,
      onDelete: () async {
        try {
          await session.deleteSite();
          return null;
        } on ApiException catch (e) {
          return e.message;
        }
      },
    );
    if (!gone || !mounted) return;
    setState(() => _settingsOpen = false);
    _leave('/all-projects');
  }

  // ── Site Settings ────────────────────────────────────────────────────────

  /// The pending edit is saved first: a version restored from the drawer must
  /// not be written over, and publishing should carry the edit.
  Future<void> _openSettings() async {
    await _session.flushEdits();
    if (!mounted) return;
    _session.autosavePaused = true;
    _session.closeEditor();
    setState(() => _settingsOpen = true);
  }

  void _closeSettings() {
    _session.autosavePaused = false;
    if (mounted) setState(() => _settingsOpen = false);
  }

  WebsiteSettingsBindings _bindings() {
    final s = _session;
    return WebsiteSettingsBindings(
      slug: s.websiteSlug,
      projectId: s.projectId,
      websiteId: s.websiteItemId,
      siteName: s.name,
      tempName: s.tempName,
      websiteUrl: s.websiteUrl,
      projectType: s.contentType.isEmpty ? '—' : s.contentType,
      builderKind: s.builderKind,
      pages: [for (final p in s.pages) p.toMap()],
      isPublished: s.isPublished,
      isPublishing: s.isPublishing,
      canPublish: s.canPublish,
      publishBlockedReason: s.publishBlockedReason,
      isDeleting: s.isDeletingSite,
      canDelete: s.canDeleteSite,
      deleteBlockedReason: s.deleteBlockedReason,
      isViewLiveLoading: s.isViewLiveLoading,
      isOptimizing: s.isOptimizingSeo,
      canOptimize: s.websiteUrl.isNotEmpty,
      notify: _toast,
      close: _closeSettings,
      sendToChat: (text) {
        if (text.isEmpty) return;
        setState(() {
          _prefill = ChatPrefill(text);
          _chatCollapsed = false;
        });
        _closeSettings();
      },
      onPublishToggle: () {
        if (s.canPublish) unawaited(s.togglePublish());
      },
      onDeleteSite: () {
        if (s.canDeleteSite) unawaited(_deleteSite());
      },
      onViewLive: () => unawaited(_viewLive()),
      onUrlUpdated: s.urlUpdated,
      onVersionRestored: () => unawaited(s.versionRestored()),
      onOptimizeWithAi: () => unawaited(s.optimizeSeo()),
    );
  }

  // ── The editing toolbar ──────────────────────────────────────────────────

  /// handleInsertImage + handleImageUpload.
  Future<void> _insertImage() async {
    final session = _session;
    final target = session.selection;
    if (target == null) return;
    final media = target.media;
    final draw = session.preview;
    session.closeEditor();
    final picked = await ref.read(websiteImagePickerProvider)(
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
    if (picked == null || !mounted || !identical(draw, session.preview)) return;
    final props = picked is GalleryImageWithProperties ? picked.properties : null;
    await session.onPage((e) => e.placeMedia(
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

  Future<void> _link() async {
    final url = await showWoxeloDialog<String>(context, builder: (_) => const _UrlDialog());
    if (url != null && url.isNotEmpty) await _session.onPage((e) => e.modify('link', url));
  }

  // ── Page ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final s = _session;
    final background = dark ? AppColors.darkPage : Tw.gray50;
    if (s.projectError != null && !s.loaded) {
      return Scaffold(
        backgroundColor: background,
        body: _message(dark, [
          const Icon(LucideIcons.x, size: 48, color: Tw.red600),
          const SizedBox(height: 16),
          Text(s.projectError!, textAlign: TextAlign.center, style: twText(18, color: Tw.red500)),
          const SizedBox(height: 16),
          // A deleted or missing project lands here: the useful next step is a new one.
          TwButton(
            onTap: () => context.go('/new-project'),
            color: Tw.primary600,
            hoverColor: Tw.primary700,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Text('Create again'.tr, style: twText(16, color: Tw.white)),
          ),
        ]),
      );
    }
    if (!s.loaded) {
      return Scaffold(
        backgroundColor: background,
        body: _message(dark, [
          const SpinIcon(size: 48, color: Tw.primary600),
          const SizedBox(height: 16),
          Text('Loading your website...'.tr,
              style: twText(18, weight: FontWeight.w500, color: dark ? Tw.white : Tw.gray900)),
          const SizedBox(height: 8),
          Text('Fetching project data'.tr, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
        ]),
      );
    }
    return Scaffold(
      backgroundColor: background,
      body: Stack(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          WebsiteChatPanel(
            session: s,
            collapsed: _chatCollapsed,
            onCollapse: () => setState(() => _chatCollapsed = true),
            onBack: _back,
            onNotify: (m) => _toast(m, error: true),
            prefill: _prefill,
          ),
          CollapsedChatRail(collapsed: _chatCollapsed, onExpand: () => setState(() => _chatCollapsed = false)),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              LayoutBuilder(builder: (context, box) => _header(dark, box.maxWidth)),
              Expanded(child: _canvas(dark)),
            ]),
          ),
        ]),
        Positioned.fill(child: WebsiteSettingsDrawer(open: _settingsOpen, bindings: _bindings())),
      ]),
    );
  }

  Widget _message(bool dark, List<Widget> children) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 448),
            child: Column(mainAxisSize: MainAxisSize.min, children: children),
          ),
        ),
      );

  // ── BuilderToolbar.jsx ───────────────────────────────────────────────────

  Widget _header(bool dark, double width) {
    final s = _session;
    // Editing adds a button and a status word; next to the chat in a small
    // window the right-hand buttons keep their icons and give up their words.
    final icons = width < 780 || (s.editMode && width < 1100);
    final busy = s.isGenerating || (s.isFetching && s.pages.isEmpty);
    return BuilderHeaderRow(
      left: [
        _previewButton(dark, busy),
        if (s.pages.isNotEmpty) _pagePicker(dark),
        if (s.currentPage != null) ...[
          const SizedBox(width: 4),
          Text('Edit Mode'.tr, style: twText(14, weight: FontWeight.w500, color: dark ? Tw.white : Tw.gray900)),
          s.openingEditor
              ? const SizedBox(width: 44, child: Center(child: SpinIcon(size: 16, color: Tw.primary600)))
              : _EditSwitch(on: s.editMode, onTap: _toggleEdit),
          if (s.editMode) ...[
            // On whenever a save isn't running: the autosave clears the dirty
            // flag by itself, and this is how a person says they are done.
            TwButton(
              onTap: s.isSaving ? null : () => unawaited(s.saveChanges()),
              disabledOpacity: 1,
              color: s.isSaving ? (dark ? Tw.gray700 : Tw.gray200) : const Color(0xFF16A34A),
              hoverColor: const Color(0xFF15803D),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
              child: Text(s.isSaving ? 'Saving...'.tr : 'Save Changes'.tr,
                  style: twText(14,
                      weight: FontWeight.w500,
                      color: s.isSaving ? (dark ? Tw.gray500 : Tw.gray400) : Tw.white)),
            ),
            if (s.autosaveStatus != AutosaveStatus.idle && !s.isSaving)
              Text(
                switch (s.autosaveStatus) {
                  AutosaveStatus.saving => 'Autosaving…'.tr,
                  AutosaveStatus.saved => 'Saved'.tr,
                  _ => 'Autosave failed'.tr,
                },
                style: twText(12,
                    color: s.autosaveStatus == AutosaveStatus.error ? Tw.red500 : (dark ? Tw.gray400 : Tw.gray500)),
              ),
          ],
        ],
      ],
      right: [
        if (MediaQuery.sizeOf(context).width >= 1400 && !icons) const ProjectCollaborators(),
        _labelled(
          label: 'Site Settings'.tr,
          tooltip: 'Open site settings'.tr,
          icon: s.isPublishing
              ? const SpinIcon(size: 16, color: Tw.white)
              : const Icon(LucideIcons.settings, size: 16, color: Tw.white),
          fg: Tw.white,
          color: Tw.primary600,
          hoverColor: Tw.primary700,
          iconOnly: icons,
          onTap: s.websiteSlug.isEmpty ? null : () => unawaited(_openSettings()),
        ),
        if (s.isPublished && s.websiteSlug.isNotEmpty)
          _labelled(
            label: 'View Live'.tr,
            tooltip: 'Open live website'.tr,
            icon: s.isViewLiveLoading
                ? SpinIcon(size: 16, color: dark ? Tw.primary400 : Tw.primary600)
                : Icon(LucideIcons.globe, size: 16, color: dark ? Tw.primary400 : Tw.primary600),
            fg: dark ? Tw.primary400 : Tw.primary600,
            border: Tw.primary500,
            hoverColor: dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50,
            iconOnly: icons,
            onTap: s.isViewLiveLoading ? null : () => unawaited(_viewLive()),
          ),
        _quickActions(dark, icons),
      ],
    );
  }

  Widget _labelled({
    required String label,
    required String tooltip,
    required Widget icon,
    required Color fg,
    required VoidCallback? onTap,
    required bool iconOnly,
    Color? color,
    Color? hoverColor,
    Color? border,
  }) =>
      Semantics(
        button: true,
        label: label,
        child: TwButton(
          onTap: onTap,
          tooltip: tooltip,
          disabledOpacity: .6,
          height: 34,
          alignment: Alignment.center,
          color: color,
          hoverColor: hoverColor,
          border: border,
          padding: EdgeInsets.symmetric(horizontal: iconOnly ? 9 : 14),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            icon,
            if (!iconOnly) ...[
              const SizedBox(width: 8),
              Text(label, style: twText(14, weight: FontWeight.w600, color: fg)),
            ],
          ]),
        ),
      );

  /// PreviewButton.jsx: to the index page, with the size beside it; with no
  /// pages yet, a look for them.
  Widget _previewButton(bool dark, bool disabled) {
    final s = _session;
    final hasPages = s.pages.isNotEmpty;
    final active = viewportPresets.firstWhere((p) => p.id == _viewport, orElse: () => viewportPresets.first);
    final fg = dark ? Tw.blue300 : const Color(0xFF2563EB);
    Widget half(
            {required String tooltip, required VoidCallback? onTap, required BorderRadius radius, required Widget child}) =>
        Opacity(
          opacity: onTap == null ? .5 : 1,
          child: Hoverable(
            tooltip: tooltip,
            onTap: onTap,
            builder: (h) => Container(
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: dark
                    ? Tw.blue900.withValues(alpha: h ? .4 : .2)
                    : (h && onTap != null ? const Color(0xFFDBEAFE) : Tw.blue50),
                borderRadius: radius,
              ),
              child: child,
            ),
          ),
        );
    return Row(mainAxisSize: MainAxisSize.min, children: [
      half(
        tooltip: hasPages ? 'Preview the website'.tr : 'Check again for generated pages'.tr,
        onTap: disabled ? null : () => _losingEdits(() => unawaited(s.previewIndex())),
        radius: const BorderRadius.horizontal(left: Radius.circular(6)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(hasPages ? active.icon : LucideIcons.refreshCw, size: 16, color: fg),
          const SizedBox(width: 8),
          Text(hasPages ? 'Preview'.tr : 'Refresh'.tr, style: twText(14, weight: FontWeight.w500, color: fg)),
        ]),
      ),
      const SizedBox(width: 1),
      Popover(
        offset: const Offset(0, 6),
        anchor: (context, toggle, open) => half(
          tooltip: 'Choose preview size'.tr,
          onTap: disabled || !hasPages ? null : toggle,
          radius: const BorderRadius.horizontal(right: Radius.circular(6)),
          child: Icon(open ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 14, color: fg),
        ),
        panel: (context, close) => _MenuCard(width: 200, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
            child: Text('SCREEN SIZE'.tr,
                style: twText(10, weight: FontWeight.w600, color: dark ? Tw.gray500 : Tw.gray400)),
          ),
          for (final p in viewportPresets)
            _MenuRow(
              icon: p.icon,
              label: p.label.tr,
              detail: p.description.tr,
              chosen: p.id == active.id,
              onTap: () {
                close();
                setState(() => _viewport = p.id);
              },
            ),
        ]),
      ),
    ]);
  }

  Widget _pagePicker(bool dark) {
    final s = _session;
    String cap(String v) => v.isEmpty ? v : v[0].toUpperCase() + v.substring(1);
    return Popover(
      offset: const Offset(0, 8),
      anchor: (context, toggle, open) => TwButton(
        onTap: toggle,
        tooltip: 'Choose a page'.tr,
        radius: 6,
        color: dark ? Tw.gray800 : Tw.gray100,
        hoverColor: dark ? Tw.gray700 : Tw.gray200,
        border: dark ? AppColors.darkBorder : Tw.gray200,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 120),
            child: Text(cap(s.selectedPageName),
                overflow: TextOverflow.ellipsis, style: twText(14, color: dark ? Tw.gray300 : Tw.gray700)),
          ),
          const SizedBox(width: 8),
          Icon(open ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 16, color: dark ? Tw.gray400 : Tw.gray600),
        ]),
      ),
      panel: (context, close) => _MenuCard(width: 192, maxHeight: 320, children: [
        for (final p in s.pages)
          _MenuRow(
            label: cap(p.pagename),
            chosen: p.named(s.selectedPageName),
            onTap: () {
              close();
              _selectPage(p.pagename);
            },
          ),
      ]),
    );
  }

  /// ActionMenu.jsx with the toolbar's items. Always there: Clone website is
  /// how an empty project stops being empty.
  Widget _quickActions(bool dark, bool iconOnly) {
    final s = _session;
    final hasPage = s.currentPage != null;
    return Popover(
      targetAnchor: Alignment.bottomRight,
      followerAnchor: Alignment.topRight,
      offset: const Offset(0, 4),
      anchor: (context, toggle, open) => Semantics(
        button: true,
        label: 'Quick Actions'.tr,
        child: Hoverable(
          onTap: toggle,
          tooltip: 'Quick Actions'.tr,
          builder: (h) => Container(
            height: 34,
            padding: EdgeInsets.symmetric(horizontal: iconOnly ? 9 : 14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                  colors: h ? const [Tw.primary700, Tw.blue700] : const [Tw.primary600, Color(0xFF2563EB)]),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(LucideIcons.zap, size: 16, color: Tw.white),
              if (!iconOnly) ...[
                const SizedBox(width: 8),
                Text('Quick Actions'.tr, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
              ],
              const SizedBox(width: 6),
              Icon(open ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 14, color: Tw.white),
            ]),
          ),
        ),
      ),
      panel: (_, close) {
        VoidCallback closing(VoidCallback run) => () {
              close();
              run();
            };
        return _MenuCard(width: 240, children: [
          if (hasPage) ...[
            // Both stay open to say how it went.
            _MenuRow(
              icon: _copied ? LucideIcons.check : LucideIcons.copy,
              label: _copied ? 'Copied!'.tr : 'Copy code'.tr,
              onTap: () => unawaited(_copyCode()),
            ),
            _MenuRow(
              icon: LucideIcons.download,
              label: _zipping ? 'Preparing ZIP…'.tr : 'Download ZIP'.tr,
              onTap: () => unawaited(_downloadZip()),
            ),
          ],
          if (s.websiteSlug.isNotEmpty)
            _MenuRow(
              icon: LucideIcons.externalLink,
              label: 'Open with Editor'.tr,
              onTap: closing(
                  () => unawaited(AppLinks.open(context, '/website-editor/${Uri.encodeComponent(s.websiteSlug)}'))),
            ),
          _MenuRow(icon: LucideIcons.link, label: 'Clone website'.tr, onTap: closing(_clone)),
          if (ref.read(websiteBuildActionProvider))
            _MenuRow(icon: LucideIcons.wandSparkles, label: 'Build website'.tr, onTap: closing(_buildWebsite)),
          if (hasPage)
            _MenuRow(
              icon: LucideIcons.trash2,
              label: 'Delete page'.tr,
              danger: true,
              onTap: closing(() => unawaited(_deletePage())),
            ),
          Divider(height: 9, thickness: 1, color: dark ? AppColors.darkBorder : Tw.gray200),
          _MenuRow(
            icon: LucideIcons.lifeBuoy,
            label: 'Community and Support'.tr,
            onTap: closing(() => unawaited(AppLinks.open(
                  context,
                  s.projectId == null
                      ? '/community-and-support'
                      : '/community-and-support?project=${Uri.encodeComponent('${s.projectId}')}',
                ))),
          ),
        ]);
      },
    );
  }

  // ── PreviewCanvas.jsx ────────────────────────────────────────────────────

  Widget _canvas(bool dark) {
    final s = _session;
    final request = s.preview;
    if (request == null) {
      return s.isFetching
          ? BuilderLoader(title: 'Building your idea'.tr, subtitle: "Hang tight, this won't take long".tr)
          : BuilderLoader(
              title: 'No pages to display yet'.tr,
              subtitle: 'Hold on, pages will be available when your website is generated'.tr,
            );
    }
    final surface = ref.watch(websitePreviewSurfaceProvider);
    final preset = viewportPresets.firstWhere((p) => p.id == _viewport);
    final selection = s.selection;
    final busy = s.isGenerating || s.previewLoading || s.isSaving || s.openingEditor;
    return ColoredBox(
      color: dark ? AppColors.darkPage : const Color(0xFFF0F2F5),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // In a row of its own, so it never lies over the page.
        if (s.editMode && selection == null) _hint(dark),
        if (preset.width != null) _viewportBadge(dark, '${preset.label.tr} · ${preset.description.tr}', preset.icon),
        Expanded(
          child: LayoutBuilder(builder: (context, box) {
            final inset = preset.width == null ? 0.0 : max(0.0, (box.maxWidth - preset.width!) / 2);
            return Stack(fit: StackFit.expand, children: [
              ViewportFrame(
                preset: _viewport,
                // The size picker changes what is around the page; the page
                // itself, and any edit in it, has to survive that.
                child: KeyedSubtree(
                  key: _surface,
                  child: Builder(builder: (context) => surface(context, request, s.bridge)),
                ),
              ),
              if (s.editMode && selection != null)
                CustomSingleChildLayout(
                  delegate: LegalToolbarPlacement(selection.rect.translate(inset, 0)),
                  child: LegalEditToolbar(
                    selection: selection,
                    onModify: (op, [value]) => unawaited(s.onPage((e) => e.modify(op, value))),
                    onInsertImage: () => unawaited(_insertImage()),
                    onLink: () => unawaited(_link()),
                    onClose: s.closeEditor,
                  ),
                ),
              if (busy)
                s.isGenerating
                    ? BuilderLoader(title: 'Building Your Website'.tr, subtitle: 'Crafting something great for you…'.tr)
                    : s.isSaving
                        ? BuilderLoader(title: 'Saving Changes'.tr, subtitle: 'Applying your edits…'.tr)
                        : BuilderLoader(title: 'Loading page'.tr, subtitle: 'Hold on a moment…'.tr),
            ]);
          }),
        ),
      ]),
    );
  }

  Widget _viewportBadge(bool dark, String text, IconData icon) => Padding(
        padding: const EdgeInsets.fromLTRB(0, 8, 0, 8),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: dark ? AppColors.darkCard : Tw.white,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
              boxShadow: Tw.shadowSm,
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 14, color: dark ? Tw.gray400 : Tw.gray500),
              const SizedBox(width: 6),
              Text(text, style: twText(12, weight: FontWeight.w500, color: dark ? Tw.gray400 : Tw.gray500)),
            ]),
          ),
        ),
      );

  Widget _hint(bool dark) {
    final fg = dark ? const Color(0xFFA5B4FC) : const Color(0xFF4338CA);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1E1B4B) : const Color(0xFFEEF2FF),
        border: Border(bottom: BorderSide(color: dark ? const Color(0xFF3730A3) : const Color(0xFFC7D2FE))),
      ),
      child: Row(children: [
        Icon(LucideIcons.lightbulb, size: 14, color: fg),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            'Hover to highlight an element, then double-click or right-click it to edit. A formatting toolbar will appear.'.tr,
            style: twText(12, color: fg),
          ),
        ),
      ]),
    );
  }
}

// ── Small widgets ───────────────────────────────────────────────────────────

class _EditSwitch extends StatelessWidget {
  const _EditSwitch({required this.on, required this.onTap});

  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        toggled: on,
        label: 'Edit Mode switch'.tr,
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

class _MenuCard extends StatelessWidget {
  const _MenuCard({required this.width, required this.children, this.maxHeight = 480});

  final double width;
  final double maxHeight;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      width: width,
      constraints: BoxConstraints(maxHeight: maxHeight),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark ? AppColors.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
        boxShadow: Tw.shadowXl,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
            mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.label,
    required this.onTap,
    this.icon,
    this.detail,
    this.chosen = false,
    this.danger = false,
  });

  final IconData? icon;
  final String label;
  final VoidCallback onTap;
  final String? detail;
  final bool chosen;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final fg = danger
        ? (dark ? Tw.red400 : Tw.red600)
        : chosen
            ? (dark ? Tw.blue300 : const Color(0xFF2563EB))
            : (dark ? Tw.gray300 : Tw.gray700);
    return Hoverable(
      onTap: onTap,
      builder: (h) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        color: chosen
            ? (dark ? Tw.blue900.withValues(alpha: .2) : Tw.blue50)
            : (h ? (dark ? Tw.gray800 : Tw.gray100) : null),
        child: Row(children: [
          if (icon != null) ...[Icon(icon, size: 16, color: fg), const SizedBox(width: 10)],
          Expanded(
            child: Text(label,
                overflow: TextOverflow.ellipsis,
                style: twText(14, weight: chosen ? FontWeight.w500 : FontWeight.w400, color: fg)),
          ),
          if (detail != null) Text(detail!, style: twText(11, color: Tw.gray400)),
        ]),
      ),
    );
  }
}

/// convertToLink's `window.prompt('Enter URL'.tr)`.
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
