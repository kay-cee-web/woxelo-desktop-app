import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/popover.dart';
import '../../editors/hosted_editor_screen.dart' show hostedInAppProvider;
import '../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, showConfirmDialog, twText;
import 'editor_send_dialog.dart';
import 'email_api.dart';
import 'email_html_view.dart';
import 'email_pages_api.dart';
import 'email_widgets.dart';

/// (EmailMarketing)/email-editor/[slug]/page.jsx.
///
/// Serves `/email-editor/:slug` (optional `?type=`), the destination of the
/// campaigns list's Edit, "From scratch" and "Use" on a template.
///
/// **What the web page is.** A full-screen iframe of
/// `public/email-editor/index.html?slug=…&type=…&token=…`: Woxelo's own
/// "kayceeEditor", a jQuery drag-and-drop email builder (≈16,000 lines of
/// HTML/JS plus 160 KB of CSS) that edits the design as live DOM —
/// contenteditable text, dragged sections and columns, Pickr colour pickers,
/// an image gallery, AI section rewrites, undo/redo, zoom. Rebuilding that
/// builder in Flutter is a separate project (it needs an HTML layout and
/// editing engine the desktop doesn't have), so this screen does what the
/// task allows for an embedded web editor:
///
/// * **Native**: loading the campaign (GET /email-campaigns/get-campaign/{slug}),
///   a rendering of the design at desktop (660px) or mobile (375px) width
///   ([EmailHtmlView]), the design's HTML source (editable), Empty Page,
///   Reload, and the editor's whole Send menu — Send Now, Schedule Send, Send
///   Test Email and Save as Draft — with the same requests, validation and
///   messages as its script.
/// * **Hosted**: the visual editing surface itself. "Open visual editor"
///   opens the same `index.html` the iframe loads, with the same query (the
///   API token included, as the iframe passes it): in WebView2 on Windows
///   (hosted_editor_screen.dart), in the default browser elsewhere. Save there; the design reloads here when the app regains focus
///   (or with Reload) unless there are unsaved changes in the HTML tab.
/// * "Preview in browser" opens the exact HTML in the browser, since the
///   native rendering is an approximation.
class EmailEditorScreen extends ConsumerStatefulWidget {
  const EmailEditorScreen({super.key, required this.slug, this.type = ''});

  final String slug;

  /// The `type` query parameter, passed through to the visual editor.
  final String type;

  @override
  ConsumerState<EmailEditorScreen> createState() => _EmailEditorScreenState();
}

/// The Empty Page design.
const emptyEmailDesign = '<div class="woxelo-email-marketing-template" style="width: 660px !important; margin: auto"></div>';

enum _Tab { design, html }

class _EmailEditorScreenState extends ConsumerState<EmailEditorScreen> {
  EditorCampaign? _data;
  bool _loading = true;
  String? _error;
  final _html = TextEditingController();
  String _savedHtml = '';
  _Tab _tab = _Tab.design;
  bool _mobile = false;
  bool _saving = false;
  bool _testing = false;
  late final AppLifecycleListener _lifecycle;
  final _sendMenu = GlobalKey<PopoverState>();

  bool get _dirty => _html.text != _savedHtml;

  @override
  void initState() {
    super.initState();
    _html.addListener(_onHtml);
    _lifecycle = AppLifecycleListener(onStateChange: (s) {
      // Back from the browser: pick up what was saved there.
      if (s == AppLifecycleState.resumed && !_dirty && !_loading && _data != null) _load(silent: true);
    });
    _load();
  }

  @override
  void didUpdateWidget(EmailEditorScreen old) {
    super.didUpdateWidget(old);
    if (old.slug != widget.slug) _load();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _html.removeListener(_onHtml);
    _html.dispose();
    super.dispose();
  }

