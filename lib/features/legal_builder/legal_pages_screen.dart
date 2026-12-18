import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/navigation/app_links.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/widgets/form_widgets.dart' show showToast;
import '../../core/widgets/hoverable.dart';
import '../../core/widgets/pagination.dart';
import '../autopilot/legal_presets.dart';
import '../projects/widgets/react_project_card.dart' show SpinIcon, Tw, TwButton, showWoxeloDialog, twText;
import 'legal_builder_api.dart' show pendingLegalPromptProvider;
import 'legal_preview.dart';

/// legal-pages-interface/page.jsx: describe a legal document (or start from a
/// type or a template) and open it in the legal page builder. History lists
/// the ones already made.
///
/// Left out: voice input, which needs a speech engine the desktop doesn't have
/// (as on Home's composer), and the flying birds and twinkling of the sky.

typedef LegalRow = Map<String, dynamic>;

class LegalPagesApi {
  LegalPagesApi(this._api);

  final ApiClient _api;

  static ({List<LegalRow> rows, int page, int lastPage}) _page(Object? data, int page) {
    final body = data is Map ? data['data'] : null;
    final raw = body is List ? body : (body is Map ? body['data'] : null);
    int read(String key, int fallback) => body is Map ? int.tryParse('${body[key]}') ?? fallback : fallback;
    return (
      rows: raw is List ? [for (final r in raw) if (r is Map) LegalRow.from(r)] : const [],
      page: read('current_page', page),
      lastPage: read('last_page', 1),
    );
  }

  Future<({List<LegalRow> rows, int page, int lastPage})> templates(int page) async => _page(
        await _api.get('/legal-page-templates/template-display',
            query: {'page': page, 'per_page': 15}, fallback: 'Failed to load templates. Please try again.'.tr),
        page,
      );

  Future<({List<LegalRow> rows, int page, int lastPage})> history(int page) async => _page(
        await _api.get('/legal-pages',
            query: {'page': page, 'per_page': 9}, fallback: 'Failed to load legal pages. Please try again.'.tr),
        page,
      );

  /// A template's HTML.
  Future<String> templateContent(Object id) async {
    final data = await _api.get('/legal-page-templates/$id', fallback: 'Failed to load template'.tr);
    final item = data is Map ? (data['data'] ?? data) : null;
    return item is Map ? '${item['content'] ?? ''}' : '';
  }

  /// The new page's record, wherever the answer nests it.
  static ({String? slug, String? type}) _created(Object? data) {
    if (data is! Map) return (slug: null, type: null);
    final inner = data['data'];
    final record = data['legalpage'] ?? (inner is Map ? inner['legalpage'] : null) ?? inner ?? data;
    if (record is! Map) return (slug: null, type: null);
    String? s(String key) => record[key] == null || '${record[key]}'.isEmpty ? null : '${record[key]}';
    return (slug: s('slug'), type: s('type'));
  }

  Future<({String? slug, String? type})> useTemplate(String slug) async => _created(
      await _api.post('/legal-pages/template/store', body: {'slug': slug}, fallback: 'Failed to use template. Please try again.'.tr));

  /// Creates the record; the builder writes the document from the staged prompt.
  Future<({String? slug, String? type, String? message})> create(
      {required String description, required String type, required String title}) async {
    final data = await _api.post('/legal-pages/ai-store',
        body: {'message': description, 'type': type, 'title': title, 'save_chat': 'yes'},
        fallback: 'Failed to create legal page'.tr);
    final record = _created(data);
    return (
      slug: record.slug,
      type: record.type,
      message: data is Map && data['message'] is String ? data['message'] as String : null,
    );
  }
}

final legalPagesApiProvider = Provider<LegalPagesApi>((ref) => LegalPagesApi(ref.watch(apiClientProvider)));

const legalPromptWordLimit = 1000;

const _placeholders = [
  /*tr*/ 'Generate comprehensive privacy policy for e-commerce platform...',
  /*tr*/ 'Create detailed terms of service for SaaS business...',
  /*tr*/ 'Build GDPR-compliant cookie policy for marketing website...',
  /*tr*/ 'Draft customer-friendly refund policy for online store...',
  /*tr*/ 'Make professional disclaimer for consulting website...',
];

