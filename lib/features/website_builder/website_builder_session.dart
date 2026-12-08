import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_exception.dart';
import '../legal_builder/legal_builder_api.dart' show stripStyleTags;
import '../legal_builder/legal_preview.dart' show LegalSelection;
import '../tools/email/email_pages_api.dart' show isQuotaMessage;
import 'settings/website_settings_api.dart' show siteDomain, toUrlName;
import 'website_builder_api.dart';
import 'website_page_html.dart';
import 'website_preview.dart';

/// page.jsx SUCCESS_MESSAGES.
const websiteSuccessMessages = [
  /*tr*/ '🎉 {name} is ready! Your website has been crafted and saved.',
  /*tr*/ "✅ {name} created! Review it in the preview and publish when you're happy.",
  /*tr*/ '🚀 {name} is live in your workspace — give it a look and make it yours.',
  /*tr*/ '📄 {name} has been generated! Tweak it with AI or publish as-is.',
  /*tr*/ '⚡ Done! {name} is ready for your review on the right.',
  /*tr*/ '🎯 {name} saved successfully! You can now edit or publish it.',
  /*tr*/ '✨ Your {name} has been created and is looking great!',
  /*tr*/ "📝 {name} is ready! Ask me to customize any section you'd like.",
  /*tr*/ '🔥 {name} generated! Let me know if you want any changes.',
  /*tr*/ '💼 {name} has been saved to your account — check the preview.',
  /*tr*/ '🌟 Excellent! {name} has been created and stored in your workspace.',
  /*tr*/ '🎊 {name} is ready to go! Feel free to ask for edits anytime.',
  /*tr*/ '🏆 {name} created successfully! This is a solid foundation for your site.',
];

/// getRandomSuccessMessage.
String websiteSuccessMessage(String name) =>
    websiteSuccessMessages[Random().nextInt(websiteSuccessMessages.length)]
        .trf({'name': name.isEmpty ? 'Your website'.tr : name});

/// useEditorAutosave's status.
enum AutosaveStatus { idle, saving, saved, error }

/// The site's address as a full URL. `item.website_url` can come joined without
/// its dot ("nexorawoxelosites.com"), which the web's View Live then opens as
/// it is; a custom domain is left alone.
String websiteAddress(String raw) {
  final url = raw.trim();
  if (url.isEmpty) return '';
  final m = RegExp(r'^(https?://)?([^/?#]+)(.*)$', caseSensitive: false).firstMatch(url);
  if (m == null) return url;
  var host = m[2]!;
  final name = host.toLowerCase().endsWith(siteDomain) ? host.substring(0, host.length - siteDomain.length) : '';
  if (name.isNotEmpty && !name.endsWith('.')) host = '$name.$siteDomain';
  return '${m[1] ?? 'https://'}$host${m[3]}';
}

/// The website builder's state and every request it makes: page.jsx's
/// websiteData / chatHistory / editMode and ChatPanel.jsx's request flow.
///
/// ── What a save needs ─────────────────────────────────────────────────────
/// A save replaces a whole page on the server, so it goes out only when
///  * the page showing is the server's whole copy ([WebsitePage.complete]);
///  * that very draw finished loading and was read once ([_baseline]);
///  * what it reads now differs from the last read that was saved;
///  * and it is written to the page that was drawn, whatever was picked since.
/// The autosave also needs a real edit ([hasUnsavedChanges]), and stands down
/// while anything else is writing the site.
class WebsiteBuilderSession extends ChangeNotifier {
  WebsiteBuilderSession({
    required this.api,
    required this.slug,
    required this.type,
    this.pendingPrompt,
    this.isNew = false,
  }) {
    bridge
      ..onLoaded = _onLoaded
      ..onLost = _onLost
      ..onDirty = _onDirty
      ..onSelect = (s) {
        if (!editMode) return;
        selection = s;
        _notify();
      };
  }

  final WebsiteBuilderApi api;

  /// `?slug=` and `?type=`.
  final String slug;
  final String type;

  /// The staged prompt, sent once after the first load.
  String? pendingPrompt;

  /// `&new=1`: just created, so the chat opens with a success message.
  bool isNew;

  /// The model pill's choice, read when a request goes out.
  String Function() currentModel = () => '';
  void Function(String message, {bool error}) notify = (_, {error = false}) {};

  static Duration typingStep = const Duration(milliseconds: 20);
  static Duration autoSendDelay = const Duration(milliseconds: 500);
  static Duration autosaveInterval = const Duration(seconds: 15);

  /// Whether a drawn page looks itself up (websiteIdentityScript), the one
  /// request the builder adds to a page. Off in the editing test.
  static bool identifySite = true;

  /// recoverFromStaleRecord: for a record not there yet, and for a build whose
  /// connection dropped.
  static Duration recordRetry = const Duration(seconds: 2);
  static Duration buildRetry = const Duration(seconds: 5);

  /// The cover stays this long after the page has loaded.
  static const coverLinger = Duration(milliseconds: 800);

  // ── websiteData ──
  bool loaded = false;
  String? projectError;
  Object? projectId;
  Object? websiteItemId;
  String name = '';
  String contentType = '';
  String builderKind = '';
  bool isTemplate = false;
  String websiteSlug = '';
  String websiteUrl = '';
  String tempName = '';
  List<WebsitePage> pages = const [];
  WebsitePage? currentPage;
  String selectedPageName = 'index';
  bool isPublished = false;

  // ── Chat ──
  List<WebsiteChatMessage> chats = const [];
  bool isTyping = false;
  String currentMessage = '';
  bool isGenerating = false;
  List<String> _pageQueue = [];

