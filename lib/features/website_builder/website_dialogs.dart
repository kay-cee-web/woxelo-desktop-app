import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../projects/widgets/react_project_card.dart' show SpinIcon, Tw, TwButton, WoxeloDialogBusy, showWoxeloDialog, twText;
import 'website_builder_api.dart';
import 'website_jobs.dart';
import 'website_page_html.dart';
import 'website_preview.dart';

/// The dialogs of the builder: DeletePageDialog.jsx,
/// CloneUrlDialog.jsx, BuildWebsiteDialog.jsx with PagesApplyPanel.jsx, and
/// ApplyModeDialog.jsx.

// ── Shared pieces ───────────────────────────────────────────────────────────

class _Shell extends StatelessWidget {
  const _Shell({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.subtitle,
    required this.body,
    required this.footer,
    this.onClose,
    this.width = 448,
    this.height,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String subtitle;
  final Widget body;
  final Widget footer;

  /// Null hides the ✕.
  final VoidCallback? onClose;
  final double width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final line = BorderSide(color: dark ? Tw.gray800 : Tw.gray200);
    return Container(
      width: width,
      height: height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark ? Tw.gray900 : Tw.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.fromBorderSide(line),
        boxShadow: Tw.shadow2xl,
      ),
      child: Column(
        mainAxisSize: height == null ? MainAxisSize.min : MainAxisSize.max,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: BoxDecoration(border: Border(bottom: line)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
                child: Icon(icon, size: 16, color: iconColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: twText(16, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
                  const SizedBox(height: 2),
                  Text(subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
                ]),
              ),
              if (onClose != null)
                Semantics(
                  button: true,
                  label: 'Close'.tr,
                  child: Hoverable(
                    tooltip: 'Close'.tr,
                    onTap: onClose,
                    builder: (h) => Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: h ? (dark ? Tw.gray800 : Tw.gray100) : null,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(LucideIcons.x, size: 16, color: Tw.gray400),
                    ),
                  ),
                ),
            ]),
          ),
          if (height == null) Flexible(child: body) else Expanded(child: body),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: BoxDecoration(border: Border(top: line)),
            child: footer,
          ),
        ],
      ),
    );
  }
}

class _Cancel extends StatelessWidget {
  const _Cancel({required this.onTap, this.label});

  final VoidCallback? onTap;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return TwButton(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      hoverColor: dark ? Tw.gray800 : Tw.gray100,
      child: Text(label ?? 'Cancel'.tr, style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray600)),
    );
  }
}

/// A footer's main button. Long labels (a page's name) shorten.
class _Primary extends StatelessWidget {
  const _Primary({required this.label, required this.onTap, this.busy = false, this.danger = false, this.icon});

  final String label;
  final VoidCallback? onTap;
  final bool busy;
  final bool danger;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => TwButton(
        onTap: onTap,
        color: danger ? Tw.red600 : Tw.primary600,
        hoverColor: danger ? Tw.red700 : Tw.primary700,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (busy) ...[
            const SpinIcon(size: 16, color: Tw.white),
            const SizedBox(width: 8),
          ] else if (icon != null) ...[
            Icon(icon, size: 16, color: Tw.white),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Text(label,
                overflow: TextOverflow.ellipsis, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
          ),
        ]),
      );
}

enum _Tone { gray, amber, red }

/// A tinted note.
class _Note extends StatelessWidget {
  const _Note(this.text, {this.tone = _Tone.gray, this.icon});

  final String text;
  final _Tone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final (bg, border, fg, mark) = switch (tone) {
      _Tone.gray => (dark ? Tw.gray800 : Tw.gray50, dark ? Tw.gray700 : Tw.gray200, dark ? Tw.gray300 : Tw.gray600, Tw.gray500),
      _Tone.amber => dark
          ? (Tw.amber900.withValues(alpha: .2), Tw.amber800, Tw.amber200, Tw.amber400)
          : (Tw.amber50, Tw.amber200, Tw.amber800, Tw.amber600),
      _Tone.red =>
        dark ? (Tw.red900.withValues(alpha: .2), Tw.red800, Tw.red200, Tw.red400) : (Tw.red50, Tw.red200, Tw.red800, Tw.red600),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8), border: Border.all(color: border)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (icon != null) ...[
          Padding(padding: const EdgeInsets.only(top: 1), child: Icon(icon, size: 16, color: mark)),
          const SizedBox(width: 10),
        ],
        Expanded(child: Text(text, style: twText(12, color: fg))),
      ]),
    );
  }
}