  void _onHtml() => setState(() {});

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await ref.read(emailPagesApiProvider).loadEditorCampaign(widget.slug);
      if (!mounted) return;
      setState(() {
        _data = data;
        _savedHtml = data.body;
        _html.text = data.body;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (silent) {
        showToast(context, editorErrorText(e.message, 'Could not reload the design.'.tr), error: true);
      } else {
        setState(() => _error = editorErrorText(e.message, 'Could not load this campaign.'.tr));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _reload() async {
    if (_dirty) {
      final ok = await showConfirmDialog(
        context,
        title: 'Discard unsaved changes?'.tr,
        message: 'Reloading replaces the HTML you edited here with the saved design.'.tr,
        confirmLabel: 'Reload'.tr,
        onConfirm: () async {},
      );
      if (!ok || !mounted) return;
    }
    await _load();
  }

  Future<void> _openVisualEditor() async {
    if (_dirty) {
      showToast(context, 'Save as Draft first — the visual editor opens the saved design.'.tr, error: true);
      return;
    }
    if (ref.read(hostedInAppProvider)) {
      await context.push('/email-visual-editor/${Uri.encodeComponent(widget.slug)}?type=${Uri.encodeQueryComponent(widget.type)}');
      // What was saved there.
      if (mounted) await _load(silent: true);
      return;
    }
    final ok = await ref.read(emailBrowserProvider).openVisualEditor(widget.slug, type: widget.type);
    if (!ok && mounted) showToast(context, 'Could not open the browser.'.tr, error: true);
  }

  Future<void> _previewInBrowser() =>
      ref.read(emailBrowserProvider).openHtml(_html.text, name: 'campaign-${widget.slug}');

  /// The "Empty Page" button: confirm, then a blank 660px template.
  Future<void> _emptyPage() async {
    final ok = await showConfirmDialog(
      context,
      title: 'Empty Page'.tr,
      message: 'Are you sure you want to empty everything in this page?'.tr,
      confirmLabel: 'Empty Page'.tr,
      onConfirm: () async {},
    );
    if (ok && mounted) _html.text = emptyEmailDesign;
  }

  /// kayceeEditor_aBTN_saveAsDraft.
  Future<void> _saveDraft() async {
    if (_saving) return;
    setState(() => _saving = true);
    final body = _html.text;
    try {
      final message = await ref.read(emailPagesApiProvider).saveTemplateDraft(widget.slug, body);
      if (!mounted) return;
      setState(() => _savedHtml = body);
      showToast(context, message);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 422) {
        showToast(context, 'Please fill all the fields'.tr, error: true);
      } else if (e.statusCode == 400) {
        showToast(context, e.message.isNotEmpty ? e.message : 'Something went wrong'.tr, error: true);
      } else {
        showToast(context, 'Something went wrong'.tr, error: true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// kayceeEditor_aBTN_sendTestEmailBtn.
  Future<void> _sendTest() async {
    if (_testing) return;
    setState(() => _testing = true);
    try {
      final message = await ref.read(emailPagesApiProvider).sendTestEmail(_html.text);
      if (mounted) showToast(context, message);
    } on ApiException catch (e) {
      if (mounted) {
        showToast(context, e.statusCode == 422 ? 'Please fill all the fields'.tr : 'Something went wrong'.tr, error: true);
      }
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _send({required bool schedule}) async {
    final data = _data;
    if (data == null) return;
    final message =
        await showEditorSendDialog(context, slug: widget.slug, body: _html.text, data: data, schedule: schedule);
    if (message != null && mounted) showToast(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    if (_loading && _data == null) return const _EditorLoader();
    if (_error != null && _data == null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(LucideIcons.alertCircle, size: 32, color: dark ? Tw.red400 : Tw.red500),
          const SizedBox(height: 12),
          Text(_error!, textAlign: TextAlign.center, style: twText(16, color: dark ? Tw.gray200 : Tw.gray700)),
          const SizedBox(height: 16),
          // Full-window on desktop (as on the web), so a failure needs its own way out.
          Row(mainAxisSize: MainAxisSize.min, children: [
            _ToolbarButton(label: 'Retry'.tr, icon: LucideIcons.refreshCw, onTap: _load),
            const SizedBox(width: 8),
            _ToolbarButton(
              label: 'Back to campaigns'.tr,
              icon: LucideIcons.arrowLeft,
              onTap: () => ref.read(emailLinkProvider)(context, '/email-campaigns'),
            ),
          ]),
        ]),
      );
    }
    return ColoredBox(
      color: dark ? Tw.darkBg : Tw.gray100,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _header(dark),
        _banner(dark),
        Expanded(child: _tab == _Tab.design ? _canvas(dark) : _source(dark)),
      ]),
    );
  }

  Widget _header(bool dark) {
    final c = _data?.campaign ?? const {};
    final subject = jsTruthy(c['subject']) ? jsToString(c['subject']).replaceAll(RegExp(r'^"|"$'), '') : '';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard : Tw.white,
        border: Border(bottom: BorderSide(color: dark ? Tw.darkBorder : Tw.gray200)),
      ),
      child: Row(children: [
        _IconButton(
          icon: LucideIcons.arrowLeft,
          tooltip: 'Back to campaigns'.tr,
          onTap: () => ref.read(emailLinkProvider)(context, '/email-campaigns'),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              Flexible(
                child: Text('Email Editor'.tr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: twText(16, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
              ),
              if (_dirty) ...[
                const SizedBox(width: 8),
                EmailPill(
                  label: 'Unsaved'.tr,
                  bg: dark ? tw(Tw.amber900, .3) : Tw.amber50,
                  fg: dark ? Tw.amber400 : Tw.amber700,
                ),
              ],
            ]),
            Text(subject.isNotEmpty ? subject : widget.slug,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
          ]),
        ),
        const SizedBox(width: 16),
        // The controls wrap onto a second line when the window is narrow.
        Flexible(
          flex: 4,
          child: Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              _Segmented(
                options: [('Design'.tr, LucideIcons.layoutTemplate), ('HTML', LucideIcons.codeXml)],
                selected: _tab.index,
                onChanged: (i) => setState(() => _tab = _Tab.values[i]),
              ),
              Row(mainAxisSize: MainAxisSize.min, children: [
                _IconButton(
                  icon: LucideIcons.laptop,
                  tooltip: 'Toggle Large screen view'.tr,
                  active: !_mobile,
                  onTap: () => setState(() => _mobile = false),
                ),
                _IconButton(
                  icon: LucideIcons.smartphone,
                  tooltip: 'Toggle mobile screen view'.tr,
                  active: _mobile,
                  onTap: () => setState(() => _mobile = true),
                ),
              ]),
              _ToolbarButton(label: 'Empty Page'.tr, icon: LucideIcons.fileX, onTap: _emptyPage),
              _ToolbarButton(
                  label: 'Preview'.tr, icon: LucideIcons.eye, tooltip: 'Preview in browser'.tr, onTap: _previewInBrowser),
              _IconButton(icon: LucideIcons.refreshCw, tooltip: 'Reload design'.tr, busy: _loading, onTap: _reload),
              _ToolbarButton(
                label: 'Open visual editor'.tr,
                icon: LucideIcons.pencilRuler,
                outlined: true,
                onTap: _openVisualEditor,
              ),
              _sendDropdown(dark),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _banner(bool dark) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        color: dark ? tw(Tw.primary900, .25) : Tw.primary50,
        child: Row(children: [
          Icon(LucideIcons.info, size: 14, color: dark ? Tw.primary300 : Tw.primary700),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              ref.watch(hostedInAppProvider)
                  ? 'Open visual editor for drag-and-drop editing. Save there, and the design reloads here when you '
                      'come back. Send, schedule, test and save drafts from this window.'.tr
                  : 'Drag-and-drop editing opens in your browser (Open visual editor). Save there — the design reloads '
                      'here when you come back. Send, schedule, test and save drafts from this window.'.tr,
              style: twText(12, color: dark ? Tw.primary300 : Tw.primary700),
            ),
          ),
        ]),
      );

  Widget _sendDropdown(bool dark) {
    final busy = _saving || _testing;
    final entries = [
      ('Send Now'.tr, LucideIcons.send, () => _send(schedule: false)),
      ('Schedule Send'.tr, LucideIcons.clock, () => _send(schedule: true)),
      ('Send Test Email'.tr, LucideIcons.mail, _sendTest),
      ('Save as Draft'.tr, LucideIcons.save, _saveDraft),
    ];
    return Popover(
      key: _sendMenu,
      targetAnchor: Alignment.bottomRight,
      followerAnchor: Alignment.topRight,
      offset: const Offset(0, 6),
      anchor: (context, toggle, open) => KeyboardTrigger(
        popover: _sendMenu,
        tooltip: 'Send options'.tr,
        builder: (hover, focused) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: hover || open ? Tw.primary700 : Tw.primary600,
            borderRadius: BorderRadius.circular(8),
            boxShadow: focused ? const [BoxShadow(color: Tw.primary300, spreadRadius: 2)] : null,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (busy) ...[const SpinIcon(size: 14, color: Tw.white), const SizedBox(width: 8)],
            Text(_saving ? 'Saving…'.tr : (_testing ? 'Sending email…'.tr : 'Send'.tr),
                style: twText(14, weight: FontWeight.w600, color: Tw.white)),
            const SizedBox(width: 6),
            const Icon(LucideIcons.chevronDown, size: 14, color: Tw.white),
          ]),
        ),
      ),
      panel: (context, close) => PopoverCard(
        width: 220,
        radius: 8,
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: MenuList(
          close: close,
          entries: [
            for (final (label, _, run) in entries) MenuEntry(label: label, disabled: busy, onSelect: run),
          ],
          itemBuilder: (context, e, highlighted) {
            final icon = entries.firstWhere((x) => x.$1 == e.label).$2;
            return Opacity(
              opacity: e.disabled ? .5 : 1,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                color: highlighted ? (dark ? Tw.darkBorder : Tw.gray100) : null,
                child: Row(children: [
                  Icon(icon, size: 16, color: dark ? Tw.gray300 : Tw.gray600),
                  const SizedBox(width: 10),
                  Expanded(child: Text(e.label, style: twText(14, color: dark ? Tw.gray200 : Tw.gray800))),
                ]),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _canvas(bool dark) {
    final html = _html.text;
    final empty = emailHtmlPlainText(html).isEmpty && !RegExp('<img', caseSensitive: false).hasMatch(html);
    return LayoutBuilder(builder: (context, box) {
      final width = math.min(_mobile ? 375.0 : 660.0, math.max(200.0, box.maxWidth - 48));
      return SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 24),
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: width,
            constraints: const BoxConstraints(minHeight: 400),
            decoration: BoxDecoration(
              color: Tw.white,
              borderRadius: BorderRadius.circular(_mobile ? 20 : 4),
              boxShadow: Tw.shadowLg,
            ),
            clipBehavior: Clip.antiAlias,
            child: empty
                ? SizedBox(
                    height: 400,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(LucideIcons.layoutTemplate, size: 36, color: Tw.gray300),
                          const SizedBox(height: 12),
                          Text('This email is empty'.tr,
                              style: twText(16, weight: FontWeight.w600, color: Tw.gray700)),
                          const SizedBox(height: 4),
                          Text('Open the visual editor to design it, or paste HTML in the HTML tab.'.tr,
                              textAlign: TextAlign.center, style: twText(14, color: Tw.gray500)),
                        ]),
                      ),
                    ),
                  )
                : EmailHtmlView(html: html),
          ),
        ),
      );
    });
  }

  Widget _source(bool dark) => Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: dark ? Tw.darkCard : Tw.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
          ),
          child: TextField(
            controller: _html,
            expands: true,
            maxLines: null,
            minLines: null,
            keyboardType: TextInputType.multiline,
            textAlignVertical: TextAlignVertical.top,
            style: TextStyle(
                fontFamily: 'monospace', fontSize: 13, height: 1.5, color: dark ? Tw.gray200 : Tw.gray800),
            cursorColor: dark ? Tw.white : Tw.gray900,
            decoration: InputDecoration(
              isCollapsed: true, contentPadding: EdgeInsets.zero,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              hintText: '<div class="woxelo-email-marketing-template">…</div>',
              hintStyle: TextStyle(fontFamily: 'monospace', fontSize: 13, color: dark ? Tw.gray500 : Tw.gray400),
            ),
          ),
        ),
      );
}

