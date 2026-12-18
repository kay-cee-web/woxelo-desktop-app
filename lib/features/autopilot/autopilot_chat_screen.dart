import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/avatar.dart';
import '../../core/widgets/form_widgets.dart' show showToast;
import '../../core/widgets/hoverable.dart';
import '../../core/widgets/tw_breakpoints.dart';
import '../auth/auth_controller.dart';
import '../chat/chat_kit.dart';
import '../home/composer/builder_models.dart';
import '../home/composer/composer_pill_dropdown.dart';
import '../projects/widgets/react_project_card.dart' show SpinIcon, Tw, twText;
import 'autopilot_api.dart';
import 'autopilot_store.dart';
import 'autopilot_widgets.dart';

/// auto-pilot/[slug]/page.jsx: one autopilot's conversation.
///
/// [isNew] / [seedId] / [seedName] / [seedColorIdx] are the `?new=1&id=…`
/// hand-off from a create, so the page can talk to the API before the list
/// has caught up; [prompt] is a template's instruction, staged in the
/// composer (never sent on its own).
///
/// Dictation is left out: the web's DictateButton renders nothing without a
/// speech engine, which is the desktop case (as on Home's composer).
class AutopilotChatScreen extends ConsumerStatefulWidget {
  const AutopilotChatScreen({
    super.key,
    required this.slug,
    this.isNew = false,
    this.seedId,
    this.seedName,
    this.seedColorIdx,
    this.prompt,
  });

  final String slug;
  final bool isNew;
  final String? seedId;
  final String? seedName;
  final int? seedColorIdx;
  final String? prompt;

  @override
  ConsumerState<AutopilotChatScreen> createState() => _AutopilotChatScreenState();
}

/// seededWelcomes: autopilots whose welcome has been stored this session,
/// so a remount cannot store it twice.
final _seededWelcomes = <String>{};

const _suggestions = [
  /*tr*/ 'Draft an email for my boss',
  /*tr*/ 'Help me plan my gym schedule',
  /*tr*/ 'Write a summary for the report',
];

/// CHANNEL_CHIPS.
const _channelChips = [('whatsapp', 'WhatsApp', Color(0xFF25D366)), ('telegram', 'Telegram', Color(0xFF229ED9))];

class _AutopilotChatScreenState extends ConsumerState<AutopilotChatScreen> {
  final _input = TextEditingController();
  late final _inputFocus = FocusNode(onKeyEvent: _onKey);
  final _scroll = ScrollController();
  late final ChatAttachmentsController _attachments = ChatAttachmentsController.fromRef(
    ref,
    onNotify: (m) => setState(() => _sendError = m),
  );