const _typeIcons = {
  'Privacy Policy': LucideIcons.shieldCheck,
  'Terms of Service': LucideIcons.fileText,
  'Data Processing Agreement': LucideIcons.fileCheck,
  'Cookie Policy': LucideIcons.lock,
  'Refund Policy': LucideIcons.creditCard,
  'Disclaimer': LucideIcons.triangleAlert,
  'Copyright Notice': LucideIcons.scale,
  'Acceptable Use Policy': LucideIcons.ban,
  'DMCA Policy': LucideIcons.info,
  'EULA': LucideIcons.users,
  'Accessibility Statement': LucideIcons.globe,
};

String _kebab(String title) => title.toLowerCase().replaceAll(RegExp(r'\s+'), '-');

/// getLegalTypeIcon: by title or its kebab form.
IconData legalTypeIcon(Object? type) {
  final t = '${type ?? ''}'.toLowerCase();
  for (final MapEntry(:key, :value) in _typeIcons.entries) {
    if (key.toLowerCase() == t || _kebab(key) == t) return value;
  }
  return LucideIcons.fileText;
}

List<String> _words(String text) => text.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();

class LegalPagesScreen extends ConsumerStatefulWidget {
  const LegalPagesScreen({super.key});

  @override
  ConsumerState<LegalPagesScreen> createState() => _LegalPagesScreenState();
}

class _LegalPagesScreenState extends ConsumerState<LegalPagesScreen> {
  final _input = TextEditingController();
  late final _focus = FocusNode(onKeyEvent: _onKey);

  bool _history = false;
  String? _selected;
  bool _showAll = false;
  bool _generating = false;
  Object? _using;

  final _templates = _Listing();
  final _pages = _Listing();

  LegalPagesApi get _api => ref.read(legalPagesApiProvider);