InputDecoration _field(BuildContext context, String hint, {Color focus = Tw.primary500}) {
  final dark = context.isDark;
  OutlineInputBorder line(Color c) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: c));
  return InputDecoration(
    isDense: true,
    filled: true,
    fillColor: dark ? Tw.gray900 : Tw.white,
    hintText: hint,
    hintStyle: twText(14, color: Tw.gray400),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    border: line(dark ? Tw.gray700 : Tw.gray200),
    enabledBorder: line(dark ? Tw.gray700 : Tw.gray200),
    focusedBorder: line(focus),
  );
}

String _cap(String name) => name.isEmpty ? '' : name[0].toUpperCase() + name.substring(1);

/// "1 page" / "{count} pages" as whole strings for translators.
String _pages(int n) => n == 1 ? '1 page'.tr : '{count} pages'.trf({'count': n});

(Color, Color) _redMark(bool dark) =>
    (dark ? Tw.red400 : Tw.red600, dark ? Tw.red900.withValues(alpha: .2) : Tw.red50);

// ── DeletePageDialog.jsx ────────────────────────────────────────────────────

/// Pick a page, then confirm by name. [onDelete] returns the server's message;
/// the future resolves with it once the page is gone, or null.
Future<String?> showDeletePageDialog(
  BuildContext context, {
  required List<String> pages,
  required String currentPage,
  required Future<String> Function(String pagename) onDelete,
}) =>
    showWoxeloDialog<String>(
      context,
      barrierColor: const Color(0x80000000),
      builder: (_) => _DeletePageDialog(pages: pages, currentPage: currentPage, onDelete: onDelete),
    );

class _DeletePageDialog extends StatefulWidget {
  const _DeletePageDialog({required this.pages, required this.currentPage, required this.onDelete});

  final List<String> pages;
  final String currentPage;
  final Future<String> Function(String pagename) onDelete;

  @override
  State<_DeletePageDialog> createState() => _DeletePageDialogState();
}

class _DeletePageDialogState extends State<_DeletePageDialog> {
  String? _selected;
  bool _confirming = false;
  bool _deleting = false;
  String _error = '';

  Future<void> _primary() async {
    final page = _selected;
    if (page == null || _deleting) return;
    if (!_confirming) return setState(() => _confirming = true);
    setState(() {
      _deleting = true;
      _error = '';
    });
    final busy = WoxeloDialogBusy.of(context)?..value = true;
    try {
      final message = await widget.onDelete(page);
      if (mounted) Navigator.of(context).pop(message);
    } catch (e) {
      if (!mounted) return;
      busy?.value = false;
      setState(() {
        _deleting = false;
        _error = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final (fg, bg) = _redMark(dark);
    final close = _deleting ? null : () => Navigator.of(context).pop();
    return _Shell(
      icon: LucideIcons.trash2,
      iconColor: fg,
      iconBg: bg,
      title: 'Delete page'.tr,
      subtitle: 'Choose the page you want to remove from your website.'.tr,
      onClose: close ?? () {},
      body: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Flexible(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 256),
            child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(8), children: [
              if (widget.pages.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text('This website has no pages yet.'.tr,
                      textAlign: TextAlign.center, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
                ),
              for (final page in widget.pages) _row(page, dark),
            ]),
          ),
        ),
        if (_confirming)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: _Note(
              'Delete "{page}"? This permanently removes the page and its content. This can\'t be undone.'
                  .trf({'page': _cap(_selected!)}),
              tone: _Tone.amber,
              icon: LucideIcons.triangleAlert,
            ),
          ),
        if (_error.isNotEmpty)
          Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: _Note(_error, tone: _Tone.red)),
      ]),
      footer: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        _Cancel(onTap: close),
        const SizedBox(width: 8),
        Flexible(
          child: _Primary(
            label: _deleting
                ? 'Deleting…'.tr
                : _confirming
                    ? 'Yes, delete "{page}"'.trf({'page': _cap(_selected!)})
                    : 'Delete page'.tr,
            danger: true,
            busy: _deleting,
            onTap: _selected == null || _deleting ? null : () => unawaited(_primary()),
          ),
        ),
      ]),
    );
  }

  Widget _row(String page, bool dark) {
    final on = _selected == page;
    final fg = on ? (dark ? Tw.red300 : Tw.red700) : (dark ? Tw.gray200 : Tw.gray700);
    return TwButton(
      onTap: _deleting
          ? null
          : () => setState(() {
                _selected = page;
                // The confirmation on screen must be for the page chosen.
                _confirming = false;
              }),
      color: on ? (dark ? Tw.red900.withValues(alpha: .2) : Tw.red50) : null,
      hoverColor: on ? null : (dark ? Tw.gray800 : Tw.gray50),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(children: [
        Icon(on ? LucideIcons.circleDot : LucideIcons.circle, size: 16, color: on ? Tw.red500 : Tw.gray400),
        const SizedBox(width: 10),
        Icon(LucideIcons.fileText, size: 16, color: fg.withValues(alpha: .6)),
        const SizedBox(width: 10),
        Expanded(child: Text(_cap(page), overflow: TextOverflow.ellipsis, style: twText(14, color: fg))),
        if (page.toLowerCase() == widget.currentPage.toLowerCase())
          Text('CURRENT'.tr, style: twText(10, weight: FontWeight.w600, color: dark ? Tw.gray500 : Tw.gray400)),
      ]),
    );
  }
}

