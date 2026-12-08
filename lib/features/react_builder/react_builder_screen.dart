import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/navigation/app_links.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/form_widgets.dart' show showToast;
import '../autopilot/settings/team/project_collaborators.dart';
import '../home/catalog/continue_prompt.dart';
import '../home/composer/builder_models.dart';
import '../projects/widgets/react_project_card.dart' show SpinIcon, Tw, TwButton, showConfirmDialog, twText;
import 'builder_chrome.dart';
import 'builder_panels.dart';
import 'builder_preview.dart';
import 'code/react_code_view.dart';
import 'publish/publish_dialog.dart';
import 'react_builder_api.dart';
import 'react_chat_panel.dart';
import 'react_site_session.dart';
import 'visual_edit_view.dart';

/// ReactWebBuilder.jsx (websites and funnels) and react-app-builder/[slug]
/// (mobile apps): chat on the left, the built project on the right.
///
/// The preview is the backend's build at `site.preview_url`, which works
/// before the project is published, drawn by an embedded WebView2. Edit swaps
/// it for click-to-edit, which builds the page itself (visual_edit_view.dart).
class ReactBuilderScreen extends ConsumerStatefulWidget {
  const ReactBuilderScreen({super.key, required this.product, required this.slug, this.initialPanel});

  final ReactProduct product;
  final String slug;

  /// `?panel=builds`: Google sends people back from connecting Play with it.
  final String? initialPanel;

  @override
  ConsumerState<ReactBuilderScreen> createState() => _ReactBuilderScreenState();
}

class _ReactBuilderScreenState extends ConsumerState<ReactBuilderScreen> {
  late final ReactBuilderApi _api = ref.read(reactBuilderApiProvider(widget.product));
  late final ReactSiteSession _session = ReactSiteSession(api: _api, slug: widget.slug);

  bool _chatCollapsed = false;
  String _view = 'preview';
  bool _codeOpened = false;
  String _webSize = 'desktop';
  String _phone = 'iphone-14-pro';
  String _route = '/';
  String? _panel;
  bool _publishing = false;
  bool _downloading = false;
  int _reload = 0;
  ChatPrefill? _prefill;
  String _openFile = '';
  bool _codeDirty = false;

  /// Click-to-edit is on, and whether it holds edits that aren't saved yet.
  bool _editing = false;
  bool _editPending = false;
  final _visualEdit = VisualEditController();

  /// Pages (websites, funnels) or screens (apps) the preview can open.
  List<(String, String)> _pages = const [('/', '/')];
  String _pagesFor = '';

  ReactProduct get _product => widget.product;
  String get _noun => _product.noun;
  bool get _isApp => _product == ReactProduct.app;

  String _pick({required String site, required String app, required String funnel}) =>
      _product.pick(site: site, app: app, funnel: funnel);

  @override
  void initState() {
    super.initState();
    _panel = widget.initialPanel;
    _session.onBuildFailed = _notify;
    _session.addListener(_onSession);
    unawaited(_session.load());
  }

  @override
  void dispose() {
    _session.removeListener(_onSession);
    _session.dispose();
    super.dispose();
  }

  void _onSession() {
    if (!mounted) return;
    setState(() {});
    _maybeLoadPages();
    _sendContinuePrompt();
  }

  /// A message typed on Home's "continue" card, sent once the project has
  /// loaded. It waits if a change is already running.
  void _sendContinuePrompt() {
    if (_session.site == null || _session.loading || _session.busy) return;
    final text = ref.read(continuePromptProvider.notifier).take(widget.slug);
    if (text == null) return;
    unawaited(_session.sendMessage(text).then((result) {
      if (!result.ok) _notify(result.message);
    }));
  }

  /// Long enough to read, and to copy, a raw backend response.
  void _notify(String message) {
    if (mounted && message.isNotEmpty) showToast(context, message, error: true);
  }

  /// The pages come from src/routes.jsx (apps: GET /screens), read again
  /// whenever a change lands.
  void _maybeLoadPages() {
    final site = _session.site;
    if (site == null || site.isBusy || site.previewUrl.isEmpty) return;
    final key = site.updatedAt;
    if (key == _pagesFor) return;
    _pagesFor = key;
    unawaited(() async {
      try {
        final pages = _isApp
            ? [
                for (final s in await _api.screens(widget.slug))
                  ('${s['path'] ?? '/'}', '${(s['title'] ?? '').toString().isEmpty ? s['path'] : s['title']}'),
              ]
            : [for (final p in reactSiteRoutesFrom(await _api.files(widget.slug))) (p, p)];
        if (mounted && pages.isNotEmpty) setState(() => _pages = pages);
      } on ApiException catch (e) {
        if (_isApp) _notify(e.message.isEmpty ? 'Could not load the screens.'.tr : e.message);
      }
    }());
  }