  // ── Preview and editing ──
  final bridge = WebsitePreviewBridge();
  WebsitePreviewRequest? preview;
  bool previewLoading = true;
  bool editMode = false;
  bool openingEditor = false;
  LegalSelection? selection;
  bool hasUnsavedChanges = false;
  bool isSaving = false;
  AutosaveStatus autosaveStatus = AutosaveStatus.idle;

  // ── Other work ──
  bool isFetching = false;
  bool isPublishing = false;
  bool isOptimizingSeo = false;
  bool isViewLiveLoading = false;
  bool isDeletingPage = false;
  bool isDeletingSite = false;
  bool isApplying = false;

  /// Site Settings covers the page: nothing there is being edited, and a
  /// version restore must not be written over.
  bool autosavePaused = false;

  bool _disposed = false;
  bool _siteDeleted = false;
  int _fetchSeq = 0;
  Timer? _coverTimer;
  Timer? _autosaveTimer;
  Timer? _autoSendTimer;

  String? _lostPage;
  int _losses = 0;
  Object? _drawnFrom;
  WebsitePage? _drawnPage;
  int _revision = 0;

  /// What the drawn page read as when it was opened for editing, or at its
  /// last save. Null until it has been read.
  String? _baseline;
  int _edits = 0;
  Future<void>? _inFlight;

  List<String> get pageNames => [for (final p in pages) p.pagename];
  bool get _readsPagesByName => pagenameQueryTypes.contains(type);

  @override
  void dispose() {
    _disposed = true;
    _pageQueue = [];
    _coverTimer?.cancel();
    _autosaveTimer?.cancel();
    _autoSendTimer?.cancel();
    bridge
      ..onLoaded = null
      ..onLost = null
      ..onDirty = null
      ..onSelect = null
      ..onLink = null;
    super.dispose();
  }

  void _notify() {
    if (_disposed) return;
    _redraw();
    notifyListeners();
  }

  /// For the screen's own changes (the drawer opening).
  void changed() => _notify();

  // ── fetchProjectData ─────────────────────────────────────────────────────

  Future<void> load() => fetch();

  /// Reads the project. [preferServer] takes the server's markup even where
  /// the copy here is longer: right after a write, or on a deliberate "show me
  /// the stored page". [pagename] asks for that page alone.
  /// Returns the pages, empty when the read failed.
  Future<List<WebsitePage>> fetch({bool preferServer = false, String? pagename, bool takeChats = false}) async {
    if (type.isEmpty || slug.isEmpty) {
      projectError = 'Missing project information in URL'.tr;
      _notify();
      return const [];
    }
    final seq = ++_fetchSeq;
    isFetching = true;
    if (!loaded) projectError = null;
    _notify();
    final wanted = _readsPagesByName && (pagename ?? '').isNotEmpty ? pagename : null;
    try {
      final project = await api.fetchProject(type, slug, pagename: wanted);
      if (_disposed) return const [];
      final item = project['item'] is Map ? project['item'] as Map : const {};

      final incoming = [
        for (final row in item['pages'] is List ? item['pages'] as List : const [])
          if (row is Map) _readPage(row, preferServer: preferServer, whole: wanted != null || !_readsPagesByName),
      ];

      // One page answers for itself only; letting it replace the list would
      // leave no way to reach the others. The whole set is authoritative, which
      // is what makes a page deleted elsewhere disappear.
      final scoped = wanted != null && incoming.length == 1 && incoming.single.named(wanted);
      var all = scoped && pages.isNotEmpty ? _withPage(pages, incoming.single) : incoming;

      // Picked since: that choice stands, this answer only fills in the list.
      final superseded = seq != _fetchSeq;
      final target = superseded ? selectedPageName : (wanted ?? selectedPageName);
      var page = all.where((p) => p.named(target)).firstOrNull ?? all.firstOrNull;

      // The plain request has every page's name and no page's markup: the page
      // about to show is read by name before anything is drawn.
      if (!superseded && wanted == null && _readsPagesByName && page != null) {
        try {
          final whole = await api.fetchPage(type, slug, page.pagename);
          if (_disposed) return const [];
          if (whole != null) {
            page = whole;
            all = _withPage(all, whole);
          }
        } on ApiException catch (e) {
          debugPrint('[fetchProjectData] Page content fetch failed: $e');
        }
      }

      final description = firstText([item['description'], project['description']]).trim();
      name = firstText([item['name'], project['name'], 'My Website']);
      websiteItemId = item['id'];
      contentType = firstText([item['website_type'], project['type'], type]);
      builderKind = firstText([project['type'], type]);
      isTemplate = item['is_template'] == true || item['is_template'] == 1;
      websiteSlug = firstText([item['slug']]);
      if (websiteUrl.isEmpty) websiteUrl = websiteAddress(firstText([item['website_url'], project['url']]));
      if (tempName.isEmpty) tempName = firstText([item['temp_name']]);
      final status = item['status'];
      isPublished = status == 1 || status == '1' || status == 'published' || item['is_published'] == true;
      projectId = project['id'] ?? item['project_id'] ?? item['id'];
      pages = all;
      // The page list moved on while this one was being read.
      if (seq == _fetchSeq) {
        currentPage = page;
        if (page != null) selectedPageName = page.pagename;
      }

      _takeChats(project['chats'], description, scoped: wanted != null, force: takeChats);
      loaded = true;
      return all;
    } on ApiException catch (e) {
      if (_disposed) return const [];
      // With a site on screen the copy here is what stays; only a first read
      // that fails has nothing to show.
      if (loaded) {
        if (seq == _fetchSeq && !takeChats) notify(e.message.isEmpty ? 'Failed to load project'.tr : e.message, error: true);
      } else {
        projectError = e.message.isEmpty ? 'Failed to load project'.tr : e.message;
      }
      isGenerating = false;
      previewLoading = false;
      return const [];
    } finally {
      if (!_disposed) {
        if (seq == _fetchSeq) isFetching = false;
        _notify();
      }
    }
  }