// ── ApplyModeDialog.jsx ─────────────────────────────────────────────────────

typedef _Mode = ({
  String id,
  String label,
  IconData icon,
  _Tone tone,
  String Function(int incoming) summary,
  String Function(int existing) detail,
  String confirm,
});

/// MODE_DETAILS, least destructive first.
final _modes = <_Mode>[
  (
    id: cloneMerge,
    label: /*tr*/ 'Merge',
    icon: LucideIcons.layers,
    tone: _Tone.gray,
    summary: (n) => 'Add these {pages} to your website.'.trf({'pages': _pages(n)}),
    detail: (n) => (n == 1
            ? 'Nothing is removed. Your 1 existing page stays exactly as it is, '
                'and any cloned page whose name is already taken comes in with a number after it.'
                .tr
            : 'Nothing is removed. Your {count} existing pages stay exactly as they are, '
                'and any cloned page whose name is already taken comes in with a number after it.'
                .trf({'count': n})),
    confirm: /*tr*/ 'Add the pages',
  ),
  (
    id: cloneReplace,
    label: /*tr*/ 'Replace',
    icon: LucideIcons.archive,
    tone: _Tone.amber,
    summary: (n) => 'These {pages} become your website.'.trf({'pages': _pages(n)}),
    detail: (n) => (n == 1
            ? 'Your 1 current page is archived rather than deleted — it stops appearing '
                'on the site but the content is kept and can be brought back.'
                .tr
            : 'Your {count} current pages are archived rather than deleted — they stop appearing '
                'on the site but the content is kept and can be brought back.'
                .trf({'count': n})),
    confirm: /*tr*/ 'Replace the pages',
  ),
  (
    id: cloneSync,
    label: /*tr*/ 'Sync',
    icon: LucideIcons.refreshCw,
    tone: _Tone.red,
    summary: (n) => 'Your website becomes exactly these {pages}.'.trf({'pages': _pages(n)}),
    detail: (n) => n > 0
        ? 'All {pages} currently on the site will be permanently deleted — not archived. This cannot be undone.'
            .trf({'pages': _pages(n)})
        : "Anything already on the site that isn't in this clone is permanently deleted.".tr,
    confirm: /*tr*/ 'Delete the rest and save',
  ),
];

/// Writes the chosen pages. Resolves whether they were stored; [progress] takes
/// the button's label while several requests run.
typedef ApplyWebsitePages = Future<bool> Function(
  String mode,
  List<Map<String, dynamic>> pages,
  List<({String from, String to})> renames,
  Map? site,
  void Function(String label) progress,
);

class _ApplyModeDialog extends StatefulWidget {
  const _ApplyModeDialog({
    required this.mode,
    required this.incoming,
    required this.existing,
    required this.renames,
    required this.onSave,
  });

  final _Mode mode;
  final int incoming;
  final int existing;
  final List<({String from, String to})> renames;
  final Future<bool> Function(void Function(String label) progress) onSave;

  @override
  State<_ApplyModeDialog> createState() => _ApplyModeDialogState();
}

class _ApplyModeDialogState extends State<_ApplyModeDialog> {
  bool _saving = false;
  String _label = '';