  List<AutopilotMessage> _messages = [];
  bool _sending = false;
  bool _loadingHistory = false;
  bool _historyError = false;
  String? _sendError;
  bool _showChannels = true;
  bool _showSuggestions = true;
  String? _loadedThread;

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
    _attachments.addListener(() => setState(() {}));
    if ((widget.prompt ?? '').isNotEmpty) {
      _input.text = widget.prompt!;
      WidgetsBinding.instance.addPostFrameCallback((_) => _inputFocus.requestFocus());
    }
  }

  /// A settings panel (useSendToChat) stages text in this chat while it is
  /// open: the same page, a new `?prompt=`.
  @override
  void didUpdateWidget(AutopilotChatScreen old) {
    super.didUpdateWidget(old);
    final prompt = widget.prompt ?? '';
    if (prompt.isNotEmpty && prompt != old.prompt) {
      _input.text = prompt;
      _input.selection = TextSelection.collapsed(offset: prompt.length);
      WidgetsBinding.instance.addPostFrameCallback((_) => _inputFocus.requestFocus());
    }
  }

  @override
  void dispose() {
    _input.dispose();
    _inputFocus.dispose();
    _scroll.dispose();
    _attachments.dispose();
    super.dispose();
  }

  /// resolveAgent: by slug, then by the slug's trailing id, then the seed.
  Autopilot _agent(List<Autopilot> agents) {
    final found =
        agents.where((a) => a.slug == widget.slug).firstOrNull ??
        agents.where((a) => '${a.id}' == idFromSlug(widget.slug)).firstOrNull;
    if (found != null) return found;
    final name = (widget.seedName ?? '').isEmpty ? 'Nova' : widget.seedName!;
    final colorIdx = (widget.seedColorIdx ?? 0) % agentColors.length;
    return _SeedAutopilot(id: widget.seedId ?? '', slug: widget.slug, name: name, seedColor: agentColors[colorIdx]);
  }

  /// Loads the transcript once per autopilot. A new one shows its welcome at
  /// once and stores it when the history comes back empty.
  void _ensureThread(Autopilot agent) {
    final id = '${agent.id}';
    if (id.isEmpty || _loadedThread == id) return;
    final first = _loadedThread == null;
    _loadedThread = id;
    final user = ref.read(authControllerProvider).value;
    String opening() => openingMessage(isNew: widget.isNew, agentName: agent.name, userName: user?.name);

    final welcome = widget.isNew ? opening() : null;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || _loadedThread != id) return;
      setState(() {
        if (!first) _messages = [];
        if (welcome != null) _messages = [AutopilotMessage(role: 'assistant', content: welcome)];
        _loadingHistory = !widget.isNew;
      });
      try {
        final history = await ref.read(autopilotApiProvider).fetchMessages(agent.id);
        if (!mounted || _loadedThread != id) return;
        if (history.isNotEmpty) {
          setState(() => _messages = history);
        } else if (welcome != null) {
          if (_seededWelcomes.add(id)) {
            final stored = await ref.read(autopilotApiProvider).storeMessage(agent.id, 'assistant', welcome);
            if (!stored) _seededWelcomes.remove(id);
          }
        } else {
          setState(() => _messages = [AutopilotMessage(role: 'assistant', content: opening())]);
        }
      } on ApiException catch (e) {
        if (!mounted || _loadedThread != id) return;
        showToast(context, e.message, error: true);
        setState(() {
          _historyError = true;
          if (!widget.isNew) _messages = [AutopilotMessage(role: 'assistant', content: opening())];
        });
      } finally {
        if (mounted && _loadedThread == id) setState(() => _loadingHistory = false);
        _toBottom();
      }
    });
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!_scroll.hasClients) return;
    _scroll.animateTo(
      _scroll.position.maxScrollExtent,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  });

  /// Enter sends; Shift+Enter is a new line.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.enter &&
        !HardwareKeyboard.instance.isShiftPressed) {
      _send();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Future<void> _send([String? text]) async {
    final trimmed = (text ?? _input.text).trim();
    if (trimmed.isEmpty || _sending) return;
    final state = ref.read(autopilotsProvider);
    final agent = _agent(state.agents);
    if ('${agent.id}'.isEmpty) {
      setState(
        () => _sendError = state.loading
            ? 'Still loading this autopilot — try again in a moment.'.tr
            : 'This autopilot could not be found on your account.'.tr,
      );
      return;
    }
    if (_attachments.isUploading) {
      setState(() => _sendError = 'Hold on — your images are still uploading.'.tr);
      return;
    }
    final images = _attachments.uploadedUrls;
    final forAi = withAttachmentNote(trimmed, images);
    setState(() {
      _sendError = null;
      _messages = [..._messages, AutopilotMessage(role: 'user', content: trimmed, images: images)];
      _sending = true;
    });
    if (text == null) _input.clear();
    _attachments.clear();
    _toBottom();

    try {
      final result = await ref.read(autopilotApiProvider).send(agent.id, forAi, model: ref.read(builderModelProvider));
      if (!mounted) return;
      // Instructions changed: the list re-reads them.
      if (result.instructionsUpdated) unawaited(ref.read(autopilotsProvider.notifier).load());
      if (result.reply == null) {
        setState(() => _sendError = 'The autopilot replied in a format this screen could not read yet.'.tr);
        return;
      }
      setState(() => _messages = [..._messages, AutopilotMessage(role: 'assistant', content: result.reply!)]);
    } on ApiException catch (e) {
      if (!mounted) return;
      // Out of tokens is a card in the thread, not a toast.
      if (e.isQuota) {
        setState(
          () => _messages = [..._messages, AutopilotMessage(role: 'assistant', content: e.message, isQuotaError: true)],
        );
      } else {
        showToast(context, e.message, error: true);
      }
    } finally {
      if (mounted) setState(() => _sending = false);
      _toBottom();
    }
  }

  /// useAutopilotModel: the shared model choice, saved on the autopilot too.
  Future<void> _setModel(Object autopilotId, String model) async {
    ref.read(builderModelProvider.notifier).set(model);
    if ('$autopilotId'.isEmpty) return;
    try {
      await ref.read(autopilotApiProvider).updateModel(autopilotId, model);
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final agent = _agent(ref.watch(autopilotsProvider).agents);
    _ensureThread(agent);
    final canSend = '${agent.id}'.isNotEmpty;
    final user = ref.watch(authControllerProvider).value;
    final model = ref.watch(builderModelProvider);
    final border = dark ? AppColors.darkBorder : AppColors.lightBorder;

    return Column(
      children: [
        Expanded(
          child: ColoredBox(
            color: dark ? AppColors.darkPage : Tw.white,
            child: LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                controller: _scroll,
                child: ConstrainedBox(
                  // Short threads sit at the bottom, by the composer.
                  constraints: BoxConstraints(minHeight: box.maxHeight),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 950),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24),
                            child: SelectionArea(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Center(child: _chatPill(agent, dark, border)),
                                  const SizedBox(height: 16),
                                  if (_loadingHistory)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 24),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          const SpinIcon(size: 13, color: Tw.gray400),
                                          const SizedBox(width: 8),
                                          Text(
                                            'Loading this conversation…'.tr,
                                            style: twText(12, color: dark ? AppColors.darkText : Tw.gray400),
                                          ),
                                        ],
                                      ),
                                    ),
                                  if (_historyError)
                                    _Note(
                                      text: 'Earlier messages could not be loaded — you can still chat.'.tr,
                                      amber: true,
                                      onDismiss: () => setState(() => _historyError = false),
                                      margin: const EdgeInsets.fromLTRB(32, 0, 32, 16),
                                    ),
                                  for (final m in _messages) m.isUser ? _userRow(m, user, dark) : _agentRow(m, agent),
                                  if (_sending) _typing(agent, dark),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        ColoredBox(
          color: dark ? AppColors.darkCard : Tw.white,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 950),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_sendError != null)
                    _Note(
                      text: _sendError!,
                      onDismiss: () => setState(() => _sendError = null),
                      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    ),
                  if (_showChannels) _channelStrip(agent, dark, border),
                  _composer(agent, canSend, model, dark, border),
                  if (_showSuggestions) _suggestionsRow(dark, border),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _chatPill(Autopilot agent, bool dark, Color border) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    decoration: BoxDecoration(
      color: dark ? AppColors.darkPage : Tw.white,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: border),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(LucideIcons.messageCircleCode, size: 15, color: Tw.primary600),
        const SizedBox(width: 6),
        Text('Chat With {name}'.trf({'name': agent.name}), style: twText(12, color: dark ? AppColors.darkBold : Tw.gray600)),
      ],
    ),
  );

  Widget _userRow(AutopilotMessage m, dynamic user, bool dark) {
    final note = splitAttachmentNote(m.content);
    final images = m.images.isNotEmpty ? m.images : note.images;
    // Phones: a 30% bubble is a sliver, so user messages get most of the width.
    final maxBubble = MediaQuery.sizeOf(context).width * (isPhone(context) ? .8 : .3);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: pageInset(context), vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (images.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 36, bottom: 2),
              child: MessageAttachments(images: images, onPreview: (url) => showImageLightbox(context, url)),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                constraints: BoxConstraints(maxWidth: maxBubble.clamp(240.0, 600.0)),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: dark ? Tw.gray700 : Tw.gray500,
                  border: dark ? Border.all(color: AppColors.darkBorder) : null,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(16),
                    topRight: Radius.circular(16),
                    bottomLeft: Radius.circular(16),
                    bottomRight: Radius.circular(2),
                  ),
                ),
                // text-white on the message itself, as on the web, so the theme's
                // body colour can't win inside the bubble.
                child: CollapsibleMessage(
                  text: note.text,
                  isUser: true,
                  selectable: false,
                  style: twText(14, color: Tw.white),
                ),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: user?.name ?? user?.email ?? 'You'.tr,
                child: Avatar(name: user?.name, email: user?.email, imageUrl: user?.profilePic, size: AvatarSize.xs),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 36),
            child: MessageCopyButton(text: note.text),
          ),
        ],
      ),
    );
  }

  Widget _agentRow(AutopilotMessage m, Autopilot agent) => Padding(
    padding: EdgeInsets.symmetric(horizontal: pageInset(context), vertical: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AgentAvatar(initials: agent.initials, color: agent.color, size: AgentAvatarSize.sm, title: agent.name),
        const SizedBox(width: 8),
        Flexible(
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: .7 / .97,
            child: Align(
              alignment: Alignment.centerLeft,
              child: m.isQuotaError
                  ? QuotaErrorMessage(message: m.content)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CollapsibleMessage(
                          text: withActionLinks(m.content),
                          linkButtons: true,
                          autopilotId: agent.id,
                          selectable: false,
                        ),
                        Transform.translate(
                          offset: const Offset(-8, 0),
                          child: MessageCopyButton(text: m.content),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _typing(Autopilot agent, bool dark) => Padding(
    padding: EdgeInsets.symmetric(horizontal: pageInset(context), vertical: 6),
    child: Row(
      children: [
        AgentAvatar(initials: agent.initials, color: agent.color, size: AgentAvatarSize.sm, title: agent.name),
        const SizedBox(width: 8),
        const _TypingDots(),
      ],
    ),
  );

  Widget _channelStrip(Autopilot agent, bool dark, Color border) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
    child: Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        Text(
          'Chat with me from an app you already use'.tr,
          style: twText(12, color: dark ? AppColors.darkText : Tw.gray400),
        ),
        for (final (id, label, color) in _channelChips)
          Hoverable(
            tooltip: 'Connect {channel}'.trf({'channel': label}),
            onTap: () => requestChannelConnect(
              context,
              ref,
              id,
              autopilotId: agent.id,
              onAskAgent: (prompt) {
                _send(prompt);
                return true;
              },
            ),
            builder: (h) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: dark ? AppColors.darkPage : Tw.white,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: h ? (dark ? Tw.gray500 : Tw.gray300) : border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
                  ),
                  const SizedBox(width: 6),
                  Text(label, style: twText(12, color: dark ? AppColors.darkBold : Tw.gray600)),
                ],
              ),
            ),
          ),
        _Dismiss(onTap: () => setState(() => _showChannels = false)),
      ],
    ),
  );

  Widget _composer(Autopilot agent, bool canSend, String model, bool dark, Color border) {
    final hasText = _input.text.trim().isNotEmpty;
    final ready = hasText && !_sending && canSend;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: dark ? AppColors.darkPage : Tw.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_attachments.attachments.isNotEmpty)
            ChatAttachmentChips(
              attachments: _attachments.attachments,
              onRemove: _attachments.remove,
              onPreview: (url) => showImageLightbox(context, url),
              padding: const EdgeInsets.only(bottom: 8),
            ),
          ConstrainedBox(
            // max-h-[112px], then it scrolls.
            constraints: const BoxConstraints(maxHeight: 112),
            child: TextField(
              controller: _input,
              focusNode: _inputFocus,
              minLines: 1,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              style: twText(14, color: dark ? AppColors.darkBold : Tw.gray800, lineHeight: 22.75),
              decoration: InputDecoration(
                isCollapsed: true, contentPadding: EdgeInsets.zero,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hintText: 'Type a message...'.tr,
                hintStyle: twText(14, color: dark ? AppColors.darkText : Tw.gray300),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Opacity(
                opacity: _sending ? .5 : 1,
                child: Hoverable(
                  tooltip: 'Attach images'.tr,
                  onTap: _sending ? null : _attachments.openFilePicker,
                  builder: (h) => Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: h && !_sending ? (dark ? AppColors.darkCard : AppColors.lightPage) : null,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(LucideIcons.plus, size: 14, color: Tw.gray400),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              // The pill takes what it needs; the send button sits at the far right.
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ComposerPillDropdown(
                    options: builderModels,
                    value: model,
                    onChanged: (v) => _setModel(agent.id, v),
                    triggerLabel: modelPillLabel,
                    semanticLabel: 'Choose the AI model'.tr,
                    disabled: _sending,
                    compact: true,
                  ),
                ),
              ),
              Hoverable(
                tooltip: canSend ? null : 'Loading this autopilot…'.tr,
                onTap: ready ? () => _send() : null,
                builder: (_) => Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: ready
                        ? (dark ? AppColors.darkBold : Tw.gray900)
                        : (dark ? AppColors.darkBorder : Tw.gray200),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: _sending
                      ? const Center(child: SpinIcon(size: 13, color: Tw.white))
                      : Icon(
                          LucideIcons.arrowRight,
                          size: 13,
                          color: hasText && canSend ? (dark ? AppColors.darkPage : Tw.white) : Tw.gray400,
                        ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _suggestionsRow(bool dark, Color border) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    child: Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Suggestions'.tr, style: twText(12, color: dark ? AppColors.darkText : Tw.gray400)),
            Icon(LucideIcons.chevronRight, size: 11, color: dark ? AppColors.darkText : Tw.gray400),
          ],
        ),
        for (final s in _suggestions)
          Hoverable(
            onTap: () {
              _input.text = s.tr;
              _inputFocus.requestFocus();
            },
            builder: (h) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: dark ? AppColors.darkPage : Tw.white,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: h ? (dark ? Tw.gray500 : Tw.gray300) : border),
              ),
              child: Text(
                s.tr,
                style: twText(
                  12,
                  color: h ? (dark ? AppColors.darkBold : Tw.gray700) : (dark ? AppColors.darkText : Tw.gray500),
                ),
              ),
            ),
          ),
        // The web's × here does nothing; on desktop it hides the row.
        _Dismiss(onTap: () => setState(() => _showSuggestions = false)),
      ],
    ),
  );
}

