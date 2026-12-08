import 'dart:async';

import 'package:flutter/material.dart';
import '../../core/widgets/scroll_to_end.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../chat/chat_kit.dart';
import '../gallery/image_gallery.dart';
import '../home/composer/builder_models.dart';
import '../home/composer/composer_pill_dropdown.dart';
import '../projects/widgets/react_project_card.dart' show SpinIcon, Tw, twText;
import 'builder_chrome.dart';
import 'react_builder_api.dart';

/// Images per message (MAX_IMAGES).
const maxChatImages = 5;

/// Words per message (ChatComposer's wordLimit).
const chatWordLimit = 1000;

/// Picks one image from the gallery and resolves with its hosted URL.
typedef GalleryPicker = Future<String?> Function(BuildContext context);

final builderGalleryPickerProvider = Provider<GalleryPicker>(
  (ref) => (context) async => (await showImageGallery(context, directSelect: true))?.url,
);

/// ReactSiteChatPanel.jsx: the React builder's chat column.
///
/// [onSend] resolves whether the message went; a refused one puts the words
/// and images back in the box so they need not be redone.
class ReactChatPanel extends ConsumerStatefulWidget {
  const ReactChatPanel({
    super.key,
    required this.title,
    required this.chats,
    required this.busy,
    required this.progress,
    required this.collapsed,
    required this.onCollapse,
    required this.onBack,
    required this.onSend,
    required this.onNotify,
    this.prefill,
  });

  final String title;
  final List<ReactChat> chats;

  /// The AI is working: the dots and the backend's progress lines show.
  final bool busy;
  final List<String> progress;
  final bool collapsed;
  final VoidCallback onCollapse;
  final VoidCallback onBack;
  final Future<bool> Function(String text, String model, Map<String, dynamic> extra) onSend;
  final void Function(String message) onNotify;

  /// Text from outside the chat (the theme picker), for the person to review
  /// and send. A new [ChatPrefill] instance fills the box again.
  final ChatPrefill? prefill;

  @override
  ConsumerState<ReactChatPanel> createState() => _ReactChatPanelState();
}

/// The `{ text, nonce }` the web passes: a new object fills the box again.
class ChatPrefill {
  ChatPrefill(this.text);
  final String text;
}