  /// Keeps the copy here when it is longer than what came back: a truncated or
  /// still-saving answer must not blank the page. Not after a write.
  WebsitePage _readPage(Map row, {required bool preferServer, required bool whole}) {
    final built = WebsitePage.fromJson(row, complete: whole);
    final known = pages.where((p) => p.named(built.pagename)).firstOrNull;
    if (preferServer || known == null || known.htmlcode.length <= built.htmlcode.length) return built;
    return known.copyWith(id: built.id);
  }

  static List<WebsitePage> _withPage(List<WebsitePage> list, WebsitePage page) =>
      list.any((p) => p.named(page.pagename))
          ? [for (final p in list) p.named(page.pagename) ? page : p]
          : [...list, page];

  void _takeChats(Object? stored, String description, {required bool scoped, required bool force}) {
    final prompt = pendingPrompt;
    final fresh = isNew;
    pendingPrompt = null;
    isNew = false;
    final history = parseWebsiteChats(stored);
    if ((prompt ?? '').isNotEmpty) {
      // Added to any history: Home's continue card opens projects that have one.
      chats = [...history, WebsiteChatMessage(text: prompt!, isUser: true)];
      if (projectId != null && websiteItemId != null) {
        _autoSendTimer = Timer(autoSendDelay, () => unawaited(_autoSend(prompt)));
      }
    } else if (fresh) {
      final message = websiteSuccessMessage(name);
      chats = [WebsiteChatMessage(text: message, isUser: false)];
      unawaited(api.saveCreationMessage(projectId, message));
    } else if (!scoped && (force || !isTyping)) {
      // A refusal stays on screen, and an empty answer doesn't clear the thread.
      if (chats.any((m) => m.isQuotaError) || (history.isEmpty && chats.isNotEmpty)) return;
      chats = history;
    }
  }

  /// recoverFromStaleRecord: the first prompt can reach the AI before the new
  /// site can be looked up, and a build outlives its connection. Either way it
  /// finishes on the server, so wait for its pages the way a refresh would.
  Future<bool> _recover({required int retries, required Duration delay}) async {
    for (var i = 0; i <= retries; i++) {
      await Future<void>.delayed(delay);
      if (_disposed) return false;
      if ((await fetch(takeChats: true)).isNotEmpty) {
        isGenerating = false;
        previewLoading = false;
        _notify();
        return true;
      }
    }
    return false;
  }

  // ── Pages ────────────────────────────────────────────────────────────────

  /// handlePageChange: the local copy at once, then the server's.
  Future<void> selectPage(String pagename) async {
    final page = pages.where((p) => p.named(pagename)).firstOrNull;
    if (page == null) return;
    selectedPageName = page.pagename;
    currentPage = page;
    selection = null;
    if (!_readsPagesByName) return _notify();
    previewLoading = true;
    _notify();
    await fetch(pagename: page.pagename, preferServer: true);
    if (_disposed) return;
    // Nothing whole to edit: the read failed.
    if (editMode && currentPage == page && !page.complete) stopEditing();
    _uncoverSoon();
  }

  /// handlePreviewClick: the index page, or with no pages yet, another look.
  Future<void> previewIndex() async {
    if (pages.isEmpty) {
      await fetch();
      return;
    }
    await selectPage((pages.where((p) => p.named('index')).firstOrNull ?? pages.first).pagename);
  }

  /// Every page with its markup, reading the ones only the list knew of.
  Future<List<WebsitePage>> wholePages() async {
    for (final page in [...pages]) {
      if (page.complete || !_readsPagesByName) continue;
      final whole = await api.fetchPage(type, slug, page.pagename);
      if (whole == null) throw ApiException('"{page}" could not be read.'.trf({'page': page.pagename}));
      pages = _withPage(pages, whole);
    }
    // currentPage follows, so filling the list in draws nothing again.
    return pages;
  }

  // ── The drawn page ───────────────────────────────────────────────────────

  /// The effect that builds iframeDoc: a new draw only when something in the
  /// document changed. The autosave updates [pages] and not [currentPage], so
  /// it never disturbs the page being edited.
  void _redraw() {
    final page = currentPage;
    if (page == null) {
      if (preview != null) _forgetDraw();
      preview = null;
      _drawnFrom = null;
      return;
    }
    final from = (page.pagename, page.htmlcode, page.pageCss, page.pageJs, page.complete, isTemplate, name, websiteSlug, editMode);
    if (from == _drawnFrom) return;
    _drawnFrom = from;
    _forgetDraw();
    _drawnPage = page;
    _revision++;
    previewLoading = true;
    preview = WebsitePreviewRequest(
      html: websitePreviewDocument(
        htmlcode: page.htmlcode,
        pageCss: page.pageCss,
        pageJs: page.pageJs,
        revision: _revision,
        name: name,
        slug: identifySite ? websiteSlug : '',
        isTemplate: isTemplate,
      ),
      revision: _revision,
      pagename: page.pagename,
      editMode: editMode,
    );
    // Should the page never say it loaded (a stylesheet that hangs), it is
    // still better seen than covered. It can't be saved until it does.
    _coverTimer?.cancel();
    _coverTimer = Timer(const Duration(seconds: 12), _uncover);
  }

