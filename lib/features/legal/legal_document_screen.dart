import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/navigation/app_links.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/widgets/hoverable.dart';
import '../chat/ai_message_text.dart';
import '../content/blog/blog_html.dart' show htmlToMarkdown;
import '../projects/widgets/react_project_card.dart' show SpinIcon, Tw, twText;

/// legal-view/legalPageSource.js: GET /projects/legal_page/{slug}, flattened.
class LegalDocument {
  const LegalDocument({
    required this.slug,
    this.title = '',
    this.name = '',
    this.type = '',
    this.description = '',
    this.htmlContent = '',
    this.customCss = '',
    this.customJs = '',
  });

  final String slug;
  final String title;
  final String name;

  /// The document kind ('dpa', 'privacy-policy'), not the project type.
  final String type;
  final String description;
  final String htmlContent;
  final String customCss;
  final String customJs;

  /// flattenLegalPage: null unless the body says `status` and has a project.
  static LegalDocument? fromJson(Object? data, String slug) {
    if (data is! Map || data['status'] != true && data['status'] != 1 || data['project'] is! Map) return null;
    final project = data['project'] as Map;
    final item = project['item'] is Map ? project['item'] as Map : const {};
    String s(Object? v) => v == null ? '' : '$v';
    String first(List<Object?> vs) => vs.map(s).firstWhere((v) => v.isNotEmpty, orElse: () => '');
    return LegalDocument(
      slug: first([item['slug'], project['slug'], slug]),
      title: first([item['title'], item['name'], project['name']]),
      name: first([item['name'], project['name']]),
      type: s(item['type']),
      description: s(item['description']),
      // htmlcode is the persisted document; content is the older field.
      htmlContent: first([item['htmlcode'], item['content']]),
      customCss: s(item['customCss']),
      customJs: s(item['customJs']),
    );
  }
}

class LegalDocumentApi {
  LegalDocumentApi(this._api);

  final ApiClient _api;

  /// Null when the API has no such document (an empty answer or a 404).
  Future<LegalDocument?> fetch(String slug) async {
    if (slug.isEmpty) return null;
    try {
      final data = await _api.get('/projects/legal_page/${Uri.encodeComponent(slug)}');
      return LegalDocument.fromJson(data, slug);
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }
}

final legalDocumentApiProvider = Provider<LegalDocumentApi>((ref) => LegalDocumentApi(ref.watch(apiClientProvider)));

/// The document's readable body: scripts, styles and the head go; the rest
/// becomes the Markdown the chat renderer draws.
String legalDocumentMarkdown(String html) {
  final body = html
      .replaceAll(RegExp(r'<(script|style|head|title)[^>]*>.*?</\1>', caseSensitive: false, dotAll: true), '')
      .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');
  return htmlToMarkdown(body);
}

/// legal/[slug]/page.jsx + legal-view/LegalPageView.jsx: a published legal
/// document, bare — no sidebar or header, since it is a document people open
/// from a footer link or a share.
///
/// The web draws the document's own HTML (with its custom CSS and JS) in an
/// iframe. The desktop has no embedded browser, so it renders the text
/// natively and offers the styled original in the browser.
class LegalDocumentScreen extends ConsumerStatefulWidget {
  const LegalDocumentScreen({super.key, required this.slug});

  final String slug;

  @override
  ConsumerState<LegalDocumentScreen> createState() => _LegalDocumentScreenState();
}

enum _State { loading, ready, missing, failed }

class _LegalDocumentScreenState extends ConsumerState<LegalDocumentScreen> {
  _State _state = _State.loading;
  LegalDocument? _doc;
  int _attempt = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(LegalDocumentScreen old) {
    super.didUpdateWidget(old);
    if (old.slug != widget.slug) _retry();
  }

  void _retry() {
    setState(() => _state = _State.loading);
    _load();
  }

