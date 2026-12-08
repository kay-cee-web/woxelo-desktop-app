import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/widgets/app_scroll_behavior.dart';
import '../../../core/theme/app_colors.dart';
import 'code_theme.dart';

const _fontSize = 13.0;
const _lineHeight = 19.0;

/// Monaco's place in ReactSiteCodeEditor.jsx (fontSize 13, tabSize 2, no
/// wrapping, line numbers): a monospace multi-line field beside a gutter,
/// scrolling both ways, coloured by [CodeController].
class CodeEditorField extends StatefulWidget {
  const CodeEditorField({
    super.key,
    required this.controller,
    required this.readOnly,
    required this.onChanged,
    this.readOnlyMessage,
  });

  final CodeController controller;

  /// readOnly: readOnly || saving || activeLocked.
  final bool readOnly;
  final ValueChanged<String> onChanged;

  /// readOnlyMessage: why a locked file can't be typed in (read out to screen
  /// readers; the breadcrumb shows it on screen).
  final String? readOnlyMessage;

  @override
  State<CodeEditorField> createState() => _CodeEditorFieldState();
}

class _CodeEditorFieldState extends State<CodeEditorField> {
  final _vertical = ScrollController();
  final _horizontal = ScrollController();
  late final _focus = FocusNode(onKeyEvent: _onKey);

  static final TextStyle _style = codeMonoStyle(_fontSize, lineHeight: _lineHeight / _fontSize);
  static const _strut = StrutStyle(
    fontFamily: codeMonoFont,
    fontFamilyFallback: codeMonoFallback,
    fontSize: _fontSize,
    height: _lineHeight / _fontSize,
    forceStrutHeight: true,
  );
  double? _charWidth;

  @override
  void dispose() {
    _vertical.dispose();
    _horizontal.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Tab indents by two spaces (tabSize: 2) instead of moving focus.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    if (event.logicalKey != LogicalKeyboardKey.tab || HardwareKeyboard.instance.isControlPressed) return KeyEventResult.ignored;
    if (widget.readOnly) return KeyEventResult.handled;
    final value = widget.controller.value;
    final selection = value.selection.isValid ? value.selection : TextSelection.collapsed(offset: value.text.length);
    final text = value.text.replaceRange(selection.start, selection.end, '  ');
    widget.controller.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: selection.start + 2));
    widget.onChanged(text);
    return KeyEventResult.handled;
  }

  double _measureChar() => _charWidth ??= () {
    final painter = TextPainter(
      text: TextSpan(text: 'MMMMMMMMMM', style: _style),
      textDirection: TextDirection.ltr,
    )..layout();
    final width = painter.width / 10;
    painter.dispose();
    return width;
  }();

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final c = CodeColors(dark);
    final textColor = dark ? const Color(0xFFD4D4D4) : const Color(0xFF000000);
    return ColoredBox(
      color: c.editor,
      child: LayoutBuilder(builder: (context, box) {
        return ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final text = widget.controller.text;
            final lines = text.split('\n');
            final longest = lines.fold<int>(0, (most, line) => math.max(most, line.length));
            final caret = widget.controller.selection.isValid
                ? '\n'.allMatches(text.substring(0, math.min(widget.controller.selection.extentOffset, text.length))).length
                : -1;
            final gutterDigits = math.max(2, '${lines.length}'.length);
            final gutterWidth = gutterDigits * _measureChar() + 40;
            final visibleLines = math.max(1, (box.maxHeight / _lineHeight).floor());
            final contentWidth = math.max(box.maxWidth - gutterWidth, longest * _measureChar() + 48);

            // Both bars belong to the window, not to the end of the file.
            return Scrollbar(
              controller: _horizontal,
              thumbVisibility: true,
              notificationPredicate: (n) => n.metrics.axis == Axis.horizontal,
              child: Scrollbar(
              controller: _vertical,
              notificationPredicate: (n) => n.metrics.axis == Axis.vertical,
              child: ScrollConfiguration(
              behavior: const AppScrollBehavior().copyWith(scrollbars: false),
              child: SingleChildScrollView(
                controller: _vertical,
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(
                    width: gutterWidth,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 24, top: 4),
                      child: ExcludeSemantics(
                        child: Text.rich(
                          TextSpan(children: [
                            for (var i = 0; i < lines.length; i++)
                              TextSpan(
                                text: i == lines.length - 1 ? '${i + 1}' : '${i + 1}\n',
                                style: TextStyle(color: i == caret ? c.gutterActive : c.gutter),
                              ),
                          ]),
                          textAlign: TextAlign.right,
                          style: _style,
                          strutStyle: _strut,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                        controller: _horizontal,
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(
                          width: contentWidth,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Semantics(
                              label: widget.readOnly ? widget.readOnlyMessage : null,
                              child: TextField(
                                controller: widget.controller,
                                focusNode: _focus,
                                readOnly: widget.readOnly,
                                maxLines: null,
                                minLines: math.max(1, visibleLines - 1),
                                keyboardType: TextInputType.multiline,
                                autocorrect: false,
                                enableSuggestions: false,
                                smartDashesType: SmartDashesType.disabled,
                                smartQuotesType: SmartQuotesType.disabled,
                                onChanged: widget.onChanged,
                                style: _style.copyWith(color: textColor),
                                strutStyle: _strut,
                                cursorColor: dark ? const Color(0xFFAEAFAD) : Colors.black,
                                cursorWidth: 2,
                                scrollPhysics: const NeverScrollableScrollPhysics(),
                                decoration: const InputDecoration(
                                  isCollapsed: true,
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  filled: false,
                                  contentPadding: EdgeInsets.zero,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ),
                ]),
              ),
              ),
              ),
            );
          },
        );
      }),
    );
  }
}