  void _forgetDraw() {
    _drawnPage = null;
    _baseline = null;
    hasUnsavedChanges = false;
    selection = null;
  }

  void _uncover() {
    if (_disposed) return;
    previewLoading = false;
    _notify();
  }

  void _uncoverSoon() {
    if (_disposed) return;
    _coverTimer?.cancel();
    _coverTimer = Timer(coverLinger, _uncover);
  }

  /// Draws the page again from its last save. The old draw's number goes with
  /// it, so its first markup can't be read and saved over newer work.
  void _onLost(int revision) {
    if (_disposed || revision != preview?.revision) return;
    final lost = hasUnsavedChanges;
    if (_lostPage != selectedPageName) _losses = 0;
    _lostPage = selectedPageName;
    if (++_losses > 3) {
      // A page that always leaves can't be edited, and is left where it went.
      _dropEdits(redraw: false);
      if (editMode) stopEditing();
      return _notify();
    }
    _adoptSaved();
    _dropEdits();
    _notify();
    if (lost) notify('The page reloaded, so edits made since the last save were lost.'.tr, error: true);
  }

  void _onLoaded(int revision) {
    if (_disposed || revision != preview?.revision) return;
    _uncoverSoon();
    if (editMode) unawaited(_takeBaseline(revision));
  }

  Future<void> _takeBaseline(int revision) async {
    final body = await _read(revision);
    if (_disposed || revision != preview?.revision || _baseline != null || body == null) return;
    // Already edited in the moment it took to read: that edit is in [body], so
    // it must still count as a change.
    _baseline = hasUnsavedChanges ? '' : body;
    _notify();
  }

  /// serializeEditedPage, or null when the page can't be read or is empty.
  Future<String?> _read(int revision) async {
    try {
      final body = stripStyleTags(await bridge.editor?.serialize(revision) ?? '').trim();
      return body.isEmpty ? null : body;
    } catch (e) {
      debugPrint('[website-edit] $e');
      return null;
    }
  }

  void _onDirty(int revision) {
    if (!editMode || revision != preview?.revision) return;
    _edits++;
    if (hasUnsavedChanges) return;
    hasUnsavedChanges = true;
    _notify();
  }

  // ── Edit mode ────────────────────────────────────────────────────────────

  /// Turns editing on over the server's whole copy of the page, read now if
  /// what is here came from a chat reply or the page list.
  Future<void> startEditing() async {
    if (editMode || openingEditor || currentPage == null) return;
    openingEditor = true;
    _adoptSaved();
    _notify();
    if (!currentPage!.complete && _readsPagesByName) await fetch(pagename: selectedPageName, preferServer: true);
    if (_disposed) return;
    openingEditor = false;
    if (currentPage?.complete ?? false) {
      editMode = true;
      _startAutosave();
    } else {
      notify("This page hasn't loaded yet. Try again in a moment.".tr, error: true);
    }
    _notify();
  }

  /// Leaves edit mode, dropping what wasn't saved.
  void stopEditing() {
    if (!editMode) return;
    editMode = false;
    _autosaveTimer?.cancel();
    autosaveStatus = AutosaveStatus.idle;
    // The web goes back to the markup from before its own autosaves here; a
    // later save of that would undo them.
    _adoptSaved();
    _notify();
  }

  void _adoptSaved() {
    final page = currentPage;
    if (page != null) currentPage = pages.where((p) => p.named(page.pagename)).firstOrNull ?? page;
  }

  /// dismissSelection.
  void closeEditor() {
    if (selection == null) return;
    selection = null;
    _notify();
    unawaited(onPage((e) => e.dismiss()));
  }

  /// Runs something on the drawn page, which can go away under the call.
  Future<void> onPage(Future<void> Function(WebsitePreviewEditor editor) run) async {
    final editor = bridge.editor;
    if (editor == null) return;
    try {
      await run(editor);
    } catch (e) {
      debugPrint('[website-edit] $e');
    }
  }

  // ── Saving ───────────────────────────────────────────────────────────────

  /// useEditorAutosave: one clock per edit session.
  void _startAutosave() {
    _autosaveTimer?.cancel();
    _autosaveTimer = Timer.periodic(autosaveInterval, (_) => unawaited(_autosave()));
  }

  /// Something else is writing the site, or is about to.
  bool get _writingElsewhere =>
      isSaving || isTyping || isGenerating || isPublishing || isApplying || isDeletingPage || isDeletingSite || _siteDeleted;

  Future<void> _autosave() async {
    if (_disposed || autosavePaused || _writingElsewhere) return;
    await flushEdits();
  }

  /// saveNow: writes a pending edit without waiting for the clock, before
  /// something reads or rewrites the page on the server.
  Future<void> flushEdits() async {
    if (_disposed || _siteDeleted || !editMode || !hasUnsavedChanges || _inFlight != null) return _inFlight ?? Future.value();
    final done = Completer<void>();
    _inFlight = done.future;
    final before = autosaveStatus;
    autosaveStatus = AutosaveStatus.saving;
    _notify();
    final result = await _persist(silent: true);
    _inFlight = null;
    done.complete();
    if (_disposed) return;
    autosaveStatus = !editMode
        ? AutosaveStatus.idle
        : switch (result) {
            _Saved.written => AutosaveStatus.saved,
            _Saved.unchanged => before,
            _Saved.failed => AutosaveStatus.error,
          };
    _notify();
  }

  /// handleSaveChanges: the one save that ends the edit session.
  Future<void> saveChanges() async {
    if (isSaving || !editMode) return;
    isSaving = true;
    _notify();
    await _inFlight;
    if (_disposed) return;
    await _persist(silent: false);
    isSaving = false;
    _notify();
  }

