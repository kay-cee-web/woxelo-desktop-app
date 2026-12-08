import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/navigation/app_links.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import 'builder_launch.dart';
import 'builder_modes.dart';

/// The pre-project conversation (ReactBuilderNewChat): the AI asked something
/// before building. Each answer re-sends the whole conversation, as the web
/// does, until the backend returns a project; then its builder opens.
Future<void> showNewProjectChat(
  BuildContext context, {
  required String modeId,
  required String firstMessage,
  required String firstReply,
  String? model,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _NewProjectChat(modeId: modeId, firstMessage: firstMessage, firstReply: firstReply, model: model),
  );
}

/// The dialog title, one whole sentence per builder for translators (the web
/// builds it as "New " + label.toLowerCase()).
String _titleFor(String modeId) => switch (modeId) {
      'reactMobile' => 'New mobile app'.tr,
      'funnel' => 'New sales funnel'.tr,
      'reactConverter' => 'New app converter'.tr,
      _ => 'New website'.tr,
    };

class _NewProjectChat extends ConsumerStatefulWidget {
  const _NewProjectChat({required this.modeId, required this.firstMessage, required this.firstReply, this.model});

  final String modeId;
  final String firstMessage;
  final String firstReply;
  final String? model;

  @override
  ConsumerState<_NewProjectChat> createState() => _NewProjectChatState();
}

class _NewProjectChatState extends ConsumerState<_NewProjectChat> {
  late final List<ChatTurn> _turns = [
    ChatTurn(fromUser: true, text: widget.firstMessage),
    ChatTurn(fromUser: false, text: widget.firstReply),
  ];
  final _input = TextEditingController();
  final _scroll = ScrollController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _busy) return;
    final earlier = List<ChatTurn>.of(_turns);
    setState(() {
      _turns.add(ChatTurn(fromUser: true, text: text));
      _busy = true;
      _error = null;
      _input.clear();
    });
    _toBottom();
    final result = await ref
        .read(builderLauncherProvider)
        .launchReact(widget.modeId, text, model: widget.model, conversation: earlier);
    if (!mounted) return;
    switch (result) {
      case LaunchCreated(:final webPath):
        Navigator.of(context).pop();
        await AppLinks.open(context, webPath);
      case LaunchReply(:final reply):
        setState(() {
          _turns.add(ChatTurn(fromUser: false, text: reply));
          _busy = false;
        });
        _toBottom();
      case LaunchFailed(:final message):
        setState(() {
          _turns.removeLast();
          _input.text = text;
          _busy = false;
          _error = message;
        });
    }
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(_scroll.position.maxScrollExtent,
              duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
        }
      });

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final p = context.palette;
    final mode = modeFor(widget.modeId);

    return Dialog(
      insetPadding: const EdgeInsets.all(32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 640),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
            child: Row(children: [
              Icon(mode.tabIcon, size: 18, color: dark ? AppColors.primary400 : AppColors.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(_titleFor(widget.modeId),
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.textStrong)),
              ),
              IconButton(
                tooltip: 'Close'.tr,
                onPressed: _busy ? null : () => Navigator.of(context).pop(),
                icon: const Icon(LucideIcons.x, size: 18),
              ),
            ]),
          ),
          Divider(color: p.border),
          Flexible(
            child: ListView(
              controller: _scroll,
              shrinkWrap: true,
              padding: const EdgeInsets.all(20),
              children: [
                for (final t in _turns) _Bubble(turn: t),
                if (_busy)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: p.textMuted),
                        ),
                        const SizedBox(width: 8),
                        Text('Thinking…'.tr, style: TextStyle(fontSize: 13, color: p.textMuted)),
                      ]),
                    ),
                  ),
              ],
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(_error!, style: const TextStyle(fontSize: 13, color: AppColors.danger)),
            ),
          Divider(color: p.border),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: CallbackShortcuts(
                  bindings: {const SingleActivator(LogicalKeyboardKey.enter): _send},
                  child: TextField(
                    controller: _input,
                    enabled: !_busy,
                    autofocus: true,
                    minLines: 1,
                    maxLines: 5,
                    style: TextStyle(fontSize: 14, color: p.textStrong),
                    decoration: InputDecoration(hintText: 'Reply to the AI…'.tr),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Hoverable(
                onTap: _busy ? null : _send,
                tooltip: 'Send (Enter)'.tr,
                builder: (hover) => Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: _busy ? AppColors.gray300 : (hover ? AppColors.primary700 : AppColors.primary),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(LucideIcons.arrowUp, size: 18, color: Colors.white),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.turn});

  final ChatTurn turn;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Align(
      alignment: turn.fromUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 460),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: turn.fromUser ? AppColors.primary : (dark ? AppColors.gray800 : AppColors.gray100),
          borderRadius: BorderRadius.circular(14),
        ),
        child: SelectableText(
          turn.text,
          style: TextStyle(
            fontSize: 14,
            height: 1.5,
            color: turn.fromUser ? Colors.white : (dark ? AppColors.gray100 : AppColors.gray800),
          ),
        ),
      ),
    );
  }
}

/// AppConverterStart's "reading your website" state while POST /app-converters runs.
class ConverterProgressDialog extends StatefulWidget {
  const ConverterProgressDialog({super.key, required this.host});

  final String host;

  @override
  State<ConverterProgressDialog> createState() => _ConverterProgressDialogState();
}

class _ConverterProgressDialogState extends State<ConverterProgressDialog> {
  int _step = 0;
  late final Timer _timer = Timer.periodic(const Duration(milliseconds: 1400), (_) {
    if (_step < converterSteps.length - 1) setState(() => _step++);
  });

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Dialog(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Reading {host}'.trf({'host': widget.host}),
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: p.textStrong)),
            const SizedBox(height: 16),
            for (final (i, label) in converterSteps.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: i < _step
                        ? const Icon(LucideIcons.circleCheck, size: 18, color: AppColors.success)
                        : i == _step
                            ? const CircularProgressIndicator(strokeWidth: 2)
                            : Icon(LucideIcons.circle, size: 18, color: p.border),
                  ),
                  const SizedBox(width: 12),
                  Text(label.tr,
                      style: TextStyle(
                          fontSize: 14, color: i <= _step ? p.textStrong : p.textMuted, fontWeight: FontWeight.w500)),
                ]),
              ),
          ]),
        ),
      ),
    );
  }
}