  bool get _editsPending => _codeDirty || _editPending;

  void _toggleEdit() {
    if (_editing) {
      unawaited(_stopEditing());
      return;
    }
    if (_codeDirty) {
      _notify('Save or discard your code changes first: both edit the same files.'.tr);
      return;
    }
    if (ref.read(visualEditProvider) == null) {
      unawaited(AppLinks.openWeb('${_product.builderPath}/${Uri.encodeComponent(widget.slug)}'));
      return;
    }
    setState(() {
      _view = 'preview';
      _editing = true;
    });
  }

  /// Leaves click-to-edit once its edits are saved. False when one was
  /// refused: it stays open, showing the reason with Retry and Discard.
  Future<bool> _stopEditing() async {
    if (!_editing) return true;
    final saved = await _visualEdit.flush();
    if (!mounted) return false;
    if (!saved.ok) {
      _notify(saved.message);
      return false;
    }
    setState(() {
      _editing = false;
      _editPending = false;
    });
    return true;
  }

  Future<void> _showView(String view) async {
    if (!await _stopEditing()) return;
    setState(() {
      if (view == 'code') _codeOpened = true;
      _view = view;
    });
  }

  /// Tells the AI which page "this section" means, and which file when Code is open.
  Future<bool> _send(String message, String model, Map<String, dynamic> extra) async {
    if (!await _stopEditing()) return false;
    if (_codeDirty) {
      _notify('Save or discard your code changes first: the AI works from the saved files.'.tr);
      return false;
    }
    final context = {
      'path': _route,
      if (!_isApp && _view == 'code' && _openFile.isNotEmpty) 'files': [_openFile],
      ...extra,
    };
    final result = await _session.sendMessage(message, model: model, context: context);
    if (!result.ok) _notify(result.message);
    return result.ok;
  }

  /// Only fills the box: the person reads it and presses send.
  void _fillChat(String text) => setState(() {
    _prefill = ChatPrefill(text);
    _chatCollapsed = false;
    _panel = null;
  });

