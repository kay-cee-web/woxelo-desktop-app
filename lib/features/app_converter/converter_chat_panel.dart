import 'dart:async';

import 'package:flutter/material.dart';
import '../../core/widgets/scroll_to_end.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../chat/collapsible_message.dart';
import '../projects/widgets/react_project_card.dart' show SpinIcon, Tw, twText;
import '../react_builder/builder_chrome.dart' show LoaderDots;
import 'app_converter_api.dart';
import 'converter_icons.dart';
import 'converter_phone_preview.dart' show hexColor;

/// SUGGESTIONS. Sent to the assistant in English; the chip shows them
/// translated.
const converterSuggestions = [
  /*tr*/ 'Make the tab bar dark',
  /*tr*/ 'Use the floating tab style',
  /*tr*/ 'Add a Contact tab',
  /*tr*/ 'Hide the website footer in the app',
  /*tr*/ 'Show a top bar with a back button',
  /*tr*/ 'Turn on push notifications',
];

/// CHANGED_LABELS: what an answer says it changed.
const converterChangedLabels = {
  'app': /*tr*/ 'App info',
  'icon': /*tr*/ 'Icon',
  'splash': /*tr*/ 'Splash',
  'theme': /*tr*/ 'Colours',
  'header': /*tr*/ 'Top bar',
  'tabs': /*tr*/ 'Tab bar',
  'behavior': /*tr*/ 'Behaviour',
  'push': /*tr*/ 'Push',
  'admob': /*tr*/ 'Ads',
  'biometric': /*tr*/ 'Face ID',
  'deep_links': /*tr*/ 'Deep links',
  'ios': 'iOS',
};

const _green600 = Color(0xFF16A34A);

/// ConverterChatPanel.jsx: the assistant column. What was learned from the
/// website (brand colours, the tabs found in its menu, store readiness), then
/// a chat that changes the app's settings. Each answer says which parts it
/// changed.
class ConverterChatPanel extends StatefulWidget {
  const ConverterChatPanel({super.key, required this.app, required this.sending, required this.onSend});

  final Json app;
  final bool sending;

  /// Resolves whether the message went; a refused one goes back in the box.
  final Future<bool> Function(String message) onSend;

  @override
  State<ConverterChatPanel> createState() => _ConverterChatPanelState();
}