  Future<void> _load() async {
    final attempt = ++_attempt;
    final slug = widget.slug;
    try {
      final doc = await ref.read(legalDocumentApiProvider).fetch(slug);
      if (!mounted || attempt != _attempt) return;
      setState(() {
        _doc = doc;
        _state = doc == null ? _State.missing : _State.ready;
      });
    } on ApiException {
      if (mounted && attempt == _attempt) setState(() => _state = _State.failed);
    }
  }

  void _back() => context.canPop() ? context.pop() : context.go('/');

  @override
  Widget build(BuildContext context) {
    // The web page is white whatever the theme: the document supplies its own look.
    return Material(
      color: Tw.white,
      child: Theme(
        data: ThemeData.light(),
        child: Column(children: [
          _bar(),
          Expanded(child: _body()),
        ]),
      ),
    );
  }

  /// A thin desktop bar: the web has the browser's own Back; a window needs one.
  Widget _bar() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Tw.gray100))),
        child: Row(children: [
          Hoverable(
            onTap: _back,
            builder: (h) => Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(LucideIcons.arrowLeft, size: 16, color: h ? Tw.primary700 : Tw.primary600),
              const SizedBox(width: 6),
              Text('Back'.tr, style: twText(14, weight: FontWeight.w500, color: h ? Tw.primary700 : Tw.primary600)),
            ]),
          ),
          const Spacer(),
          if (_state == _State.ready && (_doc?.htmlContent ?? '').isNotEmpty)
            Hoverable(
              tooltip: 'Open the styled original in your browser'.tr,
              onTap: () => AppLinks.openWeb('/legal/${Uri.encodeComponent(widget.slug)}'),
              builder: (h) => Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(LucideIcons.externalLink, size: 14, color: h ? Tw.gray900 : Tw.gray500),
                const SizedBox(width: 6),
                Text('Open in browser'.tr, style: twText(13, color: h ? Tw.gray900 : Tw.gray500)),
              ]),
            ),
        ]),
      );

  Widget _body() {
    if (widget.slug.isEmpty) return _notice(_State.missing);
    if (_state == _State.loading) {
      return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const SpinIcon(size: 28, color: Tw.gray400),
        const SizedBox(height: 12),
        Text('Loading document…'.tr, style: twText(14, color: Tw.gray500)),
      ]);
    }
    if (_state != _State.ready) return _notice(_state);
    final doc = _doc!;
    if (doc.htmlContent.isEmpty) return _notice(null);
    final title = [doc.title, doc.type].firstWhere((s) => s.isNotEmpty, orElse: () => 'Legal Document'.tr);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(32, 40, 32, 64),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: twText(32, weight: FontWeight.w700, color: Tw.gray900, lineHeight: 40)),
            const SizedBox(height: 24),
            AiMessageText(
              text: legalDocumentMarkdown(doc.htmlContent),
              style: twText(16, color: const Color(0xFF444444), lineHeight: 27),
            ),
          ]),
        ),
      ),
    );
  }

  /// Notice: missing / failed (with Try again) / empty (null).
  Widget _notice(_State? kind) {
    final (title, body) = switch (kind) {
      _State.missing => ('Document not found'.tr, 'This legal page may have been deleted, or the link is wrong.'.tr),
      _State.failed => ("Couldn't load this document".tr, 'Something went wrong fetching it. Try again in a moment.'.tr),
      _ => ('Nothing here yet'.tr, 'This document has been created but has no content written to it.'.tr),
    };
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(LucideIcons.fileWarning, size: 40, color: Tw.gray400),
          const SizedBox(height: 12),
          Text(title, style: twText(18, weight: FontWeight.w600, color: Tw.gray900)),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 448),
            child: Text(body, textAlign: TextAlign.center, style: twText(14, color: Tw.gray500)),
          ),
          if (kind == _State.failed) ...[
            const SizedBox(height: 20),
            Hoverable(
              onTap: _retry,
              builder: (h) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: h ? Tw.primary700 : Tw.primary600,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('Try again'.tr, style: twText(14, weight: FontWeight.w500, color: Tw.white)),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}
