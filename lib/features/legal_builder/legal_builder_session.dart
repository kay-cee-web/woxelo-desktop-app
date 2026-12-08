import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../core/i18n/i18n.dart';
import 'legal_builder_api.dart';

/// legal-page-builder/[slug]/page.jsx SUCCESS_MESSAGES.
const legalSuccessMessages = [
  /*tr*/ '🎉 {name} is ready! Your legal document has been crafted and saved.',
  /*tr*/ "✅ {name} created! Review it in the preview and publish when you're happy.",
  /*tr*/ '🚀 {name} is live in your workspace — give it a read and make it yours.',
  /*tr*/ '📄 {name} has been generated! Tweak it with AI or publish as-is.',
  /*tr*/ '⚡ Done! {name} is ready for your review on the right.',
  /*tr*/ '🎯 {name} saved successfully! You can now edit or publish it.',
  /*tr*/ '✨ Your {name} has been created and is looking great!',
  /*tr*/ "📝 {name} is ready! Ask me to customize any section you'd like.",
  /*tr*/ '🔥 {name} generated! Let me know if you want any changes.',
  /*tr*/ '💼 {name} has been saved to your account — check the preview.',
  /*tr*/ '🛡️ {name} is all set! Your document is legally structured and ready.',
  /*tr*/ '🌟 Excellent! {name} has been created and stored in your workspace.',
  /*tr*/ '📌 {name} pinned to your account! Open the preview to review it.',
  /*tr*/ '🎊 {name} is ready to go! Feel free to ask for edits anytime.',
  /*tr*/ "✍️ {name} drafted and saved! You're one step closer to being compliant.",
  /*tr*/ '💡 {name} has been generated! I can refine any section on request.',
  /*tr*/ '🏆 {name} created successfully! This is a solid foundation for your site.',
  /*tr*/ '🔒 {name} secured in your workspace. Review and publish when ready.',
  /*tr*/ '📋 {name} is saved! Use the chat to make it more specific to your business.',
  /*tr*/ '🎨 {name} has been crafted just for you — preview it on the right!',
];

final _random = Random();

/// getRandomSuccessMessage.
String legalSuccessMessage(String? templateName) =>
    legalSuccessMessages[_random.nextInt(legalSuccessMessages.length)]
        .trf({'name': (templateName ?? '').isEmpty ? 'Your legal document'.tr : templateName!});

/// generateClarifyingQuestions (legal-chat-panel).
List<String> legalClarifyingQuestions(String? pageSlug, String? pageType) {
  final typeLower = ((pageType ?? '').isNotEmpty ? pageType! : (pageSlug ?? '')).toLowerCase().replaceAll('-', ' ');
  final common = [
    'What is the full legal name of your business or organization?'.tr,
    'In which country (or countries) is your business primarily based or operating?'.tr,
    'Do you target or serve users from the European Union (GDPR compliance needed)?'.tr,
    'What is the main URL of your website?'.tr,
  ];
  if (typeLower.contains('privacy') || typeLower.contains('data protection')) {
    return [
      ...common,
      'What kinds of personal information do you collect from users (email, name, payment details, location, etc.)?'.tr,
      'Do you share user data with any third parties?'.tr,
      'Do you use any automated decision-making or profiling?'.tr,
    ].take(5).toList();
  }
  if (typeLower.contains('cookie')) {
    return [
      ...common,
      'Do you use advertising or marketing cookies?'.tr,
      'Do you already have a cookie consent banner?'.tr,
      'Which analytics tools do you use?'.tr,
    ].take(5).toList();
  }
  if (typeLower.contains('terms') || typeLower.contains('service') || typeLower.contains('tos')) {
    return [
      ...common,
      'Do you offer paid services, subscriptions, or digital downloads?'.tr,
      'Can users upload content or interact with others?'.tr,
      'Are there any age restrictions?'.tr,
    ].take(5).toList();
  }
  return [
    ...common,
    'What products, services, or content does your business mainly provide?'.tr,
    'Are there specific legal jurisdictions you want to emphasize?'.tr,
  ].take(4).toList();
}

