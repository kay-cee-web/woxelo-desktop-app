import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import 'code_theme.dart';
import 'console_commands.dart';

const _maxLines = 2000;
const _maxHistory = 50;
const _historyKey = 'woxelo:react-console-history';

/// TONE: VS Code's terminal colours, Light+ then Dark+.
Color consoleToneColor(ConsoleTone tone, bool dark) => switch (tone) {
  ConsoleTone.normal => dark ? const Color(0xFFCCCCCC) : const Color(0xFF3B3B3B),
  ConsoleTone.muted => dark ? const Color(0xFF858585) : const Color(0xFF8A8A8A),
  ConsoleTone.success => dark ? const Color(0xFF23D18B) : const Color(0xFF0F7B0F),
  ConsoleTone.error => dark ? const Color(0xFFF14C4C) : const Color(0xFFCD3131),
  ConsoleTone.warning => dark ? const Color(0xFFE5E510) : const Color(0xFFBF8803),
  ConsoleTone.accent => dark ? const Color(0xFF3B8EEA) : const Color(0xFF0451A5),
  ConsoleTone.input => dark ? Colors.white : const Color(0xFF1F1F1F),
};

class _Line {
  const _Line(this.id, this.text, this.tone);
  final int id;
  final String text;
  final ConsoleTone tone;
}

/// ReactConsolePanel.jsx: the console under the Code view, after ebunode's
/// TerminalPanel. One command line: Enter runs it, ↑/↓ walk the history, Tab
/// completes, Ctrl+C stops, Ctrl+L clears. The commands are in
/// console_commands.dart; this only reads input and prints output, in VS
/// Code's terminal colours like the editor above it.
class ReactConsolePanel extends StatefulWidget {
  const ReactConsolePanel({
    super.key,
    required this.slug,
    required this.open,
    required this.host,
    required this.onClose,
    this.prefs,
  });

  final String slug;

  /// Whether it's showing; it stays mounted while closed.
  final bool open;

  /// What commands work with, read when a command runs so it's always current.
  final ConsoleHost host;
  final VoidCallback onClose;

  /// Where the history is remembered (localStorage on the web).
  final SharedPreferences? prefs;

  @override
  State<ReactConsolePanel> createState() => ReactConsolePanelState();
}

class ReactConsolePanelState extends State<ReactConsolePanel> {
  final List<_Line> _lines = [
    _Line(0, "Type help to see the commands. They work on this project's files, and use no AI tokens.".tr, ConsoleTone.muted),
  ];
  final _input = TextEditingController();
  late final _inputFocus = FocusNode(onKeyEvent: _onKeyEvent);
  final _scroll = ScrollController();
  bool _running = false;
  late List<String> _history = _readHistory();

  /// Where ↑/↓ is in the history; null while typing a new line.
  int? _cursor;
  String _draft = '';
  int _nextId = 1;
  ({int id, ConsoleSignal signal})? _run;
  Offset? _downAt;

  String get _prompt => '~/${widget.slug} \$';

  List<String> _readHistory() {
    try {
      final saved = jsonDecode(widget.prefs?.getString(_historyKey) ?? '[]');
      return saved is List ? [for (final item in saved) if (item is String) item] : [];
    } catch (_) {
      return [];
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.open) _focusSoon();
  }

  @override
  void didUpdateWidget(ReactConsolePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    // It stays mounted while closed, so focus follows each opening.
    if (widget.open && !oldWidget.open) _focusSoon();
  }