/// The web page's loader: two counter-spinning rings and "Loading Editor".
class _EditorLoader extends StatelessWidget {
  const _EditorLoader();

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return ColoredBox(
      color: dark ? Tw.darkBg : Tw.gray50,
      child: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(
            width: 96,
            height: 96,
            child: Stack(alignment: Alignment.center, children: [
              SpinIcon(icon: LucideIcons.loaderCircle, size: 96, color: Tw.primary500),
              Icon(LucideIcons.mail, size: 32, color: Tw.primary600),
            ]),
          ),
          const SizedBox(height: 24),
          Pulse(
            child: Text('Loading Editor'.tr,
                style: twText(20, weight: FontWeight.w600, color: dark ? Tw.gray200 : Tw.gray700)),
          ),
        ]),
      ),
    );
  }
}

class _IconButton extends StatelessWidget {
  const _IconButton({required this.icon, required this.tooltip, required this.onTap, this.active = false, this.busy = false});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final fg = active ? (dark ? Tw.primary300 : Tw.primary600) : (dark ? Tw.gray300 : Tw.gray600);
    return Hoverable(
      tooltip: tooltip,
      onTap: busy ? null : onTap,
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: active
              ? (dark ? tw(Tw.primary900, .4) : Tw.primary50)
              : (hover ? (dark ? Tw.darkBorder : Tw.gray100) : null),
          borderRadius: BorderRadius.circular(8),
        ),
        child: busy ? SpinIcon(size: 18, color: fg) : Icon(icon, size: 18, color: fg),
      ),
    );
  }
}