/// An agent the list hasn't returned yet, built from the create hand-off.
class _SeedAutopilot extends Autopilot {
  _SeedAutopilot({required super.id, required super.slug, required super.name, required this.seedColor})
    : super(lastActive: 'Just now'.tr);

  final Color seedColor;

  @override
  Color get color => seedColor;

  @override
  String get initials => name.substring(0, name.length < 2 ? name.length : 2).toUpperCase();
}

class _Note extends StatelessWidget {
  const _Note({required this.text, required this.onDismiss, required this.margin, this.amber = false});

  final String text;
  final VoidCallback onDismiss;
  final EdgeInsets margin;
  final bool amber;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final (bg, line, fg, x) = amber
        ? (
            dark ? Tw.amber900.withValues(alpha: .2) : Tw.amber50,
            dark ? Tw.amber900.withValues(alpha: .5) : Tw.amber200,
            dark ? Tw.amber200 : Tw.amber800,
            Tw.amber500,
          )
        : (
            dark ? Tw.red900.withValues(alpha: .2) : Tw.red50,
            dark ? Tw.red900.withValues(alpha: .5) : Tw.red200,
            dark ? Tw.red300 : Tw.red700,
            Tw.red400,
          );
    return Container(
      margin: margin,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(LucideIcons.circleAlert, size: 14, color: fg),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: twText(12, color: fg)),
          ),
          Hoverable(
            tooltip: 'Dismiss'.tr,
            onTap: onDismiss,
            builder: (_) => Text('×', style: twText(14, color: x, lineHeight: 16)),
          ),
        ],
      ),
    );
  }
}

class _Dismiss extends StatelessWidget {
  const _Dismiss({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Hoverable(
    tooltip: 'Dismiss'.tr,
    onTap: onTap,
    builder: (h) => Text(
      '×',
      style: twText(18, color: h ? Tw.gray500 : (context.isDark ? AppColors.darkBorder : Tw.gray300), lineHeight: 18),
    ),
  );
}

/// The three bouncing dots while a reply is coming.
class _TypingDots extends StatefulWidget {
  const _TypingDots();

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = context.isDark ? AppColors.darkBorder : Tw.gray300;
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final delay in [0.0, .16, .32])
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Transform.translate(
                // animate-bounce: up a quarter of the cycle, then back.
                offset: Offset(0, -4 * (1 - ((((_c.value - delay) % 1) - .25).abs() * 4).clamp(0.0, 1.0))),
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: color),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