class _ConverterChatPanelState extends State<ConverterChatPanel> {
  final _draft = TextEditingController();
  late final _focus = FocusNode(onKeyEvent: _onKey);
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _draft.addListener(() => setState(() {}));
    scrollToEnd(_scroll);
  }

  @override
  void didUpdateWidget(ConverterChatPanel old) {
    super.didUpdateWidget(old);
    if (asJsonList(old.app['chats']).length != asJsonList(widget.app['chats']).length || old.sending != widget.sending) {
      scrollToEnd(_scroll);
    }
  }

  @override
  void dispose() {
    _draft.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.enter && !HardwareKeyboard.instance.isShiftPressed) {
      unawaited(_send());
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Future<void> _send([String? text]) async {
    final message = (text ?? _draft.text).trim();
    if (message.isEmpty || widget.sending) return;
    _draft.clear();
    final ok = await widget.onSend(message);
    if (!ok && mounted) _draft.text = message;
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final chats = asJsonList(widget.app['chats']);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: SelectionArea(
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.all(16),
            children: [
              _Report(app: widget.app),
              for (final chat in chats) ...[const SizedBox(height: 16), _Bubble(chat: chat)],
              if (widget.sending) ...[const SizedBox(height: 16), _typing(dark)],
            ],
          ),
        ),
      ),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray200))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            height: 28,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: converterSuggestions.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (context, i) => _SuggestionChip(
                text: converterSuggestions[i].tr,
                onTap: widget.sending ? null : () => unawaited(_send(converterSuggestions[i])),
              ),
            ),
          ),
          const SizedBox(height: 8),
          _composer(dark),
        ]),
      ),
    ]);
  }

  Widget _composer(bool dark) {
    final ready = _draft.text.trim().isNotEmpty && !widget.sending;
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: dark ? AppColors.darkPage : Tw.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _focus.hasFocus ? Tw.primary500 : (dark ? Tw.gray600 : Tw.gray300)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40, maxHeight: 144),
            child: Semantics(
              label: 'Message the assistant'.tr,
              child: TextField(
                controller: _draft,
                focusNode: _focus,
                minLines: 2,
                maxLines: null,
                keyboardType: TextInputType.multiline,
                style: twText(14, color: dark ? Tw.white : Tw.gray900),
                decoration: InputDecoration(
                  isCollapsed: true,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  hintText: 'Ask for a change, e.g. make the tab bar dark'.tr,
                  hintStyle: twText(14, color: Tw.gray400),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Semantics(
          button: true,
          label: 'Send'.tr,
          child: Opacity(
            opacity: ready ? 1 : .5,
            child: Hoverable(
              tooltip: 'Send (uses AI tokens)'.tr,
              onTap: ready ? () => unawaited(_send()) : null,
              builder: (h) => Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: h && ready ? Tw.primary700 : Tw.primary600, borderRadius: BorderRadius.circular(8)),
                child: Center(
                  child: widget.sending
                      ? const SpinIcon(size: 16, color: Tw.white)
                      : const Icon(LucideIcons.send, size: 16, color: Tw.white),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _typing(bool dark) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const _Avatar(),
    const SizedBox(width: 10),
    Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: _aiBubble(dark),
      child: const LoaderDots(),
    ),
  ]);
}

BoxDecoration _aiBubble(bool dark) => BoxDecoration(
  color: dark ? Tw.primary900.withValues(alpha: .3) : Tw.primary50,
  borderRadius: const BorderRadius.only(
    topLeft: Radius.circular(2),
    topRight: Radius.circular(16),
    bottomLeft: Radius.circular(16),
    bottomRight: Radius.circular(16),
  ),
);

class _Avatar extends StatelessWidget {
  const _Avatar();

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      margin: const EdgeInsets.only(top: 4),
      width: 28,
      height: 28,
      decoration: BoxDecoration(shape: BoxShape.circle, color: dark ? Tw.primary900.withValues(alpha: .3) : Tw.primary50),
      child: Icon(LucideIcons.sparkles, size: 14, color: dark ? Tw.primary300 : Tw.primary600),
    );
  }
}

class _SuggestionChip extends StatelessWidget {
  const _SuggestionChip({required this.text, required this.onTap});

  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Opacity(
      opacity: onTap == null ? .5 : 1,
      child: Hoverable(
        onTap: onTap,
        builder: (h) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: h && onTap != null ? Tw.primary300 : (dark ? Tw.gray700 : Tw.gray200)),
          ),
          child: Text(
            text,
            style: twText(12, color: h && onTap != null ? (dark ? Tw.primary300 : Tw.primary700) : (dark ? Tw.gray300 : Tw.gray600)),
          ),
        ),
      ),
    );
  }
}

/// Report: what was read from the website.
class _Report extends StatelessWidget {
  const _Report({required this.app});

  final Json app;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final analysis = asJson(app['analysis']);
    final colorsMap = asJson(analysis['colors']);
    final colors = <String>[];
    if (analysis['colors'] is Map) {
      for (final value in [colorsMap['primary'], colorsMap['header'], ...(colorsMap['palette'] is List ? colorsMap['palette'] as List : const [])]) {
        final text = '${value ?? ''}';
        if (text.isNotEmpty && !colors.contains(text)) colors.add(text);
      }
    }
    final tabs = asJsonList(analysis['tabs']);
    final checks = asJsonList(analysis['checks']);
    final border = dark ? AppColors.darkBorder : Tw.gray200;
    final caption = twText(11, weight: FontWeight.w600, color: dark ? Tw.gray400 : Tw.gray500).copyWith(letterSpacing: .5);
    final icon = '${analysis['icon'] ?? ''}';
    final platform = '${analysis['platform'] ?? ''}';
    final host = '${analysis['host'] ?? ''}';