  /// persistCurrentPage: one function for both saves.
  Future<_Saved> _persist({required bool silent}) async {
    void fail(String reason) {
      // A failed autosave says nothing: the next tick is close and the edit is
      // still safe in the page.
      if (!silent) notify('Could not save to server: {reason}. Changes kept locally.'.trf({'reason': reason}), error: true);
    }

    final draw = preview;
    final page = _drawnPage;
    final baseline = _baseline;
    if (draw == null || page == null || !page.complete || websiteSlug.isEmpty || !draw.editMode || baseline == null) {
      fail('the page is still loading'.tr);
      return _Saved.failed;
    }
    final edits = _edits;
    final body = await _read(draw.revision);
    if (_disposed || !identical(draw, preview)) return _Saved.failed;
    if (body == null) {
      // The web sends the old markup again here and calls it saved.
      fail('the page came back empty'.tr);
      return _Saved.failed;
    }

    final saved = (pages.where((p) => p.named(page.pagename)).firstOrNull ?? page)
        .copyWith(htmlcode: body, pageCss: page.pageCss, pageJs: page.pageJs, complete: true);
    final changed = body != baseline;
    if (changed) {
      try {
        await api.savePage(websiteSlug, saved);
      } catch (e) {
        if (!_disposed) fail('$e');
        return _Saved.failed;
      }
      if (_disposed) return _Saved.written;
      // Deleted while the save was out.
      if (pages.any((p) => p.named(page.pagename))) pages = _withPage(pages, saved);
    }
    final sameDraw = identical(draw, preview);
    if (sameDraw) {
      _baseline = body;
      // Typed while the save was out: still to be saved.
      if (edits == _edits) hasUnsavedChanges = false;
    }
    if (!silent) {
      if (sameDraw) stopEditing();
      notify('Changes saved! Your edits are now live.'.tr);
    }
    return changed ? _Saved.written : _Saved.unchanged;
  }

  // ── Chat (ChatPanel.jsx) ─────────────────────────────────────────────────

  void _say(String text, {bool isUser = false}) {
    chats = [...chats, WebsiteChatMessage(text: text, isUser: isUser)];
    _notify();
  }

  Future<void> _typeOut(String text) async {
    isTyping = true;
    currentMessage = '';
    _notify();
    for (var i = 0; i < text.length; i++) {
      await Future<void>.delayed(typingStep);
      if (_disposed) return;
      currentMessage = text.substring(0, i + 1);
      _notify();
    }
    currentMessage = '';
    isTyping = false;
    _say(text);
  }

  void _quota(String text, [num? remaining]) {
    chats = [...chats, WebsiteChatMessage(text: text, isUser: false, isQuotaError: true, remaining: remaining)];
    _chatFailed(text);
  }

  /// The page's onError.
  void _chatFailed(String text) {
    isGenerating = false;
    previewLoading = false;
    _notify();
    notify(text, error: true);
  }

  /// handlePromptSubmit. [text] is the person's own words; [prompt] the same
  /// with the attachment note. False when there is no project to send it to.
  Future<bool> submit(String text, {String? prompt, List<String> images = const [], String model = ''}) async {
    final trimmed = text.trim();
    final id = projectId;
    if (trimmed.isEmpty || id == null || isTyping) return false;
    isTyping = true;
    currentMessage = '';
    chats = [...chats, WebsiteChatMessage(text: trimmed, images: images, isUser: true)];
    _notify();
    unawaited(_send(id, prompt ?? trimmed, model));
    return true;
  }

  Future<void> _send(Object id, String prompt, String model) async {
    // The AI works on the server's copy and its answer replaces the page here.
    await flushEdits();
    if (_disposed) return;
    final result = await api.sendPrompt(id, prompt,
        websiteSlug: websiteSlug, websiteId: websiteItemId, pagename: selectedPageName, model: model);
    if (_disposed) return;
    await _finish(() => _process(result));
  }

  /// handleAutoSendPrompt: the staged prompt, half a second after the load.
  Future<void> _autoSend(String prompt) async {
    final id = projectId;
    if (_disposed || id == null || isTyping) return;
    isTyping = true;
    currentMessage = '';
    _notify();
    final result = await api.sendPrompt(id, prompt,
        websiteSlug: websiteSlug, websiteId: websiteItemId, pagename: selectedPageName, model: currentModel());
    if (_disposed) return;
    await _finish(() async {
      if (result.isNetworkError) {
        if (await _recover(retries: 60, delay: buildRetry)) return;
        throw StateError(
            'We lost the connection while your website was being built. Refresh in a moment to see if it finished.'.tr);
      }
      // Not a failure: the new site's record just isn't there to look up yet.
      if (!result.success && !result.isQuotaError && RegExp(r'not\s*found', caseSensitive: false).hasMatch(result.error)) {
        if (await _recover(retries: 4, delay: recordRetry)) return;
      }
      await _process(result);
    });
  }

  Future<void> _finish(Future<void> Function() run) async {
    try {
      await run();
    } catch (e) {
      if (_disposed) return;
      final message = e is StateError ? e.message : (e is ApiException ? e.message : '$e');
      final text = message.isEmpty ? 'Sorry, something went wrong. Please try again.'.tr : message;
      final lower = text.toLowerCase();
      if (lower.contains('token') || lower.contains('run out')) {
        _quota(text);
      } else {
        _say(text);
      }
    } finally {
      if (!_disposed) {
        isTyping = false;
        currentMessage = '';
        _notify();
      }
    }
  }