class _ToolbarButton extends StatelessWidget {
  const _ToolbarButton({required this.label, required this.icon, required this.onTap, this.outlined = false, this.tooltip});

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool outlined;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final fg = outlined ? (dark ? Tw.primary300 : Tw.primary600) : (dark ? Tw.gray200 : Tw.gray700);
    return Hoverable(
      tooltip: tooltip,
      onTap: onTap,
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: hover ? (dark ? Tw.darkBorder : Tw.gray100) : null,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: outlined ? Tw.primary500 : (dark ? Tw.darkBorder : Tw.gray200)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: fg),
          const SizedBox(width: 6),
          Text(label, style: twText(14, weight: FontWeight.w500, color: fg)),
        ]),
      ),
    );
  }
}

class _Segmented extends StatelessWidget {
  const _Segmented({required this.options, required this.selected, required this.onChanged});

  final List<(String, IconData)> options;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: dark ? Tw.darkBg : Tw.gray100,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (final (i, (label, icon)) in options.indexed)
          Hoverable(
            onTap: () => onChanged(i),
            builder: (hover) {
              final on = i == selected;
              final fg = on ? (dark ? Tw.white : Tw.gray900) : (dark ? Tw.gray400 : Tw.gray500);
              return AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: on ? (dark ? Tw.darkCard : Tw.white) : null,
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: on ? Tw.shadowSm : null,
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, size: 14, color: fg),
                  const SizedBox(width: 6),
                  Text(label, style: twText(13, weight: FontWeight.w500, color: fg)),
                ]),
              );
            },
          ),
      ]),
    );
  }
}
