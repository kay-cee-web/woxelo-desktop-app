import 'dart:async';

import 'package:flutter/material.dart';
import '../../core/widgets/scroll_to_end.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../../core/widgets/popover.dart';
import '../chat/chat_kit.dart';
import '../home/composer/builder_models.dart';
import '../home/composer/composer_pill_dropdown.dart';
import '../projects/widgets/react_project_card.dart' show SpinIcon, Tw, twText;
import '../react_builder/builder_chrome.dart' show LoaderDots, builderHeaderHeight, chatPanelDefaultWidth, chatPanelMaxWidth, chatPanelMinWidth, chatPanelTransition;
import '../react_builder/react_chat_panel.dart' show ChatPrefill, builderGalleryPickerProvider, maxChatImages;
import 'legal_builder_api.dart';
import 'legal_builder_session.dart';

/// legal-chat-panel/page.jsx SLASH_COMMANDS: the Visual Edit menu.
const legalQuickCommands = [
  (
    label: '/rebuild page',
    icon: LucideIcons.refreshCw,
    description: /*tr*/ 'Rebuild the current page from scratch',
    prompt: 'Please rebuild the current page from scratch with a fresh, modern design while keeping the same content and purpose.',
  ),
  (
    label: '/change name',
    icon: LucideIcons.penLine,
    description: /*tr*/ 'Change the website or business name',
    prompt: 'I would like to change the website name. Please update all instances of the current name across the website.',
  ),
  (
    label: '/add section',
    icon: LucideIcons.plus,
    description: /*tr*/ 'Add a new section to the page',
    prompt: "Please add a new section to the current page. Describe what kind of section you'd like (e.g. testimonials, features, contact form, FAQ).",
  ),
];

const _emerald50 = Color(0xFFECFDF5);
const _emerald100 = Color(0xFFD1FAE5);
const _emerald300 = Color(0xFF6EE7B7);
const _emerald400 = Color(0xFF34D399);
const _emerald600 = Color(0xFF059669);
const _emerald700 = Color(0xFF047857);
const _cyan600 = Color(0xFF0891B2);

/// legal-chat-panel/page.jsx: the legal builder's chat column.
///
/// Not carried over: the title's autopilot picker (AutopilotSwitcher), which
/// shows here as its plain name.
class LegalChatPanel extends ConsumerStatefulWidget {
  const LegalChatPanel({
    super.key,
    required this.session,
    required this.collapsed,
    required this.onCollapse,
    required this.onBack,
    required this.onNotify,
    this.prefill,
  });

  /// A prompt composed in Page Settings → Theme. It replaces what is in the
  /// box and is never sent by itself; a new object fills the box again.
  final ChatPrefill? prefill;

  final LegalBuilderSession session;
  final bool collapsed;
  final VoidCallback onCollapse;
  final VoidCallback onBack;
  final void Function(String message) onNotify;

  @override
  ConsumerState<LegalChatPanel> createState() => _LegalChatPanelState();
}

class _LegalChatPanelState extends ConsumerState<LegalChatPanel> {
  final _input = TextEditingController();
  late final _focus = FocusNode(onKeyEvent: _onKey);
  final _scroll = ScrollController();
  final List<String> _images = [];
  bool _picking = false;
  double _width = chatPanelDefaultWidth;
  bool _dragging = false;
  int _seen = 0;
  String _seenTyping = '';