  /// processAIResponse.
  Future<void> _process(WebsiteAiResult result) async {
    bool says(String phrase) =>
        result.error.toLowerCase().contains(phrase) || result.message.toLowerCase().contains(phrase);
    if (!result.success && says('reached your website limit')) {
      return _quota('You have reached your website limit. Please upgrade your plan or delete some existing projects.'.tr);
    }
    if (result.isQuotaError) return _quota(result.error, result.remaining);
    if (!result.success &&
        (says('curl error') || says('timed out') || says('took too long') || says('failed to process ai request'))) {
      _say('The AI request timed out. Please try again in a moment.'.tr);
      return _chatFailed('The AI request timed out.'.tr);
    }
    if (!result.success) throw StateError(result.error.isEmpty ? 'AI request failed'.tr : result.error);

    final raw = result.reply;
    final inner = raw['reply'] is Map ? raw['reply'] as Map : null;
    final data = raw['data'] is Map ? raw['data'] as Map : const {};
    final kind = firstText([raw['type'], inner?['type'], data['type']]);
    final text = raw['reply'] is String
        ? raw['reply'] as String
        : inner?['reply'] is String
            ? inner!['reply'] as String
            : firstText([raw['message'], inner?['message']]);
    final reply = unwrapWebsiteReply(raw);
    List<String> questions(Map? from) => [
          if (from?['questions'] is List)
            for (final q in from!['questions'] as List) '$q',
        ];
    String numbered(List<String> list) => [for (final (i, q) in list.indexed) '${i + 1}. $q'].join('\n\n');

    switch (kind) {
      case 'website_rebuild' || 'website_create' || 'page_update' || 'page_edit':
        await applyReply(reply, kind);
      case 'page_create':
        await _typeOut(text.isNotEmpty
            ? text
            : '✅ "{page}" page created successfully!'.trf({'page': firstText([raw['page'], inner?['page'], 'New'.tr])}));
        if (!_disposed) await applyReply(reply, kind);
      case 'website_plan':
        final asked = questions(inner).isNotEmpty ? questions(inner) : questions(raw);
        final summary = firstText([inner?['website_summary'], raw['website_summary']]);
        var plan = firstText([
          text,
          summary,
          if (firstText([raw['website_name']]).isNotEmpty)
            'I have a plan for "{name}". Building now...'.trf({'name': raw['website_name']}),
          "I've created a plan. Building it now...".tr,
        ]);
        if (asked.isNotEmpty) plan += '\n\n${numbered(asked)}';
        await _typeOut(plan);
      case 'page_request':
        final asked = questions(raw).isNotEmpty ? questions(raw) : questions(inner);
        await _typeOut(asked.isEmpty
            ? 'Great! I have all the info I need. Building your website...'.tr
            : asked.length == 1
                ? 'I need one more detail:\n\n{question}'.trf({'question': asked.single})
                : 'I have a few questions:\n\n{questions}'.trf({'questions': numbered(asked)}));
      default:
        final asked = questions(raw).isNotEmpty ? questions(raw) : questions(inner);
        final answer = text.isEmpty ? 'Received your request'.tr : text;
        await _typeOut(asked.isEmpty ? answer : '$answer\n\n${numbered(asked)}');
    }
  }

  // ── handleSpecialAIReply ─────────────────────────────────────────────────

  /// A reply that changed the site. The AI has saved its own pages, so nothing
  /// here writes; pages it describes are shown, and read again from the server
  /// before they can be edited.
  Future<void> applyReply(Map reply, String kind) async {
    switch (kind) {
      case 'website_rebuild':
        _say(_text(reply['reply'],
            '✅ "{name}" has been rebuilt!'.trf({'name': firstText([reply['website_name'], 'Your website'.tr])})));
        _applyPages(replyPages(reply));
      case 'website_create':
        _applyPages(replyPages(reply), select: firstText([reply['page'], 'index']));
        _say(_text(firstText([
          if (reply['reply'] is String) reply['reply'],
          reply['message'],
          websiteSuccessMessage(firstText([reply['website_name'], name])),
        ]), ''));
        final rest = reply['remaining_pages'];
        if (rest is List && rest.isNotEmpty) {
          _pageQueue = [for (final p in rest) '$p'];
          await _buildQueuedPages();
        }
      case 'page_create':
        final made = replyPages(reply).firstOrNull;
        if (made == null) break;
        final page = WebsitePage.fromJson(made, pagename: firstText([made['pagename'], made['name'], reply['page']]));
        pages = _withPage(pages, page);
        _notify();
        notify('✅ "{page}" page created successfully!'.trf({'page': page.pagename}));
      case 'page_update' || 'page_edit':
        await _applyEdit(reply);
        if (_disposed) return;
        final message = _text(firstText([if (reply['reply'] is String) reply['reply'], reply['summary']]), '✅ Page updated successfully!'.tr);
        _say(message);
        notify(message);
    }
    // Editing goes on over the server's copy, or not at all.
    if (!_disposed && editMode && !(currentPage?.complete ?? false) && _readsPagesByName) {
      await fetch(pagename: selectedPageName, preferServer: true);
      if (!_disposed && !(currentPage?.complete ?? false)) stopEditing();
    }
  }

  static String _text(Object? value, String fallback) => value is String && value.isNotEmpty ? value : fallback;

