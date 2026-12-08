import 'dart:async';

import 'package:flutter/material.dart';
import '../../core/i18n/i18n.dart';
import '../../core/widgets/scroll_to_end.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../../core/widgets/popover.dart';
import '../chat/chat_kit.dart';
import '../home/composer/builder_models.dart';
import '../home/composer/composer_pill_dropdown.dart';
import '../projects/widgets/react_project_card.dart' show SpinIcon, Tw, twText;
import '../react_builder/builder_chrome.dart'
    show LoaderDots, builderHeaderHeight, chatPanelDefaultWidth, chatPanelMaxWidth, chatPanelMinWidth, chatPanelTransition;
import '../react_builder/react_chat_panel.dart'
    show ChatPrefill, builderGalleryPickerProvider, chatWordLimit, maxChatImages;
import 'website_builder_api.dart' show WebsiteChatMessage;
import 'website_builder_session.dart';

/// ChatPanel.jsx SLASH_COMMANDS: the Visual Edit menu.
const websiteQuickCommands = [
  (
    label: '/rebuild page',
    icon: LucideIcons.refreshCw,
    description: /*tr*/ 'Rebuild the current page from scratch',
    prompt: 'Please rebuild the current page from scratch with a fresh, modern design while keeping the same content and purpose.',
  ),
  (
    label: '/rebuild website',
    icon: LucideIcons.globe,
    description: /*tr*/ 'Rebuild the entire website',
    prompt: 'Please rebuild the entire website with a fresh, modern design while keeping the same content structure and purpose.',
  ),
  (
    label: '/change text color',
    icon: LucideIcons.palette,
    description: /*tr*/ 'Change the text color scheme',
    prompt: 'Please change the text color scheme of the website. Suggest a modern, accessible color palette for headings, body text, and accent text.',
  ),
  (
    label: '/change name',
    icon: LucideIcons.penLine,
    description: /*tr*/ 'Change the website or business name',
    prompt: 'I would like to change the website name. Please update all instances of the current name across the website.',
  ),
  (
    label: '/add section',
    icon: LucideIcons.layoutTemplate,
    description: /*tr*/ 'Add a new section to the page',
    prompt: "Please add a new section to the current page. Describe what kind of section you'd like (e.g. testimonials, features, contact form, FAQ).",
  ),
];

/// ChatPanel.jsx: the website builder's chat column.
///
/// Not carried over: the title's autopilot picker and its runs
/// (AutopilotSwitcher, useAutopilotRun); the title is the plain name.
class WebsiteChatPanel extends ConsumerStatefulWidget {
  const WebsiteChatPanel({
    super.key,
    required this.session,
    required this.collapsed,
    required this.onCollapse,
    required this.onBack,
    required this.onNotify,
    this.prefill,
  });

  final WebsiteBuilderSession session;
  final bool collapsed;
  final VoidCallback onCollapse;
  final VoidCallback onBack;
  final void Function(String message) onNotify;

  /// A prompt from Site Settings. It replaces what is in the box and is never
  /// sent by itself; a new object fills the box again.
  final ChatPrefill? prefill;

  @override
  ConsumerState<WebsiteChatPanel> createState() => _WebsiteChatPanelState();
}

class _WebsiteChatPanelState extends ConsumerState<WebsiteChatPanel> {
  final _input = TextEditingController();
  late final _focus = FocusNode(onKeyEvent: _onKey);
  final _scroll = ScrollController();
  final List<String> _images = [];
  bool _picking = false;
  double _width = chatPanelDefaultWidth;
  bool _dragging = false;
  Object? _seen;