    Widget section(String title, Widget child) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: border))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title.toUpperCase(), style: caption),
        const SizedBox(height: 6),
        child,
      ]),
    );

    return Container(
      decoration: BoxDecoration(
        color: dark ? AppColors.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: icon.isEmpty
                  ? Container(width: 40, height: 40, color: dark ? Tw.gray800 : Tw.gray100)
                  : Image.network(icon, width: 40, height: 40, fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(width: 40, height: 40, color: dark ? Tw.gray800 : Tw.gray100)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${analysis['name'] ?? ''}'.isEmpty ? '${app['name'] ?? ''}' : '${analysis['name']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
                Text('${host.isEmpty ? hostOf(app['url']) : host}${platform.isEmpty ? '' : ' · $platform'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
              ]),
            ),
          ]),
        ),
        if (colors.isNotEmpty)
          section(
            'Brand colours'.tr,
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final c in colors.take(8))
                Tooltip(
                  message: c,
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: hexColor(c) ?? Tw.gray200,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0x1A000000)),
                    ),
                  ),
                ),
            ]),
          ),
        if (tabs.isNotEmpty)
          section(
            'Tabs from your menu'.tr,
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final tab in tabs)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: dark ? Tw.gray800 : Tw.gray100, borderRadius: BorderRadius.circular(999)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    ConverterTabIcon(name: '${tab['icon'] ?? ''}', size: 13, color: dark ? Tw.gray200 : Tw.gray700),
                    const SizedBox(width: 4),
                    Flexible(child: Text('${tab['label'] ?? ''}', style: twText(12, color: dark ? Tw.gray200 : Tw.gray700))),
                  ]),
                ),
            ]),
          ),
        if (checks.isNotEmpty)
          section(
            'Store readiness'.tr,
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final check in checks)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: check['ok'] == true
                          ? const Icon(LucideIcons.circleCheck, size: 14, color: _green600)
                          : check['ok'] == false
                          ? const Icon(LucideIcons.circleX, size: 14, color: Tw.red600)
                          : const Icon(LucideIcons.triangleAlert, size: 14, color: Tw.amber500),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text.rich(
                        TextSpan(children: [
                          TextSpan(text: '${check['label'] ?? ''}.', style: const TextStyle(fontWeight: FontWeight.w600)),
                          TextSpan(text: ' ${check['detail'] ?? ''}'),
                        ]),
                        style: twText(12, color: dark ? Tw.gray300 : Tw.gray700),
                      ),
                    ),
                  ]),
                ),
            ]),
          ),
      ]),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.chat});

  final Json chat;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final text = '${chat['content'] ?? ''}';
    if (chat['role'] == 'user') {
      return Align(
        alignment: Alignment.centerRight,
        child: FractionallySizedBox(
          widthFactor: .85,
          alignment: Alignment.centerRight,
          child: Align(
            alignment: Alignment.centerRight,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Tw.primary600, Color(0xFF2563EB)]),
                borderRadius: BorderRadius.circular(16),
              ),
              child: CollapsibleMessage(text: text, isUser: true, selectable: false, style: twText(14, color: Tw.white, lineHeight: 22.75)),
            ),
          ),
        ),
      );
    }
    final changed = chat['changed'] is List ? [for (final c in chat['changed'] as List) '$c'] : const <String>[];
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const _Avatar(),
      const SizedBox(width: 10),
      Expanded(
        child: FractionallySizedBox(
          widthFactor: .85,
          alignment: Alignment.centerLeft,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: _aiBubble(dark),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                CollapsibleMessage(
                  text: text,
                  selectable: false,
                  style: twText(14, color: dark ? Tw.gray100 : Tw.gray900),
                  toggleColor: dark ? Tw.primary400 : Tw.primary600,
                ),
                if (changed.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(spacing: 4, runSpacing: 4, children: [
                    for (final key in changed)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: dark ? const Color(0x4D14532D) : const Color(0xFFDCFCE7),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text('{part} updated'.trf({'part': converterChangedLabels[key]?.tr ?? key}),
                            style: twText(11, weight: FontWeight.w500, color: dark ? const Color(0xFF86EFAC) : const Color(0xFF166534))),
                      ),
                  ]),
                ],
              ]),
            ),
          ),
        ),
      ),
    ]);
  }
}