  Future<void> _applyEdit(Map reply) async {
    final data = reply['data'] is Map ? reply['data'] as Map : const {};
    final target = firstText([reply['page'], selectedPageName]);
    final known = pages.where((p) => p.named(target)).firstOrNull;
    final html = firstText([data['htmlcode']]);
    if (html.isEmpty) {
      await fetch(preferServer: true);
      return;
    }
    // The web lays the new markup over whichever page is showing, with that
    // page's id and styles. It belongs to the page the reply names.
    final css = data['page_css'] ?? data['customCss'], js = data['page_js'] ?? data['customJs'];
    final page = WebsitePage(
      id: known?.id ?? 'local-$target',
      pagename: known?.pagename ?? target,
      htmlcode: html,
      pageCss: css is String ? css : (known?.pageCss ?? ''),
      pageJs: js is String ? js : (known?.pageJs ?? ''),
      // Whole when the rest of the page was already here.
      complete: (known?.complete ?? false) || (css is String && js is String),
      raw: known?.raw ?? const {},
    );
    pages = _withPage(pages, page);
    currentPage = page;
    selectedPageName = page.pagename;
    _notify();
  }

  /// applyPagesToWebsite.
  void _applyPages(List<Map> incoming, {String? select}) {
    if (incoming.isEmpty) return;
    WebsitePage? show, first;
    final current = currentPage?.pagename;
    for (final row in incoming) {
      final pageName = firstText([row['pagename'], row['name'], 'index']);
      final known = pages.where((p) => p.named(pageName)).firstOrNull;
      final page = WebsitePage.fromJson(row, pagename: pageName, id: known?.id);
      // A row without markup says nothing about the page that is here.
      if (page.htmlcode.trim().isEmpty && known != null) continue;
      pages = _withPage(pages, page);
      first ??= page;
      if (select != null ? page.named(select) : (current != null && page.named(current))) show = page;
    }
    if (select != null) show ??= first;
    if (show != null) {
      currentPage = show;
      selectedPageName = show.pagename;
    }
    _notify();
  }

  /// createNextPage: the pages a new site still needs, one request each. Each
  /// spends AI tokens, so a refusal or leaving the builder stops the queue.
  Future<void> _buildQueuedPages() async {
    while (_pageQueue.isNotEmpty && !_disposed) {
      final pageName = _pageQueue.removeAt(0);
      final id = projectId;
      if (id == null) return;
      isTyping = true;
      _notify();
      final result = await api.sendPrompt(id, 'Create the "$pageName" page',
          websiteSlug: websiteSlug, websiteId: websiteItemId, pagename: 'index', saveChat: 'no');
      if (_disposed) return;
      if (!result.success) {
        _pageQueue = [];
        if (result.isQuotaError || isQuotaMessage(result.error)) return _quota(result.error, result.remaining);
        final message = result.error.isEmpty
            ? 'You have run out of AI tokens. Please upgrade your plan.'.tr
            : '⚠️ Failed to create the "{page}" page: {error}'.trf({'page': pageName, 'error': result.error});
        _say(message);
        return notify(message, error: true);
      }
      final reply = unwrapWebsiteReply(result.reply);
      if (reply['type'] == 'page_create') {
        await applyReply(reply, 'page_create');
      } else if (reply['type'] == 'website_create') {
        _applyPages(replyPages(reply));
        final more = reply['remaining_pages'];
        for (final p in more is List ? more : const []) {
          final wanted = '$p'.toLowerCase();
          // Built already, or waiting: never paid for twice.
          if (wanted == pageName.toLowerCase() || _pageQueue.any((q) => q.toLowerCase() == wanted)) continue;
          if (pages.any((known) => known.named(wanted) && known.htmlcode.isNotEmpty)) continue;
          _pageQueue.add('$p');
        }
      }
    }
  }

  // ── Site Settings' actions ───────────────────────────────────────────────

  bool get _hasContent => pages.any((p) => p.htmlcode.trim().isNotEmpty);
  bool get _building => isGenerating || isTyping;
  bool get canPublish => websiteSlug.isNotEmpty && !_building && (isPublished || _hasContent);
  String get publishBlockedReason => websiteSlug.isEmpty
      ? 'This site has no slug yet — save or reload the project first.'.tr
      : _building
          ? 'Please wait for your website to finish generating.'.tr
          : !isPublished && !_hasContent
              ? "There's nothing to publish yet — generate a page first.".tr
              : '';
  bool get canDeleteSite => projectId != null && !_building && !isPublishing;
  String get deleteBlockedReason => projectId == null
      ? "There's no saved site to delete yet.".tr
      : _building
          ? 'Please wait for your website to finish generating.'.tr
          : '';

  /// handlePublishToggle.
  Future<void> togglePublish() async {
    if (isPublishing || websiteSlug.isEmpty) return;
    isPublishing = true;
    _notify();
    final publish = !isPublished;
    try {
      await flushEdits();
      final data = await api.setPublished(websiteSlug, publish);
      if (_disposed) return;
      isPublished = publish;
      final project = data['project'] is Map ? data['project'] as Map : const {};
      final item = project['item'] is Map ? project['item'] as Map : const {};
      final url = firstText([item['website_url'], project['website_url'], data['website_url'], data['url'], websiteUrl]);
      if (url.isNotEmpty) {
        websiteUrl = websiteAddress(url);
      } else if (publish) {
        // The answer has no address, and a first publish has just made one.
        await fetch();
        if (_disposed) return;
      }
      notify(firstText([data['message'], publish ? 'Website published successfully!'.tr : 'Website unpublished.'.tr]));
    } on ApiException catch (e) {
      if (!_disposed) notify(e.message.isEmpty ? 'Action failed. Please try again.'.tr : e.message, error: true);
    } finally {
      isPublishing = false;
      _notify();
    }
  }