  @override
  void initState() {
    super.initState();
    unawaited(_load(_templates, _api.templates, 1));
  }

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load(_Listing list, Future<({List<LegalRow> rows, int page, int lastPage})> Function(int) read, int page) async {
    final seq = ++list.seq;
    setState(() {
      list.loading = true;
      list.error = null;
    });
    try {
      final next = await read(page);
      if (!mounted || seq != list.seq) return;
      setState(() {
        list
          ..rows = next.rows
          ..page = next.page
          ..lastPage = next.lastPage
          ..loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted || seq != list.seq) return;
      setState(() {
        list
          ..error = e.message
          ..loading = false;
      });
    }
  }

  void _notify(String message, {bool error = true}) {
    if (mounted) showToast(context, message, error: error);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.enter &&
        !HardwareKeyboard.instance.isShiftPressed) {
      unawaited(_submit());
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _onChanged(String value) {
    final words = _words(value);
    if (words.length > legalPromptWordLimit) {
      final kept = words.take(legalPromptWordLimit).join(' ');
      _input.value = TextEditingValue(text: kept, selection: TextSelection.collapsed(offset: kept.length));
      _notify('Message trimmed to {limit} words. Extra content was removed.'.trf({'limit': legalPromptWordLimit}));
    }
    setState(() {});
  }

  Future<void> _submit() async {
    if (_generating) return;
    final prompt = _input.text.trim();
    if (prompt.isEmpty) {
      _notify('Please enter a description'.tr);
      return;
    }
    final title = _selected ?? 'Custom Legal Document';
    final type = _selected == null ? 'custom' : _kebab(_selected!);
    setState(() => _generating = true);
    try {
      final made = await _api.create(description: prompt, type: type, title: title);
      if (!mounted) return;
      if (made.slug == null) {
        _notify('Legal page created but no slug returned. Please try again.'.tr);
        return;
      }
      // The builder reads it once on opening and writes the document.
      ref.read(pendingLegalPromptProvider.notifier).stage(prompt);
      _input.clear();
      _notify(made.message ?? 'Legal page generated successfully!'.tr, error: false);
      // The backend answers `type: null`, so what was sent stands.
      _openBuilder(made.slug!, made.type ?? type);
    } on ApiException catch (e) {
      _notify(e.message);
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  /// Replaces this screen, so Back from the builder doesn't land on a form
  /// that has already done its job.
  void _openBuilder(String slug, String type, {bool fromTemplate = false}) => context.pushReplacement(
      '/legal-page-builder/${Uri.encodeComponent(slug)}?type=${Uri.encodeQueryComponent(type)}${fromTemplate ? '&fromTemplate=1' : ''}');

  Future<void> _useTemplate(LegalRow template) async {
    if (_using != null) return;
    setState(() => _using = template['id']);
    try {
      final made = await _api.useTemplate('${template['slug'] ?? ''}');
      if (!mounted) return;
      if (made.slug == null) {
        _notify('Template created but no slug returned. Please try again.'.tr);
        return;
      }
      _openBuilder(made.slug!, made.type ?? '${template['type'] ?? 'custom'}', fromTemplate: true);
    } on ApiException catch (e) {
      _notify(e.message);
    } finally {
      if (mounted) setState(() => _using = null);
    }
  }

  Future<void> _preview(LegalRow template) async {
    final use = await showWoxeloDialog<bool>(
      context,
      barrierColor: const Color(0xB3000000),
      builder: (_) => LegalTemplatePreview(template: template),
    );
    if (use == true && mounted) unawaited(_useTemplate(template));
  }

  void _back() => context.canPop() ? context.pop() : context.go('/');

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Scaffold(
      backgroundColor: dark ? const Color(0xFF030712) : Tw.gray50,
      body: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _hero(dark),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 64, vertical: 40),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1152),
                child: _history ? _historyList(dark) : _templateList(dark),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  // ── The sky: headline, composer, document types ──────────────────────────

  Widget _hero(bool dark) => Stack(children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: dark
                  ? const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFF00010A), Color(0xFF02061A), Color(0xFF030C28), Color(0xFF051028), Color(0xFF051028)],
                      stops: [0, .2, .45, .7, 1],
                    )
                  : const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF3669EC), Color(0xFF1A2F7A), Color(0xFF1A2F7A), Color(0xFF3669EC)],
                      stops: [0, .25, .5, .75],
                    ),
            ),
          ),
        ),
        Positioned(
          top: 48,
          right: 190,
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                center: const Alignment(-.2, -.24),
                colors: dark
                    ? const [Color(0xFFFFFFFF), Color(0xFFFFF8C0), Color(0xFFF5DC60), Color(0xFFD4B830)]
                    : const [Color(0xFFFFFFFF), Color(0xFFE8F0FF), Color(0xFFB8CCF5), Color(0xFF91AFF0)],
                stops: const [0, .3, .65, 1],
              ),
            ),
          ),
        ),
        // Fades into the page below.
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 320,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: dark
                    ? const [Color(0x00030712), Color(0xFF030712)]
                    : const [Color(0x00F9FAFB), Color(0xFFF9FAFB)],
              ),
            ),
          ),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(40, 32, 40, 16),
            child: Row(children: [
              TwButton(
                onTap: _generating ? null : _back,
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(LucideIcons.arrowLeft, size: 20, color: Tw.gray200),
                  const SizedBox(width: 8),
                  Text('Back'.tr, style: twText(14, weight: FontWeight.w500, color: Tw.gray200)),
                ]),
              ),
              const Spacer(),
              TwButton(
                onTap: () => ref.read(themeModeProvider.notifier).set(dark ? ThemeMode.light : ThemeMode.dark),
                tooltip: dark ? 'Light theme'.tr : 'Dark theme'.tr,
                padding: const EdgeInsets.all(8),
                radius: 999,
                child: Icon(dark ? LucideIcons.sunMedium : LucideIcons.moon,
                    size: 24, color: dark ? const Color(0xFFEAB308) : Tw.gray200),
              ),
            ]),
          ),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 896),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 64),
                child: Column(children: [
                  _badge(),
                  const SizedBox(height: 20),
                  ShaderMask(
                    blendMode: BlendMode.srcIn,
                    shaderCallback: (rect) => const LinearGradient(
                      colors: [Tw.primary300, Color(0xFF60A5FA), Tw.primary300],
                    ).createShader(rect),
                    // Room for the g's tail, which the gradient would otherwise miss.
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text('Legal Document Generator'.tr,
                          textAlign: TextAlign.center, style: twText(48, weight: FontWeight.w700, color: Tw.white)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text('Create professional legal documents powered by AI'.tr,
                      textAlign: TextAlign.center, style: twText(18, color: dark ? Tw.gray400 : Tw.gray300)),
                  const SizedBox(height: 24),
                  Wrap(spacing: 6, children: [
                    _tab('AI Builder'.tr, LucideIcons.wandSparkles, !_history, () => setState(() => _history = false)),
                    _tab('History'.tr, LucideIcons.history, _history, () {
                      setState(() => _history = true);
                      if (_pages.rows.isEmpty) unawaited(_load(_pages, _api.history, 1));
                    }),
                  ]),
                  const SizedBox(height: 40),
                  _composer(dark),
                  const SizedBox(height: 16),
                  _types(dark),
                ]),
              ),
            ),
          ),
        ]),
      ]);

  Widget _badge() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0x33FFFFFF),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: const Color(0x33FFFFFF)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 8, height: 8, decoration: const BoxDecoration(shape: BoxShape.circle, color: Tw.primary300)),
          const SizedBox(width: 8),
          Flexible(
            child: Text('LEGAL PAGE BUILDER'.tr,
                style: twText(12, weight: FontWeight.w600, color: Tw.gray100).copyWith(letterSpacing: 1.2)),
          ),
        ]),
      );

  Widget _tab(String label, IconData icon, bool active, VoidCallback onTap) {
    final fg = active ? Tw.gray900 : const Color(0xB3FFFFFF);
    return Semantics(
      selected: active,
      button: true,
      child: TwButton(
        onTap: onTap,
        radius: 999,
        color: active ? Tw.white : null,
        hoverColor: active ? Tw.white : const Color(0x1AFFFFFF),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: fg),
          const SizedBox(width: 8),
          Text(label, style: twText(14, weight: FontWeight.w600, color: fg)),
        ]),
      ),
    );
  }

  Widget _composer(bool dark) {
    final count = _words(_input.text).length;
    final ready = count > 0 && !_generating;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: dark ? AppColors.darkPage.withValues(alpha: .8) : const Color(0xE6FFFFFF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dark ? Tw.gray800 : Tw.gray200, width: 2),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 96,
          child: _TypingHint(
            builder: (hint) => TextField(
              controller: _input,
              focusNode: _focus,
              enabled: !_generating,
              onChanged: _onChanged,
              expands: true,
              maxLines: null,
              textAlignVertical: TextAlignVertical.top,
              keyboardType: TextInputType.multiline,
              style: twText(14, color: dark ? Tw.white : Tw.gray900),
              decoration: InputDecoration(
                isCollapsed: true, contentPadding: EdgeInsets.zero,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                hintText: hint,
                hintStyle: twText(14, color: dark ? Tw.gray500 : Tw.gray400),
              ),
            ),
          ),
        ),
        Row(children: [
          Expanded(
            child: Text('$count/$legalPromptWordLimit',
                style: twText(12,
                    color: count > legalPromptWordLimit * .9
                        ? const Color(0xFFEF4444)
                        : (dark ? Tw.gray500 : Tw.gray400))),
          ),
          Semantics(
            button: true,
            label: 'Generate'.tr,
            child: TwButton(
              onTap: ready ? () => unawaited(_submit()) : null,
              tooltip: 'Generate (uses AI tokens)'.tr,
              width: 36,
              height: 36,
              alignment: Alignment.center,
              color: dark ? Tw.gray700 : Tw.gray200,
              hoverColor: dark ? Tw.gray600 : Tw.gray300,
              child: _generating
                  ? SpinIcon(size: 20, color: dark ? Tw.gray300 : Tw.gray600)
                  : Icon(LucideIcons.send, size: 20, color: dark ? Tw.gray300 : Tw.gray600),
            ),
          ),
        ]),
      ]),
    );
  }

  Widget _types(bool dark) {
    final visible = _showAll ? legalPresets : legalPresets.take(5).toList();
    return Column(children: [
      Wrap(alignment: WrapAlignment.center, spacing: 12, runSpacing: 12, children: [
        for (final t in visible)
          Builder(builder: (context) {
            final on = _selected == t.title;
            final fg = on ? Tw.white : (dark ? Tw.gray300 : Tw.gray700);
            return Semantics(
              selected: on,
              button: true,
              child: TwButton(
                onTap: _generating
                    ? null
                    : () => setState(() {
                          _selected = t.title;
                          _input.text = t.prompt;
                        }),
                radius: 999,
                color: on ? Tw.primary600 : (dark ? Tw.gray800 : Tw.white),
                hoverColor: on ? Tw.primary600 : (dark ? Tw.gray700 : Tw.gray50),
                border: on ? Tw.primary600 : (dark ? Tw.gray800 : Tw.gray200),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(legalTypeIcon(t.title), size: 16, color: fg),
                  const SizedBox(width: 8),
                  Flexible(child: Text(t.title.tr, style: twText(14, weight: FontWeight.w500, color: fg))),
                ]),
              ),
            );
          }),
      ]),
      const SizedBox(height: 12),
      _plainButton(dark, _showAll ? 'Show Less'.tr : 'Show All ({count})'.trf({'count': legalPresets.length}),
          icon: _showAll ? LucideIcons.chevronUp : LucideIcons.chevronDown,
          onTap: _generating ? null : () => setState(() => _showAll = !_showAll)),
    ]);
  }

  Widget _plainButton(bool dark, String label, {IconData? icon, VoidCallback? onTap}) => TwButton(
        onTap: onTap,
        color: dark ? Tw.gray800 : Tw.white,
        hoverColor: dark ? Tw.gray700 : Tw.gray50,
        border: dark ? Tw.gray800 : Tw.gray200,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 16, color: dark ? Tw.gray300 : Tw.gray700), const SizedBox(width: 8)],
          Text(label, style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700)),
        ]),
      );

  // ── Templates and History ────────────────────────────────────────────────

  Widget _heading(bool dark, String title, Color square, {Widget? trailing}) => Padding(
        padding: const EdgeInsets.only(bottom: 40),
        child: Row(children: [
          Container(width: 24, height: 24, decoration: BoxDecoration(color: square, borderRadius: BorderRadius.circular(4))),
          const SizedBox(width: 8),
          Expanded(child: Text(title, style: twText(24, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900))),
          ?trailing,
        ]),
      );

  Widget _state(bool dark, _Listing list, {required String loading, required Widget empty, required VoidCallback retry, required Widget Function() rows}) {
    Widget centred(List<Widget> children) =>
        Padding(padding: const EdgeInsets.symmetric(vertical: 80), child: Center(child: Column(children: children)));
    if (list.loading) {
      return centred([
        const SpinIcon(size: 32, color: Tw.primary600),
        const SizedBox(height: 16),
        Text(loading, style: twText(14, color: dark ? Tw.gray400 : Tw.gray600)),
      ]);
    }
    if (list.error != null) {
      return centred([
        Text(list.error!, textAlign: TextAlign.center, style: twText(18, color: dark ? Tw.red400 : Tw.red600)),
        const SizedBox(height: 16),
        _plainButton(dark, 'Retry'.tr, onTap: retry),
      ]);
    }
    if (list.rows.isEmpty) return centred([empty]);
    return rows();
  }

  /// Rows of equal-height cards.
  Widget _grid(List<Widget> cards, {required int columns}) => LayoutBuilder(builder: (context, box) {
        final n = box.maxWidth >= 900 ? columns : (box.maxWidth >= 600 ? 2 : 1);
        return Column(children: [
          for (var i = 0; i < cards.length; i += n)
            Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (var c = 0; c < n; c++) ...[
                    if (c > 0) const SizedBox(width: 24),
                    Expanded(child: i + c < cards.length ? cards[i + c] : const SizedBox.shrink()),
                  ],
                ]),
              ),
            ),
        ]);
      });

  Widget _pager(_Listing list, Future<({List<LegalRow> rows, int page, int lastPage})> Function(int) read) => list.lastPage > 1
      ? Pagination(
          page: list.page,
          lastPage: list.lastPage,
          disabled: list.loading,
          primaryAccent: true,
          topMargin: 16,
          onChange: (p) => unawaited(_load(list, read, p)),
        )
      : const SizedBox.shrink();

  Widget _templateList(bool dark) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _heading(dark, 'Legal Page Templates'.tr, const Color(0xFFFACC15)),
        _state(
          dark,
          _templates,
          loading: 'Loading templates...'.tr,
          empty: Text('No templates available.'.tr, style: twText(18, color: dark ? Tw.gray400 : Tw.gray600)),
          retry: () => unawaited(_load(_templates, _api.templates, _templates.page)),
          rows: () => _grid([for (final t in _templates.rows) _templateCard(dark, t)], columns: 4),
        ),
        _pager(_templates, _api.templates),
      ]);

  Widget _templateCard(bool dark, LegalRow t) {
    final using = _using != null && _using == t['id'];
    return Hoverable(
      builder: (hover) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: dark ? Tw.gray900 : Tw.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: dark ? (hover ? Tw.gray700 : Tw.gray800) : Tw.gray200),
          boxShadow: hover && !dark ? Tw.shadowXl : null,
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: const Color(0x1A10B981),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0x4D10B981)),
            ),
            child: Icon(legalTypeIcon(t['type']), size: 24, color: const Color(0xFF34D399)),
          ),
          const SizedBox(height: 16),
          _chip(dark, '${t['type'] ?? ''}'),
          const SizedBox(height: 8),
          Text('${t['name'] ?? ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: twText(18,
                  weight: FontWeight.w700,
                  color: hover ? const Color(0xFF059669) : (dark ? Tw.white : Tw.gray900))),
          const SizedBox(height: 8),
          Text('${t['description'] ?? ''}',
              maxLines: 3, overflow: TextOverflow.ellipsis, style: twText(14, color: dark ? Tw.gray400 : Tw.gray600)),
          const SizedBox(height: 16),
          const Spacer(),
          Row(children: [
            Expanded(
              child: _cardButton('Preview'.tr, LucideIcons.eye, () => unawaited(_preview(t)),
                  fg: dark ? Tw.gray300 : Tw.gray700,
                  bg: dark ? Tw.gray800 : Tw.gray100,
                  hoverBg: dark ? Tw.gray700 : Tw.gray200),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _cardButton(using ? 'Opening...'.tr : 'Use'.tr, LucideIcons.sparkles,
                  _using == null ? () => unawaited(_useTemplate(t)) : null,
                  fg: Tw.white, bg: Tw.primary600, hoverBg: Tw.primary700, spin: using),
            ),
          ]),
        ]),
      ),
    );
  }

  Widget _cardButton(String label, IconData icon, VoidCallback? onTap,
          {required Color fg, required Color bg, required Color hoverBg, bool spin = false}) =>
      TwButton(
        onTap: onTap,
        disabledOpacity: .6,
        color: bg,
        hoverColor: hoverBg,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          spin ? SpinIcon(size: 16, color: fg) : Icon(icon, size: 16, color: fg),
          const SizedBox(width: 6),
          Flexible(
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: twText(14, weight: FontWeight.w500, color: fg)),
          ),
        ]),
      );

  Widget _chip(bool dark, String label, {IconData? icon}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: dark ? Tw.gray800 : Tw.gray100, borderRadius: BorderRadius.circular(6)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 12, color: dark ? Tw.gray300 : Tw.gray700), const SizedBox(width: 6)],
          Flexible(
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: twText(12, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700)),
          ),
        ]),
      );

  Widget _historyList(bool dark) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _heading(dark, 'Recent Legal Pages'.tr, Tw.primary500,
            trailing: _plainButton(dark, 'Refresh'.tr,
                icon: LucideIcons.refreshCw,
                onTap: _pages.loading ? null : () => unawaited(_load(_pages, _api.history, _pages.page)))),
        _state(
          dark,
          _pages,
          loading: 'Loading your legal pages...'.tr,
          empty: Column(children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(color: dark ? Tw.gray800 : Tw.gray100, borderRadius: BorderRadius.circular(16)),
              child: Icon(LucideIcons.history, size: 32, color: dark ? Tw.gray500 : Tw.gray400),
            ),
            const SizedBox(height: 16),
            Text('No legal pages yet'.tr, style: twText(18, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700)),
            const SizedBox(height: 8),
            Text('Your recently generated legal documents will appear here.'.tr, style: twText(14, color: Tw.gray500)),
          ]),
          retry: () => unawaited(_load(_pages, _api.history, _pages.page)),
          rows: () => _grid([for (final p in _pages.rows) _pageCard(dark, p)], columns: 3),
        ),
        _pager(_pages, _api.history),
      ]);

  Widget _pageCard(bool dark, LegalRow p) {
    final slug = '${p['slug'] ?? p['id'] ?? ''}';
    final rawType = '${p['type'] ?? ''}';
    final type = rawType.isEmpty ? 'Legal Document' : rawType;
    final rawTitle = p['title'] ?? p['name'];
    final title = rawTitle == null ? 'Untitled'.tr : '$rawTitle';
    final published = '${p['status']}' == '1' || p['status'] == 'published';
    final date = DateTime.tryParse('${p['updated_at'] ?? p['created_at'] ?? ''}');
    final icon = legalTypeIcon(type);
    final query = '?type=${Uri.encodeQueryComponent(type)}';

    return Hoverable(
      onTap: slug.isEmpty ? null : () => AppLinks.open(context, '/legal-page-builder/$slug$query'),
      builder: (hover) => Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: dark ? Tw.gray900 : Tw.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: hover ? (dark ? Tw.gray700 : Tw.gray300) : (dark ? Tw.gray800 : Tw.gray200)),
          boxShadow: hover && !dark ? Tw.shadowXl : null,
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            height: 190,
            child: Stack(children: [
              Positioned.fill(
                child: ColoredBox(
                  color: dark ? Tw.gray800 : Tw.gray100,
                  child: Icon(icon, size: 64, color: dark ? Tw.gray600 : Tw.gray300),
                ),
              ),
              Positioned(
                top: 12,
                left: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: published ? const Color(0xE622C55E) : const Color(0xE6EAB308),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(published ? 'Published'.tr : 'Draft'.tr, style: twText(12, weight: FontWeight.w700, color: Tw.white)),
                ),
              ),
              if (slug.isNotEmpty)
                Positioned(
                  left: 8,
                  right: 8,
                  bottom: 12,
                  child: IgnorePointer(
                    ignoring: !(hover || kTouchUi),
                    child: AnimatedOpacity(
                      opacity: hover || kTouchUi ? 1 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: Row(children: [
                        Expanded(
                          child: _cardButton('Custom Edit'.tr, LucideIcons.externalLink,
                              () => AppLinks.open(context, '/website-editor/$slug$query'),
                              fg: dark ? Tw.white : Tw.gray900,
                              bg: dark ? Tw.gray700 : Tw.white,
                              hoverBg: dark ? Tw.gray600 : Tw.gray100),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _cardButton('Edit with AI'.tr, LucideIcons.wandSparkles,
                              () => AppLinks.open(context, '/legal-page-builder/$slug$query'),
                              fg: Tw.white, bg: Tw.primary600, hoverBg: Tw.primary700),
                        ),
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: twText(16,
                      weight: FontWeight.w700, color: hover ? Tw.primary600 : (dark ? Tw.white : Tw.gray900))),
              const SizedBox(height: 6),
              Row(children: [
                Expanded(child: Align(alignment: Alignment.centerLeft, child: _chip(dark, rawType.isEmpty ? 'Legal Document'.tr : rawType, icon: icon))),
                if (date != null) ...[
                  const SizedBox(width: 8),
                  Icon(LucideIcons.clock, size: 12, color: dark ? Tw.gray500 : Tw.gray400),
                  const SizedBox(width: 4),
                  Text(DateFormat('MMM d, y').format(date.toLocal()), style: twText(12, color: dark ? Tw.gray500 : Tw.gray400)),
                ],
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Listing {
  List<LegalRow> rows = const [];
  int page = 1;
  int lastPage = 1;
  bool loading = false;
  String? error;

  /// Only the newest request may answer.
  int seq = 0;
}

/// The placeholder that types itself out, holds, and deletes.
class _TypingHint extends StatefulWidget {
  const _TypingHint({required this.builder});

  final Widget Function(String hint) builder;

  @override
  State<_TypingHint> createState() => _TypingHintState();
}

class _TypingHintState extends State<_TypingHint> {
  int _index = 0;
  int _chars = 0;
  bool _deleting = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _next();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// The current placeholder in the interface language.
  String get _current => _placeholders[_index].tr;

  void _next() {
    final full = _chars == _current.length && !_deleting;
    final wait = full ? 2000 : (_deleting ? 50 : 100);
    _timer = Timer(Duration(milliseconds: wait), () {
      if (!mounted) return;
      setState(() {
        if (full) {
          _deleting = true;
        } else if (!_deleting) {
          _chars++;
        } else if (_chars > 0) {
          _chars--;
        } else {
          _deleting = false;
          _index = (_index + 1) % _placeholders.length;
        }
      });
      _next();
    });
  }

  @override
  Widget build(BuildContext context) => widget.builder('${_current.substring(0, _chars.clamp(0, _current.length))}|');
}

/// PreviewModal: the template's own document, nearly full window. Resolves
/// true when "Use Template" is pressed.
class LegalTemplatePreview extends ConsumerStatefulWidget {
  const LegalTemplatePreview({super.key, required this.template});

  final LegalRow template;

  @override
  ConsumerState<LegalTemplatePreview> createState() => _LegalTemplatePreviewState();
}

class _LegalTemplatePreviewState extends ConsumerState<LegalTemplatePreview> {
  final _bridge = LegalPreviewBridge();
  String? _content;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final content = await ref.read(legalPagesApiProvider).templateContent(widget.template['id'] as Object);
      if (mounted) setState(() => _content = content);
    } on ApiException {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final t = widget.template;
    final window = MediaQuery.sizeOf(context);
    final content = _content;
    final border = dark ? Tw.gray800 : Tw.gray200;
    final muted = dark ? Tw.gray500 : Tw.gray400;

    Widget note(String title, [String? detail]) => Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(LucideIcons.eye, size: 40, color: muted),
            const SizedBox(height: 12),
            Text(title, style: twText(14, weight: FontWeight.w500, color: muted)),
            if (detail != null) ...[const SizedBox(height: 8), Text(detail, style: twText(12, color: muted))],
          ]),
        );

    final Widget body;
    if (_failed) {
      body = note('Failed to load template'.tr);
    } else if (content == null) {
      body = Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SpinIcon(size: 32, color: Tw.primary600),
          const SizedBox(height: 12),
          Text('Assembling template...'.tr, style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray400 : Tw.gray500)),
        ]),
      );
    } else if (content.length <= 100) {
      body = note('No preview available'.tr, "This template doesn't have HTML content yet.".tr);
    } else {
      body = ref.watch(legalPreviewSurfaceProvider)(context, LegalPreviewRequest(html: content), _bridge);
    }

    return Material(
      color: dark ? const Color(0xFF030712) : Tw.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: border)),
      child: SizedBox(
        width: window.width > 1740 ? 1700 : window.width - 40,
        height: window.height * .94,
        child: Column(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: border))),
            child: Row(children: [
              Icon(legalTypeIcon(t['type']), size: 20, color: dark ? Tw.gray300 : Tw.gray600),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${t['name'] ?? ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
                  Text('${t['type'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: twText(12, color: muted)),
                ]),
              ),
              const SizedBox(width: 16),
              TwButton(
                onTap: () => Navigator.of(context).pop(true),
                color: Tw.primary600,
                hoverColor: Tw.primary700,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(LucideIcons.sparkles, size: 16, color: Tw.white),
                  const SizedBox(width: 8),
                  Text('Use Template'.tr, style: twText(14, weight: FontWeight.w500, color: Tw.white)),
                ]),
              ),
              const SizedBox(width: 8),
              TwButton(
                onTap: () => Navigator.of(context).pop(),
                tooltip: 'Close preview'.tr,
                padding: const EdgeInsets.all(8),
                hoverColor: dark ? Tw.gray800 : Tw.gray100,
                child: Icon(LucideIcons.x, size: 20, color: muted),
              ),
            ]),
          ),
          Expanded(child: body),
        ]),
      ),
    );
  }
}