  Future<void> _save() async {
    setState(() => _saving = true);
    final busy = WoxeloDialogBusy.of(context)?..value = true;
    var ok = false;
    try {
      ok = await widget.onSave((label) {
        if (mounted) setState(() => _label = label);
      });
    } finally {
      busy?.value = false;
      if (mounted) {
        if (ok) {
          Navigator.of(context).pop(true);
        } else {
          setState(() => _saving = false);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final m = widget.mode;
    final (fg, bg) = switch (m.tone) {
      _Tone.red => _redMark(dark),
      _Tone.amber => (dark ? Tw.amber400 : Tw.amber600, dark ? Tw.amber900.withValues(alpha: .2) : Tw.amber50),
      _Tone.gray => (dark ? Tw.primary400 : Tw.primary600, dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50),
    };
    return _Shell(
      icon: m.icon,
      iconColor: fg,
      iconBg: bg,
      title: m.label.tr,
      subtitle: m.summary(widget.incoming),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Note(m.detail(widget.existing), tone: m.tone, icon: m.tone == _Tone.red ? LucideIcons.triangleAlert : null),
          if (m.id == cloneMerge && widget.renames.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                  'Renamed to avoid a clash: {names}'
                      .trf({'names': widget.renames.map((r) => '${r.from} → ${r.to}').join(', ')}),
                  style: twText(11, color: dark ? Tw.gray400 : Tw.gray500)),
            ),
        ]),
      ),
      footer: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        _Cancel(onTap: _saving ? null : () => Navigator.of(context).pop(false)),
        const SizedBox(width: 8),
        Flexible(
          child: _Primary(
            label: _saving ? (_label.isEmpty ? 'Saving…'.tr : _label) : m.confirm.tr,
            busy: _saving,
            danger: m.tone == _Tone.red,
            onTap: _saving ? null : () => unawaited(_save()),
          ),
        ),
      ]),
    );
  }
}

// ── CloneUrlDialog.jsx and BuildWebsiteDialog.jsx ───────────────────────────

/// "Clone website": a URL, the crawl, then which pages to bring in.
Future<void> showCloneWebsiteDialog(
  BuildContext context, {
  required List<String> existingPages,
  required ApplyWebsitePages onApply,
  void Function(String message)? onError,
}) =>
    showWoxeloDialog<void>(
      context,
      barrierColor: const Color(0x80000000),
      builder: (_) => WebsitePagesDialog(clones: true, existingPages: existingPages, onApply: onApply, onError: onError),
    );

/// "Build website": a description, the writing, then which pages to bring in.
Future<void> showBuildWebsiteDialog(
  BuildContext context, {
  required String websiteName,
  required List<String> existingPages,
  required ApplyWebsitePages onApply,
  void Function(String message)? onError,
}) =>
    showWoxeloDialog<void>(
      context,
      barrierColor: const Color(0x80000000),
      builder: (_) => WebsitePagesDialog(
        clones: false,
        websiteName: websiteName,
        existingPages: existingPages,
        onApply: onApply,
        onError: onError,
      ),
    );

/// The two dialogs differ in their form and how a page is drawn; the progress,
/// the page list and the three ways of applying it are the same.
///
/// The backdrop does nothing: a stray click must not throw away a typed
/// address, a job under way or pages that took tokens to write. (The web's
/// build dialog does close on it.)
class WebsitePagesDialog extends ConsumerStatefulWidget {
  const WebsitePagesDialog({
    super.key,
    required this.clones,
    required this.existingPages,
    required this.onApply,
    this.websiteName = '',
    this.onError,
  });

  final bool clones;
  final String websiteName;
  final List<String> existingPages;
  final ApplyWebsitePages onApply;
  final void Function(String message)? onError;

  /// BuildWebsiteDialog.jsx EXAMPLES.
  static const examples = [
    /*tr*/ 'A homepage for a dental clinic called BrightSmile in Lagos',
    /*tr*/ 'An About page telling our story as a family-run bakery',
    /*tr*/ 'A Services page for a law firm — corporate, property and family law',
    /*tr*/ 'A Contact page with a form, opening hours and a map placeholder',
  ];

  @override
  ConsumerState<WebsitePagesDialog> createState() => _WebsitePagesDialogState();
}

class _WebsitePagesDialogState extends ConsumerState<WebsitePagesDialog> {
  late final WebsiteJob _job;
  final _text = TextEditingController();
  final _max = TextEditingController(text: '$cloneDefaultPages');
  String _localError = '';
  int _shown = 0;

  /// The pages to bring in, by position.
  Set<int> _take = {};
  int _count = 0;