  /// handleOptimizeSeo.
  Future<void> optimizeSeo() async {
    if (isOptimizingSeo) return;
    if (websiteUrl.isEmpty) return notify('Publish your website first to optimize its SEO.'.tr, error: true);
    isOptimizingSeo = true;
    _notify();
    try {
      final message = await api.optimizeSeo(websiteUrl, projectId, websiteSlug);
      if (!_disposed) notify(message);
    } on ApiException catch (e) {
      if (!_disposed) notify(e.message.isEmpty ? 'Failed to optimize SEO.'.tr : e.message, error: true);
    } finally {
      isOptimizingSeo = false;
      _notify();
    }
  }

  /// handleViewLive's address: the known one, or asked for. Null when there is
  /// none yet (said in a toast).
  Future<String?> liveUrl() async {
    if (isViewLiveLoading) return null;
    if (websiteUrl.isEmpty) {
      isViewLiveLoading = true;
      _notify();
      try {
        final project = await api.fetchProject(type, slug);
        if (_disposed) return null;
        final item = project['item'] is Map ? project['item'] as Map : const {};
        websiteUrl = websiteAddress(firstText([item['website_url'], project['website_url'], project['url']]));
        if (websiteUrl.isEmpty) {
          notify('Website URL not available yet. Make sure the site is published.'.tr, error: true);
        }
      } on ApiException {
        if (!_disposed) notify('Could not retrieve website URL. Please try again.'.tr, error: true);
      } finally {
        isViewLiveLoading = false;
        _notify();
      }
    }
    return websiteUrl.isEmpty ? null : websiteUrl;
  }

  void urlUpdated(String url) {
    websiteUrl = websiteAddress(url);
    tempName = toUrlName(url);
    _notify();
  }

  /// handleVersionRestored: the edit in progress belongs to the version that
  /// was just replaced.
  Future<void> versionRestored() async {
    _dropEdits();
    await fetch(preferServer: true);
  }

  void _dropEdits({bool redraw = true}) {
    hasUnsavedChanges = false;
    selection = null;
    // Nothing drawn before this may be saved after it.
    _baseline = null;
    if (redraw) _drawnFrom = null;
  }

  /// handlePageDeleted, after the request. Returns the server's message.
  Future<String> deletePage(String pagename) async {
    isDeletingPage = true;
    _notify();
    try {
      // An edit saved after this would put the page back.
      await _inFlight;
      final message = await api.deletePage(projectId: projectId, slug: websiteSlug, pagename: pagename);
      if (_disposed) return message;
      pages = [for (final p in pages) if (!p.named(pagename)) p];
      if (currentPage?.named(pagename) ?? false) {
        currentPage = pages.firstOrNull;
        selectedPageName = currentPage?.pagename ?? 'index';
        if (currentPage == null) {
          stopEditing();
        } else if (!currentPage!.complete) {
          unawaited(selectPage(selectedPageName));
        }
      }
      return message;
    } finally {
      isDeletingPage = false;
      _notify();
    }
  }

  /// handleDeleteSite: DELETE /projects/{id}. Throws when refused.
  Future<void> deleteSite() async {
    final id = projectId;
    if (id == null) throw ApiException("There's no saved site to delete yet.".tr);
    isDeletingSite = true;
    _notify();
    try {
      await _inFlight;
      await api.deleteProject(id);
      _siteDeleted = true;
      _pageQueue = [];
      hasUnsavedChanges = false;
    } finally {
      isDeletingSite = false;
      _notify();
    }
  }

  /// handleApplyClone: writes the chosen pages, then reads the site again,
  /// since these endpoints have answered 200 without storing anything.
  Future<bool> applyPages(
    String mode,
    List<Map<String, dynamic>> incoming,
    List<({String from, String to})> renames,
    Map? site, {
    void Function(String label)? onProgress,
  }) async {
    if (isApplying || incoming.isEmpty) return false;
    isApplying = true;
    _notify();
    try {
      await _inFlight;
      final result = await api.applyPages(
        slug: websiteSlug,
        pages: incoming,
        mode: mode,
        site: site,
        onProgress: (batch, batches, saved, total) => onProgress?.call(batches > 1
            ? 'Saving {from}–{to} of {total}… ({batch}/{batches})'.trf({
                'from': saved + 1,
                'to': min(saved + cloneBatchSize, total),
                'total': total,
                'batch': batch,
                'batches': batches,
              })
            : ''),
      );
      if (_disposed) return false;
      if (!result.success) {
        notify(result.message, error: true);
        return false;
      }
      _dropEdits();
      final savedText = incoming.length == 1 ? '1 page saved.'.tr : '{count} pages saved.'.trf({'count': incoming.length});
      notify('$savedText'
          '${renames.isEmpty ? '' : ' ${renames.map((r) => '${r.from} → ${r.to}').join(', ')}.'}');
      unawaited(fetch(preferServer: true));
      return true;
    } finally {
      isApplying = false;
      _notify();
    }
  }
}

enum _Saved { written, unchanged, failed }

/// unwrapAIReply: the AI's object, whether it came at the top or one level in.
Map unwrapWebsiteReply(Map raw) {
  final inner = raw['reply'];
  return firstText([raw['type']]).isEmpty && inner is Map ? inner : raw;
}

/// extractReplyPages: from `pages`, or the single `data.htmlcode`.
List<Map> replyPages(Map reply) {
  final list = reply['pages'];
  if (list is List && list.isNotEmpty) return list.whereType<Map>().toList();
  final data = reply['data'];
  if (data is Map && firstText([data['htmlcode']]).isNotEmpty) {
    return [
      {...data, 'pagename': firstText([reply['page'], 'index'])},
    ];
  }
  final inner = reply['reply'];
  return inner is Map ? replyPages(inner) : const [];
}