/// The legal builder's state: the page's legalPageData / chatHistory /
/// isTyping / isGeneratingPage, and LegalChatPanel's request flow
/// (handleAutoProcess, handlePromptSubmit, simulateTypingEffect) with the
/// page's handleSpecialAIReply.
class LegalBuilderSession extends ChangeNotifier {
  LegalBuilderSession({
    required this.api,
    required this.slug,
    this.type,
    this.pendingPrompt,
    bool fromTemplate = false,
  }) : _createdInMemory = fromTemplate ? 'fromTemplate' : null;

  final LegalBuilderApi api;

  /// The slug the builder was opened on.
  final String slug;

  /// `?type=` from the address.
  final String? type;

  /// The staged prompt (sessionStorage's pendingLegalPagePrompt), used once.
  String? pendingPrompt;

  /// The model pill's choice, read when the auto-send goes out.
  String Function() currentModel = () => '';

  /// Per character of the typed-out replies (simulateTypingEffect's 20 ms).
  static Duration typingStep = const Duration(milliseconds: 20);

  /// The pause after a reply is typed out, before it lands in the thread.
  static Duration typingSettle = const Duration(milliseconds: 100);

  /// The auto-send waits this long after the page has loaded.
  static Duration autoSendDelay = const Duration(milliseconds: 500);

  bool loading = true;
  String? pageError;
  LegalPageData data = const LegalPageData();
  List<LegalChatMessage> chats = const [];
  bool isTyping = false;
  String currentMessage = '';
  bool isGeneratingPage = false;

  /// Bumped whenever the preview has to be redrawn from scratch (iframeKey).
  int previewKey = 0;

  /// isCreatedInMemory: null, 'fromTemplate', 'fromPrompt' or true.
  Object? _createdInMemory;
  bool _hasAutoSent = false;

  // LegalChatPanel's own copies, set as soon as the chat creates a page.
  Object? _chatProjectId;
  String? _chatSlug;

  bool _disposed = false;
  Timer? _autoTimer;

  Object? get activeProjectId => _chatProjectId ?? data.projectId;
  String get activeSlug => (_chatSlug ?? '').isNotEmpty ? _chatSlug! : data.slug;