  WebsiteBuilderSession get _session => widget.session;

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
    _session.addListener(_onSession);
    _onSession();
  }

  @override
  void didUpdateWidget(WebsiteChatPanel old) {
    super.didUpdateWidget(old);
    if (!identical(old.session, widget.session)) {
      old.session.removeListener(_onSession);
      widget.session.addListener(_onSession);
    }
    final text = widget.prefill?.text ?? '';
    if (!identical(old.prefill, widget.prefill) && text.isNotEmpty) {
      // After the frame: the box's listener rebuilds this panel.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fill(text);
      });
    }
  }

  @override
  void dispose() {
    _session.removeListener(_onSession);
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _fill(String text) => _input.value =
      TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));

  /// Follows the thread, the typed-out reply and the dots.
  void _onSession() {
    final now = (_session.chats.length, _session.isTyping, _session.currentMessage.length);
    if (now == _seen) return;
    _seen = now;
    scrollToEnd(_scroll);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.enter && !HardwareKeyboard.instance.isShiftPressed) {
      unawaited(_send());
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  int get _words => _input.text.trim().isEmpty ? 0 : _input.text.trim().split(RegExp(r'\s+')).length;

  /// handlePromptSubmit's front half. The chat has no attachment field, so the
  /// hosted image URLs ride in the prompt text.
  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _session.isTyping) return;
    if (_words > chatWordLimit) {
      widget.onNotify('Message exceeds the {limit}-word limit. Please shorten it.'.trf({'limit': chatWordLimit}));
      return;
    }
    if (_picking) {
      widget.onNotify('Hold on — your attachments are still uploading.'.tr);
      return;
    }
    final images = [..._images];
    final sent = await _session.submit(
      text,
      prompt: withAttachmentNote(text, images),
      images: images,
      model: ref.read(builderModelProvider),
    );
    if (!sent || !mounted) return;
    _input.clear();
    setState(_images.clear);
  }

  Future<void> _pickImage() async {
    if (_images.length >= maxChatImages || _picking) return;
    setState(() => _picking = true);
    try {
      final url = await ref.read(builderGalleryPickerProvider)(context);
      if (url != null && url.isNotEmpty && !_images.contains(url) && mounted) setState(() => _images.add(url));
    } catch (e) {
      widget.onNotify('$e');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final border = dark ? AppColors.darkBorder : Tw.gray200;
    return AnimatedContainer(
      duration: _dragging ? Duration.zero : chatPanelTransition,
      curve: Curves.easeInOut,
      width: widget.collapsed ? 0 : _width,
      decoration: BoxDecoration(
        color: dark ? AppColors.darkCard : Tw.white,
        border: widget.collapsed ? null : Border(right: BorderSide(color: border)),
      ),
      clipBehavior: Clip.hardEdge,
      child: widget.collapsed
          ? const SizedBox.shrink()
          : Stack(children: [
              OverflowBox(
                alignment: Alignment.topLeft,
                minWidth: _width,
                maxWidth: _width,
                child: ListenableBuilder(
                  listenable: _session,
                  builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    _header(dark, border),
                    Expanded(child: _thread(dark)),
                    Padding(padding: const EdgeInsets.fromLTRB(8, 8, 8, 16), child: _composer(dark, border)),
                  ]),
                ),
              ),
              Positioned(top: 0, bottom: 0, right: 0, width: 6, child: _resizeHandle()),
            ]),
    );
  }

  Widget _resizeHandle() => MouseRegion(
        cursor: SystemMouseCursors.resizeColumn,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) => setState(() => _dragging = true),
          onHorizontalDragUpdate: (d) =>
              setState(() => _width = (_width + d.delta.dx).clamp(chatPanelMinWidth, chatPanelMaxWidth)),
          onHorizontalDragEnd: (_) => setState(() => _dragging = false),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            color: _dragging ? Tw.primary400 : const Color(0x00000000),
          ),
        ),
      );

  Widget _header(bool dark, Color border) => Container(
        height: builderHeaderHeight,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: border))),
        child: Row(children: [
          _iconButton(LucideIcons.chevronLeft, 'Back'.tr, widget.onBack, dark),
          const SizedBox(width: 12),
          Expanded(
            child: Text(_session.name.isEmpty ? 'AI Chat'.tr : _session.name,
                overflow: TextOverflow.ellipsis,
                style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
          ),
          _iconButton(LucideIcons.panelLeftClose, 'Hide chat panel'.tr, widget.onCollapse, dark),
        ]),
      );

  Widget _iconButton(IconData icon, String tooltip, VoidCallback onTap, bool dark) => Semantics(
        button: true,
        label: tooltip,
        child: Hoverable(
          tooltip: tooltip,
          onTap: onTap,
          builder: (h) => Container(
            padding: const EdgeInsets.all(8),
            decoration:
                BoxDecoration(color: h ? (dark ? Tw.gray800 : Tw.gray100) : null, borderRadius: BorderRadius.circular(8)),
            child: Icon(icon, size: 20, color: dark ? Tw.gray400 : Tw.gray600),
          ),
        ),
      );

  Widget _thread(bool dark) {
    final s = _session;
    return SelectionArea(
      child: ListView(
        controller: _scroll,
        padding: const EdgeInsets.all(24),
        children: [
          for (final m in s.chats) ...[
            m.isUser ? _userMessage(m, dark) : _aiMessage(m, dark),
            const SizedBox(height: 24),
          ],
          if (s.currentMessage.isNotEmpty)
            _working(dark, Text(s.currentMessage, style: twText(14, color: dark ? Tw.gray100 : Tw.gray900)))
          else if (s.isTyping)
            _working(dark, const LoaderDots()),
        ],
      ),
    );
  }

  Widget _avatar({bool typing = false}) => Stack(clipBehavior: Clip.none, children: [
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: ClipOval(
            child: Image.asset('assets/images/favicon.png',
                width: 32, height: 32, errorBuilder: (_, _, _) => const SizedBox(width: 32, height: 32)),
          ),
        ),
        if (typing)
          Positioned(
            right: -4,
            bottom: -4,
            child: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: const Color(0xFF22C55E),
                shape: BoxShape.circle,
                border: Border.all(color: context.isDark ? AppColors.darkCard : Tw.white, width: 2),
              ),
            ),
          ),
      ]);

  Widget _bubble(bool dark, Widget child) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: dark ? Tw.gray800 : Tw.gray100,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(2),
            topRight: Radius.circular(16),
            bottomLeft: Radius.circular(16),
            bottomRight: Radius.circular(16),
          ),
        ),
        child: child,
      );

  Widget _working(bool dark, Widget child) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _avatar(typing: true),
        const SizedBox(width: 12),
        Flexible(child: _bubble(dark, child)),
      ]);

  Widget _aiMessage(WebsiteChatMessage m, bool dark) => FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: .85,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _avatar(),
          const SizedBox(width: 12),
          Expanded(
            child: m.isQuotaError
                ? QuotaErrorMessage(message: m.text, remaining: m.remaining, tone: 'blue')
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _bubble(
                      dark,
                      CollapsibleMessage(
                        text: m.text,
                        selectable: false,
                        style: twText(14, color: dark ? Tw.gray100 : Tw.gray900),
                        toggleColor: dark ? Tw.primary400 : Tw.primary600,
                      ),
                    ),
                    Padding(padding: const EdgeInsets.only(left: 8, top: 4), child: MessageCopyButton(text: m.text)),
                  ]),
          ),
        ]),
      );

  Widget _userMessage(WebsiteChatMessage m, bool dark) {
    // Sent this session: `images` and clean text; replayed: only the note.
    final note = splitAttachmentNote(m.text);
    final images = m.images.isNotEmpty ? m.images : note.images;
    return Align(
      alignment: Alignment.centerRight,
      child: FractionallySizedBox(
        widthFactor: .85,
        alignment: Alignment.centerRight,
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          if (images.isNotEmpty) MessageAttachments(images: images, onPreview: (url) => showImageLightbox(context, url)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Tw.primary600, Color(0xFF2563EB)]),
              borderRadius: BorderRadius.circular(16),
            ),
            child: CollapsibleMessage(
              text: note.text,
              isUser: true,
              selectable: false,
              style: twText(14, color: Tw.white, lineHeight: 22.75),
            ),
          ),
          Padding(padding: const EdgeInsets.only(right: 8, top: 4), child: MessageCopyButton(text: m.text)),
        ]),
      ),
    );
  }

  Widget _composer(bool dark, Color border) {
    final typing = _session.isTyping;
    final ready = _input.text.trim().isNotEmpty && !typing && _session.projectId != null;
    final full = _images.length >= maxChatImages;
    final words = _words;
    final chips = [
      for (final url in _images)
        ChatAttachment(
          id: url,
          name: Uri.decodeComponent(url.split('/').last.isEmpty ? 'Image' : url.split('/').last),
          size: 0,
          url: url,
          status: AttachmentStatus.done,
          progress: 100,
        ),
      if (_picking) ChatAttachment(id: 'saving', name: 'Saving to your gallery…'.tr, size: 0, progress: 50),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: dark ? AppColors.darkPage : Tw.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        if (chips.isNotEmpty)
          ChatAttachmentChips(
            attachments: chips,
            onRemove: (id) => setState(() => _images.remove(id)),
            onPreview: (url) => showImageLightbox(context, url),
            padding: const EdgeInsets.only(bottom: 8),
          ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 160),
          child: TextField(
            controller: _input,
            focusNode: _focus,
            minLines: 2,
            maxLines: null,
            keyboardType: TextInputType.multiline,
            style: twText(14, color: dark ? AppColors.darkBold : Tw.gray800, lineHeight: 22.75),
            decoration: InputDecoration(
              isCollapsed: true, contentPadding: EdgeInsets.zero,
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              hintText: 'What would you like to change?'.tr,
              hintStyle: twText(14, color: dark ? AppColors.darkText : Tw.gray400),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Opacity(
            opacity: _picking || full ? .5 : 1,
            child: Hoverable(
              tooltip: full ? 'Up to {count} images per message'.trf({'count': maxChatImages}) : 'Attach images'.tr,
              onTap: _picking || full ? null : _pickImage,
              builder: (h) => Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                    color: h ? (dark ? Tw.gray700 : Tw.gray200) : null, borderRadius: BorderRadius.circular(6)),
                child: Icon(LucideIcons.plus, size: 16, color: dark ? Tw.gray300 : Tw.gray600),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: ComposerPillDropdown(
                options: builderModels,
                value: ref.watch(builderModelProvider),
                onChanged: (v) => ref.read(builderModelProvider.notifier).set(v),
                triggerLabel: modelPillLabel,
                semanticLabel: 'Choose the AI model'.tr,
                compact: true,
              ),
            ),
          ),
          if (words > chatWordLimit * .8)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text('$words/$chatWordLimit',
                  style: twText(11, color: words > chatWordLimit ? Tw.red600 : (dark ? Tw.gray400 : Tw.gray500))),
            ),
          _visualEdit(dark),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: 'Send message'.tr,
            child: Hoverable(
              tooltip: 'Send'.tr,
              onTap: ready ? () => unawaited(_send()) : null,
              builder: (h) => Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: ready ? (h ? Tw.primary700 : Tw.primary600) : (dark ? AppColors.darkBorder : Tw.gray200),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: typing
                    ? const Center(child: SpinIcon(size: 13, color: Tw.white))
                    : Icon(LucideIcons.arrowUp, size: 16, color: ready ? Tw.white : Tw.gray400),
              ),
            ),
          ),
        ]),
      ]),
    );
  }

  /// VisualEditMenu: the Quick Commands, which only fill the box.
  Widget _visualEdit(bool dark) => Popover(
        targetAnchor: Alignment.topRight,
        followerAnchor: Alignment.bottomRight,
        offset: const Offset(0, -8),
        anchor: (context, toggle, open) {
          final fg = open ? (dark ? Tw.primary300 : Tw.primary700) : (dark ? Tw.gray300 : Tw.gray700);
          return Hoverable(
            onTap: toggle,
            tooltip: 'Quick commands'.tr,
            builder: (h) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: open
                    ? (dark ? Tw.primary900.withValues(alpha: .3) : Tw.primary100)
                    : (h ? (dark ? Tw.gray700 : Tw.gray200) : null),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(LucideIcons.wandSparkles, size: 14, color: fg),
                const SizedBox(width: 6),
                Text('Visual Edit'.tr, style: twText(12, weight: FontWeight.w500, color: fg)),
              ]),
            ),
          );
        },
        panel: (context, close) => Container(
          width: 288,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: dark ? AppColors.darkCard : Tw.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
            boxShadow: Tw.shadowLg,
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              color: dark ? Tw.gray800 : Tw.gray50,
              child: Text('QUICK COMMANDS'.tr,
                  style: twText(12, weight: FontWeight.w600, color: dark ? Tw.gray400 : Tw.gray500)
                      .copyWith(letterSpacing: .6)),
            ),
            for (final c in websiteQuickCommands)
              Hoverable(
                onTap: () {
                  _fill(c.prompt);
                  close();
                  _focus.requestFocus();
                },
                builder: (h) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  color: h ? (dark ? Tw.gray800 : Tw.primary50) : null,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(c.icon, size: 16, color: dark ? Tw.primary400 : Tw.primary600),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(c.label,
                            style: chatMonoStyle(
                                twText(14, weight: FontWeight.w600, color: dark ? Tw.gray100 : Tw.gray800))),
                        const SizedBox(height: 2),
                        Text(c.description.tr, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
                      ]),
                    ),
                  ]),
                ),
              ),
          ]),
        ),
      );
}