  Future<void> _changePublished(bool publish) async {
    setState(() => _publishing = true);
    try {
      final reply = publish ? await _api.publish(widget.slug) : await _api.unpublish(widget.slug);
      _session.applyReply(reply.site);
      if (mounted) {
        showToast(
          context,
          reply.message ??
              (publish
                  ? _pick(site: 'Website published.'.tr, app: 'App published.'.tr, funnel: 'Funnel published.'.tr)
                  : _pick(site: 'Website unpublished.'.tr, app: 'App unpublished.'.tr, funnel: 'Funnel unpublished.'.tr)),
        );
      }
    } on ApiException catch (e) {
      _notify(e.message);
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  Future<void> _download() async {
    if (_downloading) return;
    setState(() => _downloading = true);
    try {
      final bytes = await _api.download(widget.slug);
      final name = (_session.site?.name ?? '').isEmpty ? widget.slug : _session.site!.name;
      await FilePicker.saveFile(fileName: '$name.zip', bytes: bytes, mimeType: 'application/zip', dialogTitle: 'Save ZIP'.tr);
    } on ApiException catch (e) {
      _notify(e.message);
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _delete() async {
    setState(() => _panel = null);
    final site = _session.site!;
    String? done;
    final deleted = await showConfirmDialog(
      context,
      title: _pick(site: 'Delete this website?'.tr, app: 'Delete this app?'.tr, funnel: 'Delete this funnel?'.tr),
      message: '"{name}" will be permanently removed, along with its code and versions. This cannot be undone.'.trf({'name': site.name}),
      confirmLabel: 'Delete'.tr,
      onConfirm: () async {
        try {
          done = await _api.remove(widget.slug);
        } on ApiException catch (e) {
          _notify(e.message);
          rethrow;
        }
      },
    );
    if (!deleted || !mounted) return;
    showToast(context, done ?? '{name} deleted.'.trf({'name': site.name}));
    context.go('/react-projects');
  }

  void _openPublish() {
    if (_codeDirty) {
      _notify('Save your code changes, then publish.'.tr);
      return;
    }
    if (_editPending) {
      _notify('Wait for your edits to save, then publish.'.tr);
      return;
    }
    unawaited(showBuilderPublishDialog(
      context,
      panel: _panelContext(),
      publishing: () => _publishing,
      onChangePublished: _changePublished,
      onOpenBuilds: _isApp ? () => setState(() => _panel = 'builds') : null,
    ));
  }

  Future<void> _back() async {
    if (_editing && await _stopEditing()) {
      if (mounted && !_codeDirty) _leave();
      return;
    }
    if (!mounted) return;
    if (_editsPending) {
      unawaited(showConfirmDialog(
        context,
        title: 'Leave the builder?'.tr,
        message: 'Some of your edits are not saved yet and will be lost.'.tr,
        confirmLabel: 'Leave'.tr,
        onConfirm: () async {},
      ).then((leave) {
        if (leave && mounted) _leave();
      }));
      return;
    }
    _leave();
  }

  void _leave() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/react-projects');
    }
  }

  BuilderPanelContext _panelContext() => BuilderPanelContext(
    api: _api,
    session: _session,
    notify: _notify,
    close: () => setState(() => _panel = null),
    sendToChat: _fillChat,
    openSection: (key) {
      if (key == 'publish') {
        setState(() => _panel = null);
        _openPublish();
      } else {
        setState(() => _panel = key);
      }
    },
    editsPending: _editsPending,
  );

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final site = _session.site;
    final page = dark ? AppColors.darkPage : Tw.gray50;

    if (_session.loading) {
      return Scaffold(backgroundColor: page, body: BuilderLoader(
          title: _pick(site: 'Opening your website'.tr, app: 'Opening your app'.tr, funnel: 'Opening your funnel'.tr),
          subtitle: 'Hold on a moment…'.tr,
        ));
    }
    if (_session.notFound || _session.loadError.isNotEmpty || site == null) {
      return Scaffold(
        backgroundColor: page,
        body: Stack(children: [
          BuilderLoader(
            title: _session.notFound
                ? _pick(site: 'Website not found'.tr, app: 'App not found'.tr, funnel: 'Funnel not found'.tr)
                : _pick(site: 'Could not open this website'.tr, app: 'Could not open this app'.tr, funnel: 'Could not open this funnel'.tr),
            subtitle: _session.loadError.isNotEmpty ? _session.loadError : 'It may have been deleted, or the link is wrong.'.tr,
          ),
          Positioned(top: 16, left: 16, child: _BackChip(onTap: _leave)),
        ]),
      );
    }

    final panel = _panelContext();
    final sections = builderSectionsFor(_product);
    final canPublish = !site.published || site.unpublishedChanges;
    final width = MediaQuery.sizeOf(context).width;

    return Scaffold(
      backgroundColor: page,
      body: Stack(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ReactChatPanel(
            title: site.name.isEmpty ? (_isApp ? 'React Mobile App'.tr : (_product == ReactProduct.funnel ? 'Funnel'.tr : 'React Website'.tr)) : site.name,
            chats: _session.chats,
            busy: _session.aiBusy,
            progress: site.progress,
            collapsed: _chatCollapsed,
            onCollapse: () => setState(() => _chatCollapsed = true),
            onBack: () => unawaited(_back()),
            onSend: _send,
            onNotify: _notify,
            prefill: _prefill,
          ),
          CollapsedChatRail(collapsed: _chatCollapsed, onExpand: () => setState(() => _chatCollapsed = false)),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              BuilderHeaderRow(
                left: [
                  BuilderViewSwitch(
                    view: _view,
                    onView: (v) => unawaited(_showView(v)),
                    editing: _editing,
                    sizes: _isApp ? phonePreviewSizes : webPreviewSizes,
                    size: _isApp ? _phone : _webSize,
                    onSize: (id) => setState(() => _isApp ? _phone = id : _webSize = id),
                    onEdit: site.previewUrl.isEmpty || (_session.aiBusy && !_editing) ? null : _toggleEdit,
                  ),
                  if (site.previewUrl.isNotEmpty && _view == 'preview') ...[
                    const HeaderDivider(),
                    if (_pages.length > 1)
                      HeaderSelect(
                        value: _route,
                        label: _isApp ? 'Choose a screen to preview'.tr : 'Choose a page to preview'.tr,
                        // A change can remove the page being viewed.
                        options: [..._pages, if (!_pages.any((p) => p.$1 == _route)) (_route, _route)],
                        onChanged: (v) => setState(() => _route = v),
                      ),
                    if (!_editing)
                      HeaderIconButton(
                        icon: LucideIcons.refreshCw,
                        tooltip: 'Reload the preview'.tr,
                        onTap: () => setState(() => _reload++),
                      ),
                  ],
                ],
                right: [
                  if (width >= 1400) ...[const ProjectCollaborators(), const HeaderDivider()],
                  if (!_isApp && site.liveAddress.isNotEmpty)
                    HeaderOutlineButton(
                      icon: LucideIcons.globe,
                      label: 'View Live'.tr,
                      tooltip: _pick(site: 'Open the live website'.tr, app: 'Open the live app'.tr, funnel: 'Open the live funnel'.tr),
                      labelMinWidth: 1500,
                      onTap: () => unawaited(AppLinks.openExternal(site.liveAddress)),
                    ),
                  HeaderOutlineButton(
                    icon: LucideIcons.zap,
                    label: 'Quick Actions'.tr,
                    onTap: () => setState(() => _panel = sections.first.key),
                  ),
                  HeaderPublishButton(
                    published: site.published,
                    hasChanges: canPublish || _editsPending,
                    publishing: _publishing,
                    onTap: _openPublish,
                  ),
                ],
              ),
              Expanded(
                child: ColoredBox(
                  color: dark ? AppColors.darkPage : Tw.white,
                  // Both stay mounted once opened, so toggling keeps unsaved edits.
                  child: IndexedStack(
                    index: _view == 'code' && _codeOpened ? 1 : 0,
                    sizing: StackFit.expand,
                    children: [
                      _editing ? _editor() : _canvas(site),
                      if (_codeOpened)
                        ReactCodeView(
                          panel: panel,
                          readOnly: _session.aiBusy,
                          onActiveFileChange: (path) => _openFile = path,
                          onDirtyChange: (dirty) {
                            if (dirty != _codeDirty) setState(() => _codeDirty = dirty);
                          },
                          onPublish: _openPublish,
                        )
                      else
                        const SizedBox.shrink(),
                    ],
                  ),
                ),
              ),
            ]),
          ),
        ]),
        Positioned.fill(
          child: QuickActionsDrawer(
            sections: sections,
            active: _panel,
            onSelect: (key) => setState(() => _panel = key),
            onClose: () => setState(() => _panel = null),
            panel: panel,
            projectId: site.projectId,
            actions: [
              if (_isApp)
                BuilderAction(
                  key: 'code',
                  label: 'Code'.tr,
                  icon: LucideIcons.code,
                  onTap: () {
                    setState(() => _panel = null);
                    unawaited(_showView('code'));
                  },
                ),
              BuilderAction(
                key: 'download',
                label: _downloading ? 'Preparing ZIP…'.tr : 'Download ZIP'.tr,
                icon: LucideIcons.download,
                onTap: () => unawaited(_download()),
              ),
            ],
            destructive: BuilderAction(
              key: 'delete',
              label: _pick(site: 'Delete website'.tr, app: 'Delete app'.tr, funnel: 'Delete funnel'.tr),
              icon: LucideIcons.trash2,
              onTap: () => unawaited(_delete()),
              danger: true,
            ),
          ),
        ),
      ]),
    );
  }

  Widget _editor() => ref.watch(visualEditProvider)!(
        context,
        VisualEditRequest(
          session: _session,
          route: _route,
          device: _webSize,
          phone: _phone,
          isApp: _isApp,
          model: ref.watch(builderModelProvider),
          controller: _visualEdit,
          onPending: (pending) {
            if (pending != _editPending) setState(() => _editPending = pending);
          },
          onEnded: () {
            if (_editing) setState(() => _editing = _editPending = false);
          },
          onSend: (text, model) async {
            final result = await _session.sendMessage(
              text,
              model: model.isEmpty ? ref.read(builderModelProvider) : model,
              context: {'path': _route},
            );
            if (!result.ok) _notify(result.message);
          },
        ),
      );

  /// The preview, or what shows before there is one.
  Widget _canvas(ReactSite site) {
    if (site.previewUrl.isEmpty) return _emptyCanvas(site);

    final surface = ref.watch(previewSurfaceProvider);
    final request = PreviewRequest(
      url: PreviewRequest.src(site.previewUrl, _route, site.updatedAt),
      revision: site.updatedAt,
      reloadToken: _reload,
      phone: _isApp,
    );
    final preview = Builder(builder: (context) => surface(context, request));
    return ColoredBox(
      color: context.isDark ? AppColors.darkPage : const Color(0xFFF0F2F5),
      child: Stack(fit: StackFit.expand, children: [
        _isApp
            ? PhoneFrame(device: phoneDeviceFor(_phone), child: preview)
            : ViewportFrame(preset: _webSize, child: preview),
        // Saved edits reach this preview with the build that follows them.
        if (!_session.aiBusy && _session.building)
          Positioned(
            top: 12,
            left: 0,
            right: 0,
            child: Center(child: _updatingPill()),
          ),
        // While the AI changes the project, its build scene covers the old one.
        if (_session.aiBusy)
          BuilderLoader(title: _buildingTitle(site), subtitle: 'Crafting something great for you…'.tr, steps: site.progress, cover: true),
      ]),
    );
  }

  String _buildingTitle(ReactSite site) => site.isTemplate
      ? 'Building your template'.tr
      : _pick(site: 'Building your website'.tr, app: 'Building your mobile app'.tr, funnel: 'Building your funnel'.tr);

  Widget _updatingPill() {
    final dark = context.isDark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: dark ? AppColors.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
        boxShadow: Tw.shadowMd,
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const SpinIcon(size: 14, color: Tw.primary600),
        const SizedBox(width: 8),
        Flexible(
          child: Text('Updating the preview with your changes…'.tr,
              style: twText(12, weight: FontWeight.w500, color: dark ? Tw.gray200 : Tw.gray700)),
        ),
      ]),
    );
  }

  Widget _emptyCanvas(ReactSite site) {
    // Only a real build: while the AI is just replying, nothing is being built.
    if (_session.busy && site.isBuilding) {
      return BuilderLoader(title: _buildingTitle(site), subtitle: 'Crafting something great for you…'.tr, steps: site.progress);
    }
    final problem = site.status == 'failed' ? site.buildError : '';
    if (problem.isEmpty) {
      return BuilderLoader(
        title: 'Nothing built yet'.tr,
        subtitle: _pick(
          site: "Tell the AI what you want in the chat. Your website appears here once it's built.".tr,
          app: "Tell the AI what you want in the chat. Your app appears here once it's built.".tr,
          funnel: "Tell the AI what you want in the chat. Your funnel appears here once it's built.".tr,
        ),
      );
    }
    final dark = context.isDark;
    return ColoredBox(
      color: dark ? AppColors.darkPage : const Color(0xFFF0F2F5),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 672),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(LucideIcons.triangleAlert, size: 32, color: Color(0xFFF59E0B)),
              const SizedBox(height: 12),
              Text(
                  _pick(
                    site: "The website couldn't be built".tr,
                    app: "The app couldn't be built".tr,
                    funnel: "The funnel couldn't be built".tr,
                  ),
                  style: twText(16, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
              const SizedBox(height: 12),
              Container(
                constraints: const BoxConstraints(maxHeight: 256),
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: dark ? Tw.gray800 : Tw.gray100, borderRadius: BorderRadius.circular(8)),
                child: SingleChildScrollView(
                  child: SelectableText(problem, style: twText(12, color: dark ? Tw.gray200 : Tw.gray700)),
                ),
              ),
              const SizedBox(height: 16),
              Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                TwButton(
                  onTap: () async {
                    final result = await _session.rebuild();
                    if (!result.ok) _notify(result.message);
                  },
                  color: Tw.primary600,
                  hoverColor: Tw.primary700,
                  radius: 6,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(LucideIcons.refreshCw, size: 16, color: Tw.white),
                    const SizedBox(width: 8),
                    Text('Try again'.tr, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
                  ]),
                ),
                // Only ever sent from this click: a fix spends AI tokens.
                TwButton(
                  tooltip: 'Asks the AI to fix this error. This uses AI tokens.'.tr,
                  onTap: () => unawaited(_send(
                    'The ${_isApp ? 'app' : _noun} has this error. Fix it without changing anything else:\n$problem',
                    ref.read(builderModelProvider),
                    const {},
                  )),
                  border: dark ? AppColors.darkBorder : Tw.gray200,
                  hoverColor: dark ? Tw.gray800 : Tw.gray100,
                  radius: 6,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(LucideIcons.sparkles, size: 16, color: dark ? Tw.gray200 : Tw.gray700),
                    const SizedBox(width: 8),
                    Text('Fix with AI'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.gray200 : Tw.gray700)),
                  ]),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

class _BackChip extends StatelessWidget {
  const _BackChip({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return TwButton(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      border: dark ? AppColors.darkBorder : Tw.gray200,
      color: dark ? AppColors.darkCard : Tw.white,
      hoverColor: dark ? Tw.gray800 : Tw.gray100,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(LucideIcons.chevronLeft, size: 16, color: dark ? Tw.gray200 : Tw.gray700),
        const SizedBox(width: 4),
        Text('Back'.tr, style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray200 : Tw.gray700)),
      ]),
    );
  }
}