  @override
  void dispose() {
    _run?.signal.abort();
    _input.dispose();
    _inputFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _focusSoon() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _inputFocus.requestFocus();
  });

  void _append(String text, [ConsoleTone tone = ConsoleTone.normal]) {
    if (!mounted) return;
    setState(() {
      for (final part in text.split('\n')) {
        _lines.add(_Line(_nextId++, part, tone));
      }
      if (_lines.length > _maxLines) _lines.removeRange(0, _lines.length - _maxLines);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  void _clear() {
    if (mounted) setState(_lines.clear);
  }

  List<String> _remember(String line) {
    final next = [..._history.where((entry) => entry != line), line];
    final trimmed = next.length > _maxHistory ? next.sublist(next.length - _maxHistory) : next;
    _history = trimmed;
    // Without storage the history lasts until the app closes.
    unawaited(widget.prefs?.setString(_historyKey, jsonEncode(trimmed)).catchError((_) => false));
    return trimmed;
  }

  void _stop() {
    final run = _run;
    if (run == null) return;
    run.signal.abort();
    _run = null;
    setState(() => _running = false);
    _append('^C', ConsoleTone.muted);
  }

  /// Runs a line as if it were typed (the tests use it too).
  Future<void> execute(String line) async {
    _append('$_prompt $line', ConsoleTone.input);
    final trimmed = line.trim();
    if (trimmed.isEmpty) return;
    final past = _remember(trimmed);
    _cursor = null;

    List<ConsoleStep> steps;
    try {
      steps = parseConsoleLine(trimmed);
    } on ConsoleParseError catch (error) {
      _append(error.message, ConsoleTone.error);
      return;
    } catch (_) {
      _append("Couldn't read that command.".tr, ConsoleTone.error);
      return;
    }

    final id = _nextId++;
    final signal = ConsoleSignal();
    _run = (id: id, signal: signal);
    setState(() => _running = true);
    // Output from a run that was stopped (Ctrl+C) is dropped.
    void print(String text, [ConsoleTone tone = ConsoleTone.normal]) {
      if (_run?.id == id) _append(text, tone);
    }

    final run = ConsoleRun(
      host: widget.host,
      slug: widget.slug,
      print: print,
      signal: signal,
      clear: _clear,
      close: widget.onClose,
      history: () => past,
    );
    var code = 0;
    try {
      for (final step in steps) {
        if (signal.aborted) break;
        if (step.joiner == '&&' && code != 0) break;
        code = await runConsoleCommand(step.words, run);
      }
    } finally {
      if (mounted && _run?.id == id) {
        _run = null;
        setState(() => _running = false);
        _focusSoon();
      }
    }
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    final key = event.logicalKey;
    if (ctrl && key == LogicalKeyboardKey.keyC && _input.selection.isCollapsed) {
      if (_running) {
        _stop();
      } else {
        _append('$_prompt ${_input.text}^C', ConsoleTone.input);
        _input.clear();
        _cursor = null;
      }
      return KeyEventResult.handled;
    }
    if (ctrl && key == LogicalKeyboardKey.keyL) {
      _clear();
      return KeyEventResult.handled;
    }
    if (_running) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.arrowUp || key == LogicalKeyboardKey.arrowDown) {
      if (_history.isEmpty) return KeyEventResult.handled;
      final cursor = _cursor;
      if (cursor == null) _draft = _input.text;
      final next = key == LogicalKeyboardKey.arrowUp
          ? (cursor == null ? _history.length - 1 : (cursor - 1 < 0 ? 0 : cursor - 1))
          : (cursor == null ? null : cursor + 1);
      if (next == null || next >= _history.length) {
        _cursor = null;
        _setInput(_draft);
      } else {
        _cursor = next;
        _setInput(_history[next]);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.tab) {
      final typed = _input.text;
      final result = completeConsoleLine(typed, widget.host.paths);
      _setInput(result.line);
      if (result.options.isNotEmpty) {
        _append('$_prompt $typed', ConsoleTone.input);
        _append(result.options.join('   '), ConsoleTone.muted);
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _setInput(String text) => _input.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));

  void _submit(String _) {
    if (_running) return;
    final line = _input.text;
    _input.clear();
    unawaited(execute(line));
    _inputFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final style = codeMonoStyle(12, lineHeight: 1.55);
    final prompt = _prompt;
    Widget line(_Line line) {
      final color = consoleToneColor(line.tone, dark);
      if (line.tone == ConsoleTone.input && line.text.startsWith(prompt)) {
        return Text.rich(
          TextSpan(children: [
            TextSpan(text: prompt, style: TextStyle(color: consoleToneColor(ConsoleTone.success, dark))),
            TextSpan(text: line.text.substring(prompt.length)),
          ]),
          style: style.copyWith(color: color),
        );
      }
      return Text(line.text.isEmpty ? ' ' : line.text, style: style.copyWith(color: color));
    }

    // Clicking in the output types into the command line, but leaves text selection alone.
    return Listener(
      onPointerDown: (event) => _downAt = event.position,
      onPointerUp: (event) {
        final down = _downAt;
        if (down != null && (event.position - down).distance < 4) _inputFocus.requestFocus();
      },
      child: Semantics(
        label: 'Terminal output'.tr,
        liveRegion: true,
        child: SelectionArea(
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            itemCount: _lines.length + 1,
            itemBuilder: (context, index) {
              if (index < _lines.length) return line(_lines[index]);
              return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                Text(prompt, style: style.copyWith(color: consoleToneColor(_running ? ConsoleTone.muted : ConsoleTone.success, dark))),
                const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    label: 'Command'.tr,
                    child: TextField(
                      key: const ValueKey('react-console-input'),
                      controller: _input,
                      focusNode: _inputFocus,
                      readOnly: _running,
                      autocorrect: false,
                      enableSuggestions: false,
                      onChanged: (_) => _cursor = null,
                      onSubmitted: _submit,
                      onEditingComplete: () {},
                      style: style.copyWith(color: consoleToneColor(ConsoleTone.input, dark)),
                      cursorColor: consoleToneColor(ConsoleTone.input, dark),
                      decoration: InputDecoration(
                        isDense: true,
                        isCollapsed: true, contentPadding: EdgeInsets.zero,
                        border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none,
                        filled: false,
                        hintText: _running ? 'running… Ctrl+C to stop'.tr : '',
                        hintStyle: style.copyWith(color: const Color(0xFF8A8A8A)),
                      ),
                    ),
                  ),
                ),
              ]);
            },
          ),
        ),
      ),
    );
  }
}