  @override
  void dispose() {
    _disposed = true;
    _autoTimer?.cancel();
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _add(LegalChatMessage m) {
    chats = [...chats, m];
    _notify();
  }

  /// fetchLegalPageData. [force] ignores the in-memory guard.
  Future<void> load({bool force = false}) async {
    if (!force && _createdInMemory == true) return;

    if (slug.isEmpty) {
      data = LegalPageData(type: type ?? '');
      loading = false;
      _notify();
      return;
    }

    final prompt = pendingPrompt;
    pendingPrompt = null;

    loading = true;
    pageError = null;
    _notify();

    try {
      final project = await api.fetchProject(slug);
      if (_disposed) return;
      if (project == null) throw StateError('Legal page not found'.tr);

      data = LegalPageData(
        type: project.type.isNotEmpty ? project.type : (type ?? ''),
        title: project.title.isNotEmpty ? project.title : project.name,
        description: (prompt ?? '').isNotEmpty ? prompt! : project.description,
        htmlContent: project.htmlContent,
        customCss: project.customCss,
        customJs: project.customJs,
        slug: project.slug.isNotEmpty ? project.slug : slug,
        content: project.content,
        projectId: project.projectId,
        projectKind: project.projectKind,
        itemId: project.itemId,
        name: project.name,
        serverDescription: project.description,
      );

      if ((prompt ?? '').isNotEmpty) {
        // The person's own prompt as the first bubble, appended to any history,
        // and the auto-send armed.
        _createdInMemory = 'fromPrompt';
        chats = [...project.chatHistory, LegalChatMessage(text: prompt!, isUser: true, timestamp: legalClock())];
        _armAutoSend();
      } else if (_createdInMemory == 'fromTemplate') {
        _createdInMemory = true;
        final name = project.title.isNotEmpty ? project.title : (project.name.isNotEmpty ? project.name : 'Your legal document'.tr);
        final message = legalSuccessMessage(name);
        chats = [LegalChatMessage(text: message, isUser: false, timestamp: legalClock(), messageType: 'page_create')];
        unawaited(api.saveTemplateMessage(project.projectId, message));
      } else if (!force && project.chatHistory.isNotEmpty) {
        // Left alone on a forced refetch: a restore rolls back the document,
        // not the conversation.
        chats = project.chatHistory;
      }
    } catch (e) {
      pageError = e is StateError ? e.message : '$e';
      if ((pageError ?? '').isEmpty) pageError = 'Failed to load legal page'.tr;
    } finally {
      loading = false;
      if (force) previewKey++;
      _notify();
    }
  }

  /// LegalChatPanel's auto-send effect: once, half a second after load, when
  /// there is a prompt and a document type.
  void _armAutoSend() {
    if (_hasAutoSent || data.description.isEmpty || data.type.isEmpty) return;
    _hasAutoSent = true;
    final prompt = data.description;
    _autoTimer = Timer(autoSendDelay, () => unawaited(autoProcess(prompt, model: currentModel())));
  }

  // ── simulateTypingEffect ─────────────────────────────────────────────────

  Future<void> _typeOut(String text, {String? messageType, num? remaining}) async {
    isTyping = true;
    currentMessage = '';
    _notify();
    for (var i = 0; i < text.length; i++) {
      await Future<void>.delayed(typingStep);
      if (_disposed) return;
      currentMessage = text.substring(0, i + 1);
      _notify();
    }
    await Future<void>.delayed(typingSettle);
    if (_disposed) return;
    chats = [
      ...chats,
      LegalChatMessage(text: text, isUser: false, timestamp: legalClock(), messageType: messageType, remaining: remaining),
    ];
    currentMessage = '';
    isTyping = false;
    _notify();
  }

  Future<void> _typeError(Object error, String Function(String message) wrap) async {
    final info = extractLegalError(error);
    await _typeOut(
      info.isQuotaError ? info.message : wrap(info.message),
      messageType: info.isQuotaError ? 'quota_error' : 'error',
      remaining: info.remaining,
    );
  }

  // ── handleAutoProcess ────────────────────────────────────────────────────

  /// Creates the document with AI (POST /legal-pages/ai-store), then sends the
  /// person's prompt to it.
  Future<void> autoProcess(String promptText, {String model = ''}) async {
    final legalType = data.type;
    if (promptText.isEmpty || legalType.isEmpty) return;
    isTyping = true;
    currentMessage = '';
    isGeneratingPage = true;
    _notify();

    try {
      final created = await api.createAiLegalPage(legalType);
      final newProjectId = created.projectId;
      final newSlug = created.legalPage?.slug;
      final pageName = (created.legalPage?.name ?? '').isNotEmpty ? created.legalPage!.name! : legalType;
      if (newProjectId == null || newProjectId == '' || newProjectId == 0) {
        throw StateError('No project ID returned from legal page creation'.tr);
      }
      _chatProjectId = newProjectId;
      _chatSlug = newSlug;

      await applySpecialReply(created);

      final chat = await api.sendPrompt(newProjectId, promptText, legalSlug: newSlug, pageName: pageName, model: model);
      if (!chat.success) throw StateError('Failed to get AI response'.tr);

      var responseText = chat.response;
      final page = chat.page ?? legalType;
      if ((chat.isPageCreate || chat.isPageEdit) && chat.htmlContent != null) {
        // The backend generated and saved the document: just render it.
        responseText = chat.summary != null
            ? '✅ {page} ready!\n\n{summary}'.trf({'page': page, 'summary': chat.summary})
            : '✅ {page} created successfully!\n\nCheck the preview on the right.'.trf({'page': page});
        await applySpecialReply(LegalSpecialReply(
          success: true,
          htmlContent: chat.htmlContent,
          customCss: chat.customCss,
          customJs: chat.customJs,
          projectId: newProjectId,
          legalPage: LegalPageRef(slug: newSlug),
        ));
      } else if (chat.isPageCreate && chat.pageContent != null) {
        final saved = await api.createFromAiResponse(
          page: chat.page ?? pageName,
          pageContent: chat.pageContent!,
          summary: chat.summary,
          existingSlug: newSlug,
        );
        responseText = '✅ {page} created successfully!\n\nCheck the preview on the right.'.trf({'page': page});
        await applySpecialReply(LegalSpecialReply(success: true, legalPage: saved.legalPage, projectId: newProjectId));
      } else if ((chat.isPageEdit || chat.isPageRequest) &&
          (chat.questions ?? const []).isEmpty &&
          (chat.dataNeeded ?? const []).isEmpty &&
          (chat.pageContent != null || chat.summary != null)) {
        final questions = legalClarifyingQuestions(chat.page ?? pageName, chat.pageType ?? legalType);
        responseText = "Great! I've created an initial version of your {page}.\n\n"
                'To make it more accurate, could you answer these questions?\n\n'
                '{questions}'
                "\n\nJust reply with your answers — I'll update the document immediately!"
            .trf({
          'page': chat.pageType ?? pageName,
          'questions': [for (var i = 0; i < questions.length; i++) '${i + 1}. ${questions[i]}'].join('\n'),
        });
        if (chat.pageContent != null) {
          await applySpecialReply(LegalSpecialReply(
            success: true,
            content: chat.pageContent,
            projectId: newProjectId,
            legalPage: LegalPageRef(slug: newSlug),
          ));
        }
      }

      await _typeOut(responseText, messageType: _typeOf(chat));
    } catch (e) {
      await _typeError(e, (m) => '⚠️ Something went wrong: {message}\n\nPlease try again or contact support.'.trf({'message': m}));
    } finally {
      isTyping = false;
      currentMessage = '';
      isGeneratingPage = false;
      _notify();
    }
  }

  static String _typeOf(LegalAiResult r) => r.isPageCreate
      ? 'page_create'
      : r.isPageEdit
          ? 'page_edit'
          : r.isPageRequest
              ? 'page_request'
              : r.isDataRequest
                  ? 'data_request'
                  : 'answer';

  // ── handlePromptSubmit ───────────────────────────────────────────────────

  /// Sends what the person typed. [text] is their own words, [prompt] the
  /// same with the attachment note. False when it was refused before going
  /// out (no document yet), in which case the box keeps the text.
  Future<bool> submit(String text, {String? prompt, List<String> images = const [], String model = ''}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;
    final projectId = activeProjectId;
    final activePageName = data.type;

    if (projectId == null || projectId == '') {
      _add(LegalChatMessage(text: '⚠️ Please wait for the legal page to be created first.'.tr, isUser: false, timestamp: legalClock()));
      return false;
    }

    chats = [...chats, LegalChatMessage(text: trimmed, images: images, isUser: true, timestamp: legalClock())];
    isTyping = true;
    currentMessage = '';
    _notify();
    unawaited(_process(projectId, prompt ?? trimmed, activeSlug, activePageName, model));
    return true;
  }

  Future<void> _process(Object projectId, String promptForAi, String activeSlug, String activePageName, String model) async {
    try {
      final result = await api.sendPrompt(projectId, promptForAi, legalSlug: activeSlug, pageName: activePageName, model: model);
      if (!result.success) throw StateError('Failed to process request'.tr);

      var responseText = result.response;
      var messageType = 'answer';
      final page = result.page ?? activePageName;

      if ((result.isPageCreate || result.isPageEdit) && result.htmlContent != null) {
        messageType = result.isPageCreate ? 'page_create' : 'page_edit';
        responseText = result.summary != null
            ? (result.isPageCreate
                ? '✅ New document created!\n\n{summary}'.trf({'summary': result.summary})
                : '✅ Document updated!\n\n{summary}'.trf({'summary': result.summary}))
            : result.response;
        await applySpecialReply(LegalSpecialReply(
          success: true,
          htmlContent: result.htmlContent,
          customCss: result.customCss,
          customJs: result.customJs,
          projectId: projectId,
          legalPage: LegalPageRef(slug: activeSlug),
        ));
      } else if (result.isPageCreate && result.pageContent != null) {
        messageType = 'page_create';
        final saved = await api.createFromAiResponse(
          page: page,
          pageContent: result.pageContent!,
          summary: result.summary,
          existingSlug: activeSlug,
        );
        responseText = '✅ New document created!\n\n{summary}'.trf({'summary': result.summary ?? 'Check the preview on the right.'.tr});
        await applySpecialReply(LegalSpecialReply(success: true, legalPage: saved.legalPage, projectId: projectId));
      } else if (result.isPageEdit) {
        messageType = 'page_edit';
        if (result.pageContent != null) {
          final saved = await api.createFromAiResponse(
            page: page,
            pageContent: result.pageContent!,
            summary: result.summary,
            existingSlug: activeSlug,
          );
          responseText = result.summary != null
              ? '✅ Document updated!\n\n{summary}'.trf({'summary': result.summary})
              : '✅ {page} updated successfully!'.trf({'page': page});
          await applySpecialReply(LegalSpecialReply(success: true, legalPage: saved.legalPage, projectId: projectId));
        } else if (result.htmlContent != null) {
          responseText = result.summary != null ? '✅ Document updated!\n\n{summary}'.trf({'summary': result.summary}) : result.response;
          await applySpecialReply(LegalSpecialReply(
            success: true,
            htmlContent: result.htmlContent,
            projectId: projectId,
            legalPage: LegalPageRef(slug: activeSlug),
          ));
        } else {
          responseText = result.summary != null ? '✅ Document updated!\n\n{summary}'.trf({'summary': result.summary}) : result.response;
        }
      } else if (result.isDataRequest) {
        messageType = 'data_request';
        responseText = result.response;
      } else if (result.isPageRequest) {
        messageType = 'page_request';
        responseText = result.response;
      } else if (result.htmlContent != null) {
        await applySpecialReply(LegalSpecialReply(
          success: true,
          htmlContent: result.htmlContent,
          projectId: projectId,
          legalPage: LegalPageRef(slug: activeSlug),
        ));
      }

      await _typeOut(responseText, messageType: messageType);
    } catch (e) {
      await _typeError(e, (m) => '⚠️ {message}\n\nPlease try again.'.trf({'message': m}));
    } finally {
      isTyping = false;
      currentMessage = '';
      _notify();
    }
  }

  // ── handleSpecialAIReply ─────────────────────────────────────────────────

  /// A reply that carries the document: takes its HTML (fetching the page's
  /// URL when only that came back), styles, slug, type and project.
  Future<void> applySpecialReply(LegalSpecialReply reply) async {
    if (!reply.success) return;
    final lp = reply.legalPage;
    String? pick(List<String?> vs) => vs.firstWhere((v) => (v ?? '').isNotEmpty, orElse: () => null);

    var html = pick([lp?.content, lp?.htmlContent, reply.content, reply.htmlContent]) ?? '';
    if (html.isEmpty && (lp?.url ?? '').isNotEmpty) html = await api.fetchHtml(lp!.url!) ?? '';
    if (html.isEmpty || _disposed) return;

    final customCss = reply.customCss ?? lp?.customCss ?? '';
    final customJs = reply.customJs ?? lp?.customJs ?? '';
    final newSlug = lp?.slug;
    final newType = lp?.type;
    final newProjectId = reply.projectId ?? lp?.projectId;
    final templateName = pick([lp?.name, lp?.title, data.title, newType]);

    data = data.copyWith(
      htmlContent: html,
      customCss: customCss.isNotEmpty ? customCss : null,
      customJs: customJs.isNotEmpty ? customJs : null,
      content: pick([lp?.content, reply.content, data.content]),
      slug: (newSlug ?? '').isNotEmpty ? newSlug : null,
      title: pick([lp?.name, lp?.title]),
      type: (newType ?? '').isNotEmpty ? newType : null,
      projectId: newProjectId ?? data.projectId,
      itemId: lp?.id ?? data.itemId,
    );

    if (reply.isTemplateUse && newProjectId != null) {
      final message = legalSuccessMessage(templateName);
      chats = [...chats, LegalChatMessage(text: message, isUser: false, timestamp: legalClock(), messageType: 'page_create')];
      unawaited(api.saveTemplateMessage(newProjectId, message));
    }

    // The web moves the address to the new slug and marks the page as made in
    // memory so it is not refetched; the desktop keeps its state as it is.
    if ((newSlug ?? '').isNotEmpty && (newType ?? '').isNotEmpty && newSlug != slug) _createdInMemory = true;

    previewKey++;
    _notify();
  }

  /// handleSaveChanges' success: the saved body becomes the document.
  void applySavedBody(String html) {
    data = data.copyWith(htmlContent: html);
    previewKey++;
    _notify();
  }
}