  @override
  void initState() {
    super.initState();
    final api = ref.read(websiteJobsApiProvider);
    _job = (widget.clones
        ? WebsiteJob.clone(api, onError: widget.onError)
        : WebsiteJob.build(api,
            websiteName: widget.websiteName, existingPages: widget.existingPages, onError: widget.onError))
      ..addListener(_onJob);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) WoxeloDialogBusy.of(context)?.value = true;
    });
  }

  @override
  void dispose() {
    _job
      ..removeListener(_onJob)
      ..dispose();
    _text.dispose();
    _max.dispose();
    super.dispose();
  }

  void _onJob() {
    if (!mounted) return;
    setState(() {
      // New pages come in ticked; what was unticked stays so.
      if (_job.pages.length < _count) {
        _take = {};
        _shown = _count = 0;
      }
      for (; _count < _job.pages.length; _count++) {
        _take.add(_count);
      }
    });
  }

  void _close() => Navigator.of(context).pop();

  void _submit() {
    if (_job.running) return;
    final problem = widget.clones
        ? cloneProblem(_text.text, _max.text)
        : _text.text.trim().length < 10
            ? "Say a little more about the page — the business, what it does, who it's for.".tr
            : null;
    setState(() => _localError = problem ?? '');
    if (problem != null) return;
    unawaited(widget.clones
        ? _job.startClone(_text.text, int.tryParse(_max.text) ?? cloneDefaultPages)
        : _job.startBuild(_text.text.trim()));
  }

  List<Map<String, dynamic>> get _incoming =>
      [for (final (i, p) in _job.pages.indexed) if (_take.contains(i)) p];

  Future<void> _apply(_Mode mode) async {
    final incoming = _incoming;
    final renamed = renameIncoming(widget.existingPages, incoming);
    final merge = mode.id == cloneMerge;
    final site = _job.result['site'];
    final done = await showWoxeloDialog<bool>(
      context,
      barrierColor: const Color(0x99000000),
      builder: (_) => _ApplyModeDialog(
        mode: mode,
        incoming: incoming.length,
        existing: widget.existingPages.length,
        renames: renamed.renames,
        // Merge sends clashes renamed. In the other two nothing is left to
        // clash with, so the pages keep their names.
        onSave: (progress) => widget.onApply(
          mode.id,
          merge ? renamed.pages : incoming,
          merge ? renamed.renames : const [],
          site is Map ? site : null,
          progress,
        ),
      ),
    );
    if ((done ?? false) && mounted) _close();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final done = _job.done && !_job.running;
    final size = MediaQuery.sizeOf(context);
    final n = _job.pages.length;
    final clones = widget.clones;
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
      child: FocusScope(
        autofocus: true,
        child: _Shell(
          width: done ? 1152 : 512,
          height: done ? size.height * .88 : null,
          icon: done
              ? (clones ? LucideIcons.circleCheck : LucideIcons.sparkles)
              : (clones ? LucideIcons.link : LucideIcons.wandSparkles),
          iconColor: done
              ? (dark ? Tw.emerald400 : Tw.emerald600)
              : (dark ? Tw.primary400 : Tw.primary600),
          iconBg: done
              ? (dark ? Tw.emerald900.withValues(alpha: .2) : Tw.emerald50)
              : (dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50),
          title: clones
              ? (done ? 'Clone ready'.tr : 'Enter your website URL'.tr)
              : (done ? 'Page ready'.tr : 'Build a website'.tr),
          subtitle: clones
              ? (done
                  ? '{pages} from {source} — pick one to preview it.'
                      .trf({'pages': _pages(n), 'source': firstText([_job.result['source']])})
                  : "We'll rebuild the site so you can edit it here.".tr)
              : (done
                  ? firstText([_job.result['reply'], '{pages} generated — preview before saving.'.trf({'pages': _pages(n)})])
                  : "Describe the page you want and it'll be written for you.".tr),
          onClose: _close,
          body: done
              ? _result(dark)
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: dark ? Tw.gray800.withValues(alpha: .4) : Tw.gray50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: dark ? Tw.gray800 : Tw.gray200),
                      ),
                      child: _job.running ? _progress(dark) : (clones ? _cloneForm(dark) : _buildForm(dark)),
                    ),
                    if (_localError.isNotEmpty || _job.error.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: _Note(_localError.isNotEmpty ? _localError : _job.error, tone: _Tone.red),
                      ),
                  ]),
                ),
          footer: _footer(dark, done),
        ),
      ),
    );
  }

  Widget _progress(bool dark) {
    final p = _job.progress;
    final status = _job.status;
    final clones = widget.clones;
    final muted = twText(12, color: dark ? Tw.gray400 : Tw.gray500);
    return Column(children: [
      SpinIcon(size: 24, color: dark ? Tw.primary400 : Tw.primary600),
      const SizedBox(height: 12),
      Text(
        p != null
            ? 'Writing {page}…'.trf({'page': p.pagename})
            : status == 'starting'
                ? (clones ? 'Starting the clone…'.tr : 'Starting…'.tr)
                : status == 'queued'
                    ? 'Queued — waiting for a worker…'.tr
                    : (clones ? 'Crawling the site…'.tr : 'Writing the page…'.tr),
        textAlign: TextAlign.center,
        style: twText(14, weight: FontWeight.w500, color: dark ? Tw.white : Tw.gray900),
      ),
      if (p != null)
        Text('Page {current} of {total}'.trf({'current': p.current, 'total': p.total}),
            style: twText(12, weight: FontWeight.w500, color: dark ? Tw.primary400 : Tw.primary600)),
      const SizedBox(height: 6),
      // The web says "you can close this and come back", and then starts over.
      Text(
        clones
            ? 'This usually takes one to three minutes. Keep this open — {time} elapsed.'
                .trf({'time': formatElapsed(_job.elapsed)})
            : p != null
                ? 'Each page takes 30 seconds to two minutes. Keep this open until they are done. {time} on this page.'
                    .trf({'time': formatElapsed(_job.elapsed)})
                : 'Usually 30 seconds to two minutes. {time} on this page.'.trf({'time': formatElapsed(_job.elapsed)}),
        textAlign: TextAlign.center,
        style: muted,
      ),
    ]);
  }

  Widget _formTitle(bool dark, IconData icon, String title, String side) => Row(children: [
        Icon(icon, size: 16, color: dark ? Tw.primary400 : Tw.primary600),
        const SizedBox(width: 8),
        Expanded(
          child: Text(title, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
        ),
        Text(side, style: twText(12, color: dark ? Tw.gray500 : Tw.gray400)),
      ]);

  Widget _cloneForm(bool dark) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _formTitle(dark, LucideIcons.globe, 'URL', 'Public pages only'.tr),
        const SizedBox(height: 8),
        TextField(
          controller: _text,
          autofocus: true,
          keyboardType: TextInputType.url,
          style: twText(14, color: dark ? Tw.white : Tw.gray900),
          decoration: _field(context, 'https://yourwebsite.com'),
          onChanged: (_) => setState(() => _localError = ''),
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Flexible(
            child: Text('Max pages to clone'.tr,
                style: twText(12, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray600)),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 80,
            child: TextField(
              controller: _max,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: twText(14, color: dark ? Tw.white : Tw.gray900),
              decoration: _field(context, '$cloneDefaultPages'),
              onChanged: (_) => setState(() => _localError = ''),
              onSubmitted: (_) => _submit(),
            ),
          ),
          const SizedBox(width: 12),
          Text('1–$clonePageLimit', style: twText(12, color: dark ? Tw.gray500 : Tw.gray400)),
        ]),
        const SizedBox(height: 8),
        Text(
          "We'll follow the site's own links and bring back what we find, up to this many pages. Larger crawls take longer.".tr,
          style: twText(12, color: dark ? Tw.gray400 : Tw.gray500),
        ),
      ]);

  Widget _buildForm(bool dark) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _formTitle(dark, LucideIcons.wandSparkles, 'What should this page be?'.tr, 'One page at a time'.tr),
        const SizedBox(height: 8),
        TextField(
          controller: _text,
          autofocus: true,
          minLines: 4,
          maxLines: 8,
          inputFormatters: [LengthLimitingTextInputFormatter(4000)],
          style: twText(14, color: dark ? Tw.white : Tw.gray900),
          decoration: _field(context, 'A homepage for a nail studio in London — services, pricing, booking call to action…'.tr),
          onChanged: (_) => setState(() => _localError = ''),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final example in WebsitePagesDialog.examples)
            TwButton(
              onTap: () => setState(() {
                _text.text = example.tr;
                _localError = '';
              }),
              radius: 999,
              border: dark ? Tw.gray700 : Tw.gray200,
              hoverColor: dark ? Tw.gray800 : Tw.white,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: Text(example.tr.length > 46 ? '${example.tr.substring(0, 46)}…' : example.tr,
                  style: twText(11, color: dark ? Tw.gray300 : Tw.gray600)),
            ),
        ]),
        const SizedBox(height: 12),
        Text(
          "The more specific you are — the business, the tone, what matters to customers — the less you'll have to edit afterwards.".tr,
          style: twText(12, color: dark ? Tw.gray400 : Tw.gray500),
        ),
      ]);

  Widget _footer(bool dark, bool done) {
    final ready = widget.clones ? _text.text.trim().isNotEmpty : _text.text.trim().length >= 10;
    final n = _job.pages.length;
    final existing = widget.existingPages.length;
    final left = _incoming.fold<int>(
        0, (sum, p) => sum + (p['external_scripts'] is List ? (p['external_scripts'] as List).length : 0));
    return Row(mainAxisAlignment: MainAxisAlignment.end, children: [
      if (done)
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              [
                widget.clones
                    ? (n == 1
                        ? '{selected} of 1 cloned page selected'.trf({'selected': _take.length})
                        : '{selected} of {count} cloned pages selected'.trf({'selected': _take.length, 'count': n}))
                    : (n == 1
                        ? '{selected} of 1 new page selected'.trf({'selected': _take.length})
                        : '{selected} of {count} new pages selected'.trf({'selected': _take.length, 'count': n})),
                if (existing > 0) 'this site has {count}'.trf({'count': existing}),
              ].join(' · '),
              style: twText(12, color: dark ? Tw.gray400 : Tw.gray500),
            ),
            if (widget.clones && left > 0)
              Text(
                  left == 1
                      ? "1 external script won't carry over — add it under Site Settings.".tr
                      : "{count} external scripts won't carry over — add them under Site Settings.".trf({'count': left}),
                  style: twText(12, color: dark ? Tw.amber400 : Tw.amber600)),
          ]),
        ),
      _Cancel(onTap: _close, label: _job.running ? 'Close'.tr : 'Cancel'.tr),
      if (done)
        for (final mode in _modes) ...[
          const SizedBox(width: 8),
          _modeButton(mode, dark),
        ]
      else ...[
        const SizedBox(width: 8),
        _Primary(
          label: widget.clones
              ? (_job.running ? 'Cloning…'.tr : 'Clone'.tr)
              : (_job.running ? 'Building…'.tr : 'Build page'.tr),
          icon: widget.clones ? null : LucideIcons.wandSparkles,
          busy: _job.running,
          onTap: ready && !_job.running ? _submit : null,
        ),
      ],
    ]);
  }

  Widget _modeButton(_Mode mode, bool dark) {
    final onTap = _take.isEmpty ? null : () => unawaited(_apply(mode));
    if (mode.tone == _Tone.gray) return _Primary(label: mode.label.tr, icon: mode.icon, onTap: onTap);
    final danger = mode.tone == _Tone.red;
    final fg = danger ? (dark ? Tw.red400 : Tw.red600) : (dark ? Tw.gray200 : Tw.gray700);
    return TwButton(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      border: danger ? (dark ? Tw.red800 : Tw.red200) : (dark ? Tw.gray700 : Tw.gray200),
      hoverColor: danger ? (dark ? Tw.red900.withValues(alpha: .2) : Tw.red50) : (dark ? Tw.gray800 : Tw.gray50),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(mode.icon, size: 16, color: fg),
        const SizedBox(width: 8),
        Text(mode.label.tr, style: twText(14, weight: FontWeight.w600, color: fg)),
      ]),
    );
  }

  // ── PagesApplyPanel.jsx ──

  Widget _result(bool dark) {
    final pages = _job.pages;
    final page = pages[_shown < pages.length ? _shown : 0];
    final renames = renameIncoming(widget.existingPages, _incoming).renames;
    final muted = dark ? Tw.gray500 : Tw.gray400;
    final externals = page['external_scripts'] is List ? (page['external_scripts'] as List).length : 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 256,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: dark ? Tw.gray800.withValues(alpha: .4) : Tw.gray50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
                ),
                child: ListView(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
                    child: Row(children: [
                      Expanded(
                        child: Text(
                          [
                            widget.clones ? 'FROM THE CLONE'.tr : 'JUST GENERATED'.tr,
                            '${_take.length}/${pages.length}',
                          ].join(' · '),
                          overflow: TextOverflow.ellipsis,
                          style: twText(10, weight: FontWeight.w600, color: muted),
                        ),
                      ),
                      _link('All'.tr, dark ? Tw.primary400 : Tw.primary600,
                          () => setState(() => _take = {for (var i = 0; i < pages.length; i++) i})),
                      Text(' | ', style: twText(11, color: muted)),
                      _link('None'.tr, dark ? Tw.gray400 : Tw.gray500, () => setState(() => _take = {})),
                    ]),
                  ),
                  for (final (i, p) in pages.indexed) _pageRow(i, p, renames, dark),
                ]),
              ),
            ),
            if (widget.clones) ...[
              if (pages.length >= _job.maxPages)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: _Note('The crawl stopped at {count} pages, so this may not be the whole site.'
                      .trf({'count': _job.maxPages})),
                ),
              const SizedBox(height: 12),
              _Note(
                "A clone is a starting point. Republishing another party's copy, images and branding as your own is copyright infringement.".tr,
                tone: _Tone.amber,
                icon: LucideIcons.triangleAlert,
              ),
            ] else if (_job.remainingPages.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: _Note('Still to build: {pages}. Run Build website again for each — '
                        'one page per run keeps them from being cut short.'
                    .trf({'pages': _job.remainingPages.join(', ')})),
              ),
          ]),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Icon(LucideIcons.globe, size: 14, color: muted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(firstText([page['url'], clonedPageName(page)]),
                    overflow: TextOverflow.ellipsis, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
              ),
              if (externals > 0)
                Text((externals == 1 ? '1 external script'.tr : '{count} external scripts'.trf({'count': externals})).toUpperCase(),
                    style: twText(10, weight: FontWeight.w600, color: muted)),
            ]),
            const SizedBox(height: 8),
            Expanded(child: _PagePicture(html: widget.clones ? buildIsolatedPageHtml(page) : buildGeneratedPageHtml(page))),
            const SizedBox(height: 8),
            Text(
              widget.clones
                  ? 'A live render of the cloned page, isolated from the builder. Links are inert.'.tr
                  : "Rendered with the builder's stylesheets, the same way the canvas will show it.".tr,
              style: twText(11, color: muted),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _link(String label, Color color, VoidCallback onTap) => Hoverable(
        onTap: onTap,
        builder: (h) => Text(label, style: twText(11, color: color, decoration: h ? TextDecoration.underline : null)),
      );

  Widget _pageRow(int i, Map<String, dynamic> page, List<({String from, String to})> renames, bool dark) {
    final name = clonedPageName(page);
    final on = _take.contains(i);
    final active = i == _shown;
    final renamed = on ? renames.where((r) => r.from == name).firstOrNull : null;
    final fg = active ? (dark ? Tw.primary300 : Tw.primary700) : (dark ? Tw.gray200 : Tw.gray700);
    void toggle() => setState(() => _take = on ? ({..._take}..remove(i)) : {..._take, i});
    return Container(
      decoration: BoxDecoration(
        color: active ? (dark ? Tw.primary900.withValues(alpha: .3) : Tw.primary50) : null,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(children: [
        Semantics(
          checked: on,
          label: on ? 'Exclude {page}'.trf({'page': name}) : 'Include {page}'.trf({'page': name}),
          child: SizedBox(
            width: 32,
            height: 36,
            child: Checkbox(value: on, onChanged: (_) => toggle(), visualDensity: VisualDensity.compact),
          ),
        ),
        Expanded(
          child: Hoverable(
            onTap: () => setState(() => _shown = i),
            builder: (_) => Opacity(
              opacity: on ? 1 : .5,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 8, 8, 8),
                child: Row(children: [
                  Icon(LucideIcons.fileText, size: 16, color: fg.withValues(alpha: .6)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(name,
                        overflow: TextOverflow.ellipsis,
                        style: twText(14,
                            weight: active ? FontWeight.w500 : null,
                            color: fg,
                            decoration: on ? null : TextDecoration.lineThrough)),
                  ),
                  if (renamed != null)
                    Flexible(
                      child: Text('→ ${renamed.to}',
                          overflow: TextOverflow.ellipsis,
                          style: twText(10, weight: FontWeight.w600, color: dark ? Tw.amber400 : Tw.amber600)),
                    ),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// PagePreviewFrame: the page at 1280 px, scaled down to fit, so its own
/// breakpoints show the desktop layout.
class _PagePicture extends ConsumerWidget {
  const _PagePicture({required this.html});

  final String html;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draw = ref.watch(websiteSnippetSurfaceProvider);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Tw.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: context.isDark ? Tw.gray700 : Tw.gray200),
      ),
      child: LayoutBuilder(
        builder: (context, box) => box.maxWidth <= 0 || box.maxHeight <= 0
            ? const SizedBox.shrink()
            : FittedBox(
                fit: BoxFit.fill,
                child: SizedBox(
                  width: 1280,
                  height: box.maxHeight * 1280 / box.maxWidth,
                  child: Builder(builder: (context) => draw(context, html)),
                ),
              ),
      ),
    );
  }
}