class _ReactChatPanelState extends ConsumerState<ReactChatPanel> {
  final _input = TextEditingController();
  late final _focus = FocusNode(onKeyEvent: _onKey);
  final _scroll = ScrollController();
  final List<String> _images = [];
  bool _picking = false;
  double _width = chatPanelDefaultWidth;
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
    _applyPrefill();
    _toBottom(); // opens on the newest message
  }

  @override
  void didUpdateWidget(ReactChatPanel old) {
    super.didUpdateWidget(old);
    if (!identical(old.prefill, widget.prefill)) _applyPrefill();
    if (old.chats.length != widget.chats.length || old.busy != widget.busy || old.progress.length != widget.progress.length) {
      _toBottom();
    }
  }

  void _applyPrefill() {
    final text = widget.prefill?.text ?? '';
    if (text.isEmpty) return;
    _input.text = text;
    _input.selection = TextSelection.collapsed(offset: text.length);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toBottom() => scrollToEnd(_scroll);

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.enter && !HardwareKeyboard.instance.isShiftPressed) {
      unawaited(_send());
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  int get _words => _input.text.trim().isEmpty ? 0 : _input.text.trim().split(RegExp(r'\s+')).length;

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || widget.busy) return;
    if (_picking) {
      widget.onNotify('Hold on — your image is still being saved to your gallery.'.tr);
      return;
    }
    if (_words > chatWordLimit) {
      widget.onNotify('Please keep your message under {limit} words.'.trf({'limit': chatWordLimit}));
      return;
    }
    final images = [..._images];
    _input.clear();
    setState(_images.clear);
    // The note in the text is what shows the images in the thread, then and after a reload.
    final extra = images.isEmpty ? <String, dynamic>{} : {'image_url': images.first, 'image_urls': images};
    final ok = await widget.onSend(withAttachmentNote(text, images), ref.read(builderModelProvider), extra);
    if (!ok && mounted) {
      _input.text = text;
      setState(() => _images
        ..clear()
        ..addAll(images));
    }
  }

  Future<void> _pickImage() async {
    if (_images.length >= maxChatImages || _picking) return;
    setState(() => _picking = true);
    try {
      final url = await ref.read(builderGalleryPickerProvider)(context);
      if (url != null && url.isNotEmpty && !_images.contains(url) && mounted) {
        setState(() => _images.add(url));
      }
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
    final width = widget.collapsed ? 0.0 : _width;

    return AnimatedContainer(
      duration: _dragging ? Duration.zero : chatPanelTransition,
      curve: Curves.easeInOut,
      width: width,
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
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _header(dark, border),
                  Expanded(child: _thread(dark)),
                  Padding(padding: const EdgeInsets.fromLTRB(8, 8, 8, 16), child: _composer(dark, border)),
                ]),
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
        child: Text(widget.title,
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
        decoration: BoxDecoration(color: h ? (dark ? Tw.gray800 : Tw.gray100) : null, borderRadius: BorderRadius.circular(8)),
        child: Icon(icon, size: 20, color: dark ? Tw.gray400 : Tw.gray600),
      ),
    ),
  );

  Widget _thread(bool dark) => SelectionArea(
    child: ListView(
      controller: _scroll,
      padding: const EdgeInsets.all(24),
      children: [
        for (final chat in widget.chats) ...[
          chat.isUser ? _userMessage(chat, dark) : _aiMessage(chat, dark),
          const SizedBox(height: 24),
        ],
        if (widget.busy) _working(dark),
      ],
    ),
  );

  Widget _avatar({bool working = false}) => Stack(clipBehavior: Clip.none, children: [
    Padding(
      padding: const EdgeInsets.only(top: 4),
      child: ClipOval(child: Image.asset('assets/images/favicon.png', width: 32, height: 32)),
    ),
    if (working)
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

  Widget _aiMessage(ReactChat chat, bool dark) => FractionallySizedBox(
    alignment: Alignment.centerLeft,
    widthFactor: .85,
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _avatar(),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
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
            child: CollapsibleMessage(
              text: chat.message,
              selectable: false,
              style: twText(14, color: dark ? Tw.gray100 : Tw.gray900),
              toggleColor: dark ? Tw.primary400 : Tw.primary600,
            ),
          ),
          Padding(padding: const EdgeInsets.only(left: 8, top: 4), child: MessageCopyButton(text: chat.message)),
        ]),
      ),
    ]),
  );

  Widget _userMessage(ReactChat chat, bool dark) {
    final note = splitAttachmentNote(reactSiteMessageText(chat.message));
    return Align(
      alignment: Alignment.centerRight,
      child: FractionallySizedBox(
        widthFactor: .85,
        alignment: Alignment.centerRight,
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          if (note.images.isNotEmpty)
            MessageAttachments(images: note.images, onPreview: (url) => showImageLightbox(context, url)),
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
          Padding(padding: const EdgeInsets.only(right: 8, top: 4), child: MessageCopyButton(text: note.text)),
        ]),
      ),
    );
  }

  Widget _working(bool dark) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
    _avatar(working: true),
    const SizedBox(width: 12),
    Flexible(
      child: Container(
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
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          const LoaderDots(),
          if (widget.progress.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (var i = 0; i < widget.progress.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: i == widget.progress.length - 1
                        ? const SpinIcon(size: 12, color: Tw.primary600)
                        : const Icon(LucideIcons.check, size: 12, color: Color(0xFF16A34A)),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      widget.progress[i],
                      style: twText(12,
                          color: i == widget.progress.length - 1
                              ? (dark ? Tw.gray100 : Tw.gray900)
                              : (dark ? Tw.gray400 : Tw.gray500)),
                    ),
                  ),
                ]),
              ),
          ],
        ]),
      ),
    ),
  ]);

  Widget _composer(bool dark, Color border) {
    final hasText = _input.text.trim().isNotEmpty;
    final ready = hasText && !widget.busy;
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
      if (_picking)
        ChatAttachment(id: 'saving', name: 'Saving to your gallery…'.tr, size: 0, progress: 50),
    ];
    final over = _words > chatWordLimit;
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
              tooltip: full ? 'Up to {count} images per message'.trf({'count': maxChatImages}) : 'Add an image from your gallery'.tr,
              onTap: _picking || full ? null : _pickImage,
              builder: (h) => Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: h ? (dark ? Tw.gray700 : Tw.gray200) : null,
                  borderRadius: BorderRadius.circular(6),
                ),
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
          if (_words > chatWordLimit * .8)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text('$_words/$chatWordLimit',
                  style: twText(11, color: over ? const Color(0xFFDC2626) : (dark ? Tw.gray400 : Tw.gray500))),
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
                  color: ready ? (h ? Tw.primary700 : Tw.primary600) : (dark ? AppColors.darkBorder : Tw.gray200),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: widget.busy
                    ? const Center(child: SpinIcon(size: 13, color: Tw.white))
                    : Icon(LucideIcons.arrowUp, size: 16, color: ready ? Tw.white : Tw.gray400),
              ),
            ),
          ),
        ]),
      ]),
    );
  }
}