  LegalBuilderSession get _session => widget.session;

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
    _session.addListener(_onSession);
  }

  @override
  void didUpdateWidget(LegalChatPanel old) {
    super.didUpdateWidget(old);
    if (!identical(old.session, widget.session)) {
      old.session.removeListener(_onSession);
      widget.session.addListener(_onSession);
    }
    final text = widget.prefill?.text ?? '';
    if (!identical(old.prefill, widget.prefill) && text.isNotEmpty) {
      // After the frame: the box's listener rebuilds this panel.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _input.text = text;
        _input.selection = TextSelection.collapsed(offset: text.length);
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

  /// Scrolls to the end on every change to the thread, the typed-out reply or the dots.
  void _onSession() {
    final key = '${_session.isTyping}${_session.currentMessage.length}';
    if (_session.chats.length == _seen && key == _seenTyping) return;
    _seen = _session.chats.length;
    _seenTyping = key;
    scrollToEnd(_scroll);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.enter && !HardwareKeyboard.instance.isShiftPressed) {
      unawaited(_send());
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// handlePromptSubmit's front half: the hosted image URLs ride in the prompt
  /// text (the legal endpoint has no attachment field).
  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _session.isTyping) return;
    if (_picking) {
      widget.onNotify('Hold on — your attachments are still uploading.'.tr);
      return;
    }
    final images = [..._images];
    setState(_images.clear);
    final sent = await _session.submit(
      text,
      prompt: withAttachmentNote(text, images),
      images: images,
      model: ref.read(builderModelProvider),
    );
    if (sent && mounted) _input.clear();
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
          onHorizontalDragUpdate: (d) => setState(() => _width = (_width + d.delta.dx).clamp(chatPanelMinWidth, chatPanelMaxWidth)),
          onHorizontalDragEnd: (_) => setState(() => _dragging = false),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            color: _dragging ? _emerald400 : const Color(0x00000000),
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
            child: Text('Legal AI Assistant'.tr,
                overflow: TextOverflow.ellipsis, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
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
            decoration: BoxDecoration(color: h ? (dark ? Tw.gray800 : Tw.gray100) : null, borderRadius: BorderRadius.circular(8)),
            child: Icon(icon, size: 20, color: dark ? Tw.gray400 : Tw.gray600),
          ),
        ),
      );

  static const _aiRadius = BorderRadius.only(
    topLeft: Radius.circular(2),
    topRight: Radius.circular(16),
    bottomLeft: Radius.circular(16),
    bottomRight: Radius.circular(16),
  );

  Widget _thread(bool dark) {
    final s = _session;
    return SelectionArea(
      child: ListView(
        controller: _scroll,
        padding: const EdgeInsets.all(24),
        children: [
          if (s.chats.isEmpty && s.currentMessage.isEmpty && !s.isTyping) ...[
            _plainBubble(
              dark,
              Text(
                "Hi! I'm your legal document assistant. I'll help you create a comprehensive legal document.\n\n"
                "Just tell me what you need and I'll generate it for you!".tr,
                style: twText(14, color: dark ? Tw.gray100 : Tw.gray900, lineHeight: 22.75),
              ),
            ),
            const SizedBox(height: 24),
          ],
          for (final m in s.chats) ...[
            m.isUser ? _userMessage(m, dark) : _aiMessage(m, dark),
            const SizedBox(height: 24),
          ],
          if (s.currentMessage.isNotEmpty)
            _plainBubble(
              dark,
              Text(s.currentMessage, style: twText(14, color: dark ? Tw.gray100 : Tw.gray900, lineHeight: 20)),
              typing: true,
            )
          else if (s.isTyping)
            _plainBubble(dark, const LoaderDots(), typing: true),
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
                border: Border.all(color: Tw.white, width: 2),
              ),
            ),
          ),
      ]);

  Widget _plainBubble(bool dark, Widget child, {bool typing = false}) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _avatar(typing: typing),
        const SizedBox(width: 12),
        Flexible(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(color: dark ? Tw.gray800 : Tw.gray100, borderRadius: _aiRadius),
            child: child,
          ),
        ),
      ]);

  /// The bubble's tint per messageType.
  static (Color, Color) _tint(String? type, bool dark) {
    (Color, Color) tw(int c50, int c200, int c800, int c900) =>
        dark ? (Color(c900).withValues(alpha: .2), Color(c800)) : (Color(c50), Color(c200));
    return switch (type) {
      'quota_error' => dark ? (const Color(0xFF164E63).withValues(alpha: .2), const Color(0xFF155E75)) : (const Color(0xFFECFEFF), const Color(0xFF67E8F9)),
      'error' => tw(0xFFFEF2F2, 0xFFFECACA, 0xFF991B1B, 0xFF7F1D1D),
      'data_request' => tw(0xFFFAF5FF, 0xFFE9D5FF, 0xFF6B21A8, 0xFF581C87),
      'questions' || 'page_request' => tw(0xFFEFF6FF, 0xFFBFDBFE, 0xFF1E40AF, 0xFF1E3A8A),
      'page_edit' || 'page_create' => tw(0xFFF0FDF4, 0xFFBBF7D0, 0xFF166534, 0xFF14532D),
      'clarifying-questions' => tw(0xFFEEF2FF, 0xFFC7D2FE, 0xFF3730A3, 0xFF312E81),
      _ => (dark ? Tw.gray800 : Tw.gray100, const Color(0x00000000)),
    };
  }

  Widget _aiMessage(LegalChatMessage m, bool dark) {
    final (bg, border) = _tint(m.messageType, dark);
    final type = m.messageType;
    final asks = type == 'data_request' || type == 'questions' || type == 'page_request' || type == 'clarifying-questions';
    final changed = type == 'page_edit' || type == 'page_create';
    return FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: .85,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _avatar(),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: _aiRadius,
                border: Border.all(color: border),
                boxShadow: Tw.shadowSm,
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (type == 'quota_error')
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(children: [
                      Icon(LucideIcons.triangleAlert, size: 16, color: dark ? const Color(0xFF22D3EE) : _cyan600),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text('OUT OF AI TOKENS'.tr,
                            style: twText(12, weight: FontWeight.w600, color: dark ? const Color(0xFFCFFAFE) : const Color(0xFF164E63))
                                .copyWith(letterSpacing: .6)),
                      ),
                    ]),
                  ),
                CollapsibleMessage(
                  text: m.text,
                  selectable: false,
                  style: twText(14, color: dark ? Tw.gray100 : Tw.gray900),
                  toggleColor: dark ? _emerald400 : _emerald600,
                  toggleHoverColor: dark ? _emerald300 : _emerald700,
                ),
                if (type == 'quota_error' && m.remaining != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('Remaining tokens: {count}'.trf({'count': m.remaining}),
                        style: twText(12, color: dark ? const Color(0xFFA5F3FC) : const Color(0xFF155E75))),
                  ),
                if (type == 'quota_error') const Padding(padding: EdgeInsets.only(top: 8), child: BuyTokensButton(tone: 'cyan')),
                if (asks)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(LucideIcons.arrowRight, size: 14, color: dark ? Tw.gray300 : Tw.gray600),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text("Reply with your answers — I'll update the document right away!".tr,
                            style: twText(12, color: dark ? Tw.gray300 : Tw.gray600).copyWith(fontStyle: FontStyle.italic)),
                      ),
                    ]),
                  ),
                if (changed)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(children: [
                      Icon(LucideIcons.arrowRight, size: 14, color: dark ? const Color(0xFF86EFAC) : const Color(0xFF15803D)),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text('Preview updated on the right'.tr,
                            style: twText(12, color: dark ? const Color(0xFF86EFAC) : const Color(0xFF15803D))),
                      ),
                    ]),
                  ),
              ]),
            ),
            Padding(padding: const EdgeInsets.only(left: 8, top: 4), child: MessageCopyButton(text: m.text)),
          ]),
        ),
      ]),
    );
  }

  Widget _userMessage(LegalChatMessage m, bool dark) {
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
              gradient: const LinearGradient(colors: [_emerald600, _cyan600]),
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
    final ready = _input.text.trim().isNotEmpty && !typing;
    final full = _images.length >= maxChatImages;
    final chips = [
      for (final url in _images)
        ChatAttachment(
          id: url,
          name: Uri.decodeComponent(url.split('/').last.isEmpty ? 'Image'.tr : url.split('/').last),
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
              hintText: 'Ask me to modify the document, add sections, or make it more specific...'.tr,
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
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: h ? (dark ? Tw.gray700 : Tw.gray200) : null, borderRadius: BorderRadius.circular(6)),
                child: Icon(LucideIcons.plus, size: 16, color: dark ? Tw.gray300 : Tw.gray600),
              ),
            ),
          ),
          const SizedBox(width: 4),
          // The tools share what's left; Send sits at the far right.
          Expanded(
            child: Row(children: [
              Flexible(
                child: ComposerPillDropdown(
                  options: builderModels,
                  value: ref.watch(builderModelProvider),
                  onChanged: (v) => ref.read(builderModelProvider.notifier).set(v),
                  triggerLabel: modelPillLabel,
                  semanticLabel: 'Choose the AI model'.tr,
                  compact: true,
                ),
              ),
              const SizedBox(width: 4),
              Flexible(child: _visualEdit(dark)),
            ]),
          ),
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
                  color: ready ? (h ? _emerald700 : _emerald600) : (dark ? AppColors.darkBorder : Tw.gray200),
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

  /// VisualEditDropdown: the Quick Commands, which only fill the box.
  Widget _visualEdit(bool dark) => Popover(
        targetAnchor: Alignment.topLeft,
        followerAnchor: Alignment.bottomLeft,
        offset: const Offset(0, -8),
        anchor: (context, toggle, open) => Hoverable(
          onTap: toggle,
          builder: (h) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: open
                  ? (dark ? const Color(0xFF064E3B).withValues(alpha: .3) : _emerald100)
                  : (h ? (dark ? Tw.gray700 : Tw.gray200) : null),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(LucideIcons.wandSparkles, size: 16, color: open ? (dark ? _emerald300 : _emerald700) : (dark ? Tw.gray300 : Tw.gray700)),
              const SizedBox(width: 8),
              Flexible(
                child: Text('Visual Edit'.tr,
                    overflow: TextOverflow.ellipsis,
                    style: twText(12, weight: FontWeight.w500, color: open ? (dark ? _emerald300 : _emerald700) : (dark ? Tw.gray300 : Tw.gray700))),
              ),
            ]),
          ),
        ),
        panel: (context, close) => Container(
          width: 256,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: dark ? AppColors.darkCard : Tw.white,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
            boxShadow: Tw.shadowMd,
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: dark ? Tw.gray800 : Tw.gray50,
                border: Border(bottom: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray100)),
              ),
              child: Text('QUICK COMMANDS'.tr,
                  style: twText(12, weight: FontWeight.w600, color: dark ? Tw.gray400 : Tw.gray500).copyWith(letterSpacing: .6)),
            ),
            const SizedBox(height: 4),
            for (final c in legalQuickCommands)
              Hoverable(
                onTap: () {
                  _input.text = c.prompt;
                  _input.selection = TextSelection.collapsed(offset: c.prompt.length);
                  close();
                  _focus.requestFocus();
                },
                builder: (h) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  color: h ? (dark ? const Color(0xFF064E3B).withValues(alpha: .2) : _emerald50) : null,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(c.icon, size: 16, color: dark ? _emerald400 : _emerald600),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(c.label,
                            style: chatMonoStyle(twText(14,
                                weight: FontWeight.w600,
                                color: h ? (dark ? _emerald300 : _emerald700) : (dark ? Tw.gray100 : Tw.gray800)))),
                        const SizedBox(height: 2),
                        Text(c.description.tr,
                            overflow: TextOverflow.ellipsis,
                            style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
                      ]),
                    ),
                  ]),
                ),
              ),
            const SizedBox(height: 4),
          ]),
        ),
      );
}
