import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/widgets/hoverable.dart';
import '../../projects/widgets/react_project_card.dart' show SpinIcon, twText;
import '../builder_chrome.dart';
import '../react_builder_api.dart';
import 'code_editor_field.dart';
import 'code_theme.dart';
import 'console_commands.dart';
import 'packages_panel.dart';
import 'react_console_panel.dart';

const _consoleHeightKey = 'woxelo:react-console-height';
const _consoleDefaultHeight = 220.0;
const _consoleMinHeight = 96.0;

/// Shown for a file the backend marks `readonly`: part of the Woxelo setup
/// (entry points, the src/woxelo runtime, build configs). The backend refuses
/// to save them with a 422, so the editor doesn't offer to.
const lockedFileNote = /*tr*/ 'Read-only: part of the Woxelo setup';

/// What `touch` writes. The backend answers 202 for a new file that's blank or
/// only whitespace but never keeps it (seen 2026-11-10), so each new file
/// starts with a line that suits its type.
String newFileContent(String path) {
  final name = path.split('/').last;
  final extension = extensionOf(path);
  if (extension == 'css') return '/* $name */\n';
  if (extension == 'json') return '{}\n';
  if (extension == 'md') return '# ${name.replaceFirst(RegExp(r'\.md$', caseSensitive: false), '')}\n';
  if (extension == 'svg') return '<svg xmlns="http://www.w3.org/2000/svg"></svg>\n';
  return '// $name\n';
}

/// buildTree: paths → a sorted tree, with folders before files.
class _TreeNode {
  _TreeNode(this.path);
  final String path;
  final Map<String, _TreeNode> folders = {};
  final List<String> files = [];
}

_TreeNode _buildTree(List<ReactFile> files) {
  final root = _TreeNode('');
  for (final file in files) {
    final parts = file.path.split('/');
    var node = root;
    for (var index = 0; index < parts.length - 1; index++) {
      node = node.folders.putIfAbsent(parts[index], () => _TreeNode(parts.sublist(0, index + 1).join('/')));
    }
    node.files.add(file.path);
  }
  return root;
}

/// ReactSiteCodeEditor.jsx: the React builder's Code view, laid out like an
/// IDE: an explorer with folders, open-file tabs, the editor and a status bar.
/// Edits stay as drafts until saved.
///
/// Saving answers at once with `build_in`, and the backend builds by itself
/// that many seconds after the last save, taking more saves meanwhile (seen
/// 2026-11-15). The editor is only read-only while the AI is changing the
/// project.
///
/// Monaco has no Flutter equivalent: [CodeEditorField] is a native monospace
/// editor with line numbers and light syntax colouring.
class ReactCodeView extends ConsumerStatefulWidget {
  const ReactCodeView({
    super.key,
    required this.panel,
    required this.readOnly,
    required this.onActiveFileChange,
    required this.onDirtyChange,
    required this.onPublish,
  });

  final BuilderPanelContext panel;

  /// The AI is changing the files.
  final bool readOnly;
  final ValueChanged<String> onActiveFileChange;

  /// Whether any file has unsaved edits (the builder guards leaving and sending).
  final ValueChanged<bool> onDirtyChange;
  final VoidCallback onPublish;

  @override
  ConsumerState<ReactCodeView> createState() => _ReactCodeViewState();
}

class _ReactCodeViewState extends ConsumerState<ReactCodeView> {
  List<ReactFile>? _files;
  String _loadError = '';
  final Map<String, String> _drafts = {};
  List<String> _tabs = [];

  /// null: nothing chosen yet, so the home page opens. '': every tab was closed.
  String? _activePath;
  final Set<String> _collapsed = {};
  bool _saving = false;
  String _sidebar = 'explorer';
  String _confirmingDelete = '';
  bool _consoleOpen = false;
  bool _consoleUsed = false;
  double _consoleHeight = _consoleDefaultHeight;
  String _version = '';
  int _loadSeq = 0;
  final Map<String, CodeController> _controllers = {};
  final Set<Timer> _buildWaits = {};
  bool _reportedDirty = false;
  String? _reportedActive;
  SharedPreferences? _prefs;
  late final _host = _CodeConsoleHost(this);

  BuilderPanelContext get _panel => widget.panel;
  ReactBuilderApi get _api => _panel.api;
  String get _slug => _panel.slug;
  String get _siteVersion => _panel.session.site?.updatedAt ?? '';

  @override
  void initState() {
    super.initState();
    try {
      _prefs = ref.read(sharedPreferencesProvider);
      _consoleHeight = _prefs?.getDouble(_consoleHeightKey) ?? _consoleDefaultHeight;
    } catch (_) {
      // Without storage the size lasts until the app closes.
    }
    _version = _siteVersion;
    unawaited(_load());
  }

  @override
  void didUpdateWidget(ReactCodeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A new version of the project (the AI's change, a save's build): read the files again.
    if (_siteVersion != _version) {
      _version = _siteVersion;
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    for (final timer in _buildWaits) {
      timer.cancel();
    }
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final seq = ++_loadSeq;
    try {
      final next = await _api.files(_slug);
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _files = next;
        _loadError = '';
      });
      _syncControllers();
    } catch (error) {
      if (!mounted || seq != _loadSeq) return;
      setState(() => _loadError = reactErrorMessage(error, 'Could not load the code.'.tr));
    }
  }

  // ── derived state ───────────────────────────────────────────────────────

  Set<String> get _locked => {for (final f in _files ?? const <ReactFile>[]) if (f.readonly) f.path};

  String? _savedContent(String path) => (_files ?? const <ReactFile>[]).where((f) => f.path == path).firstOrNull?.content;

  String _contentOf(String path) => _drafts[path] ?? _savedContent(path) ?? '';

  String get _defaultPath {
    final files = _files ?? const <ReactFile>[];
    if (files.any((f) => f.path == 'src/pages/Home.jsx')) return 'src/pages/Home.jsx';
    return files.isEmpty ? '' : files.first.path;
  }

  String get _active => _activePath ?? _defaultPath;

  List<String> get _openTabs {
    final active = _active;
    return active.isNotEmpty && !_tabs.contains(active) ? [..._tabs, active] : _tabs;
  }

  bool get _busy => widget.readOnly || _saving;

  // ── editor controllers ──────────────────────────────────────────────────

  CodeController _controllerFor(String path) =>
      _controllers.putIfAbsent(path, () => CodeController(text: _contentOf(path), language: languageOf(path).$1));

  /// Files read again: an editor without a draft shows what's saved now.
  void _syncControllers() {
    final paths = {for (final f in _files ?? const <ReactFile>[]) f.path};
    for (final path in _controllers.keys.toList()) {
      if (!paths.contains(path)) {
        _controllers.remove(path)!.dispose();
        continue;
      }
      if (_drafts.containsKey(path)) continue;
      final saved = _savedContent(path) ?? '';
      final controller = _controllers[path]!;
      if (controller.text == saved) continue;
      final offset = controller.selection.baseOffset.clamp(0, saved.length);
      controller.value = TextEditingValue(text: saved, selection: TextSelection.collapsed(offset: offset));
    }
  }

  void _reportDirty() {
    final dirty = _drafts.isNotEmpty;
    if (dirty == _reportedDirty) return;
    _reportedDirty = dirty;
    widget.onDirtyChange(dirty);
  }

  // ── actions ─────────────────────────────────────────────────────────────

  void _openFile(String path) => setState(() {
    final tabs = _openTabs;
    _tabs = tabs.contains(path) ? tabs : [...tabs, path];
    _activePath = path;
  });

  /// The console's `open`: adds a tab without the default one.
  void _openFromConsole(String path) {
    if (!mounted) return;
    setState(() {
      if (!_tabs.contains(path)) _tabs = [..._tabs, path];
      _activePath = path;
    });
  }

  void _closeTab(String path) => setState(() {
    final tabs = _openTabs;
    final index = tabs.indexOf(path);
    final remaining = tabs.where((tab) => tab != path).toList();
    _tabs = remaining;
    if (path == _active) {
      _activePath = remaining.isEmpty ? '' : remaining[index.clamp(0, remaining.length - 1)];
    }
  });

  void _toggleFolder(String path) => setState(() => _collapsed.contains(path) ? _collapsed.remove(path) : _collapsed.add(path));

  void _handleChange(String path, String value) {
    // Nobody can type while read-only, so nothing then counts as an unsaved edit.
    if (_busy || _locked.contains(path)) return;
    final saved = _savedContent(path);
    setState(() {
      if (value != saved) {
        _drafts[path] = value;
      } else {
        _drafts.remove(path);
      }
    });
    _reportDirty();
  }

  /// Saves one file's draft. Throws the backend's message, for the caller to show.
  Future<void> _saveFileAt(String path) async {
    if (_locked.contains(path)) throw ConsoleHostError("{path} can't be edited. {note}.".trf({'path': path, 'note': lockedFileNote.tr}));
    final content = _drafts[path];
    if (content == null) return;
    setState(() => _saving = true);
    try {
      final reply = await _api.saveFile(_slug, path, content);
      if (mounted) {
        setState(() {
          _files = [
            for (final f in _files ?? const <ReactFile>[])
              f.path == path ? ReactFile(path: f.path, content: content, readonly: f.readonly) : f,
          ];
          // Typed again while it saved: that stays a draft.
          if (_drafts[path] == content) _drafts.remove(path);
        });
        _reportDirty();
      }
      _panel.onSaved(reply.site, reply);
    } catch (error) {
      throw ConsoleHostError(reactErrorMessage(error, 'Could not save the file.'.tr));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Deletes one file and starts the rebuild. Throws the backend's message.
  Future<void> _deleteFileAt(String path) async {
    final wasDefault = path == _defaultPath;
    setState(() => _saving = true);
    try {
      final reply = await _api.deleteFile(_slug, path);
      if (mounted) {
        setState(() {
          _files = (_files ?? const <ReactFile>[]).where((f) => f.path != path).toList();
          _drafts.remove(path);
          _tabs = _tabs.where((tab) => tab != path).toList();
          if (_activePath == path || (_activePath == null && wasDefault)) _activePath = '';
          _controllers.remove(path)?.dispose();
        });
        _reportDirty();
      }
      _panel.onSaved(reply.site, reply);
    } catch (error) {
      throw ConsoleHostError(reactErrorMessage(error, 'Could not delete the file.'.tr));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// New files may only go under src/; the backend says so itself when one can't.
  Future<void> _createFile(String path) async {
    final content = newFileContent(path);
    setState(() => _saving = true);
    try {
      final reply = await _api.saveFile(_slug, path, content);
      _panel.onSaved(reply.site, reply);
      if (mounted) {
        setState(() {
          _files = [...?_files, ReactFile(path: path, content: content)];
          if (!_tabs.contains(path)) _tabs = [..._tabs, path];
          _activePath = path;
        });
      }
    } catch (error) {
      throw ConsoleHostError(reactErrorMessage(error, 'Could not create the file.'.tr));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmDelete(String path) async {
    try {
      await _deleteFileAt(path);
    } on ConsoleHostError catch (error) {
      _panel.notify(error.message);
    } finally {
      if (mounted) setState(() => _confirmingDelete = '');
    }
  }

  /// Adds or removes packages. The answer's `lines` and `message` are passed on
  /// as the backend wrote them; a change (202) starts a rebuild.
  Future<PackageResult> _changePackages(bool add, List<String> names) async {
    try {
      final result = add ? await _api.addPackages(_slug, names) : await _api.removePackages(_slug, names);
      if (result.site != null) _panel.onSaved(result.site);
      return result;
    } catch (error) {
      throw ConsoleHostError(reactErrorMessage(error, 'Could not change the packages.'.tr));
    }
  }

  Future<void> _save() async {
    final active = _active;
    if (active.isEmpty || !_drafts.containsKey(active) || _saving || widget.readOnly || _locked.contains(active)) return;
    try {
      await _saveFileAt(active);
    } on ConsoleHostError catch (error) {
      _panel.notify(error.message);
    }
  }

  /// Resolves when the build that was just started ends. The new status
  /// arrives a moment after the request, so it first waits to see the build
  /// start, and gives up on that after a few seconds in case it finished in
  /// between.
  Future<BuildOutcome> _waitForBuild(ConsoleSignal signal) {
    final done = Completer<BuildOutcome>();
    final startedAt = DateTime.now();
    var seen = false;
    late final Timer timer;
    void finish(BuildOutcome outcome) {
      timer.cancel();
      _buildWaits.remove(timer);
      if (!done.isCompleted) done.complete(outcome);
    }

    timer = Timer.periodic(const Duration(milliseconds: 400), (_) {
      if (signal.aborted || !mounted) {
        finish(const BuildOutcome.stopped());
        return;
      }
      final session = _panel.session;
      // A save's build starts `build_in` seconds later; the session counts that as building.
      final building = session.building;
      if (building) seen = true;
      if (building || (!seen && DateTime.now().difference(startedAt) < const Duration(seconds: 5))) return;
      final site = session.site;
      finish(BuildOutcome(failed: site?.status == 'failed', error: site?.buildError ?? ''));
    });
    _buildWaits.add(timer);
    unawaited(signal.whenAborted.then((_) {
      if (timer.isActive) finish(const BuildOutcome.stopped());
    }));
    return done.future;
  }

  void _toggleConsole() => setState(() {
    _consoleOpen = !_consoleOpen;
    if (_consoleOpen) _consoleUsed = true;
  });

  // ── build ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final c = CodeColors(dark);
    final files = _files;

    final active = files == null ? '' : _active;
    if (files != null && active != _reportedActive) {
      _reportedActive = active;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onActiveFileChange(active);
      });
    }

    if (_loadError.isNotEmpty) {
      return ColoredBox(
        color: c.editor,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Align(
            alignment: Alignment.topLeft,
            child: Text(_loadError, style: twText(14, color: dark ? const Color(0xFFF87171) : const Color(0xFFDC2626))),
          ),
        ),
      );
    }
    if (files == null) {
      return ColoredBox(color: c.editor, child: Center(child: SpinIcon(size: 20, color: c.faint)));
    }
    if (files.isEmpty) {
      return ColoredBox(
        color: c.editor,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              'No code yet. Files appear here once the AI has written them.'.tr,
              textAlign: TextAlign.center,
              style: twText(14, color: c.faint),
            ),
          ),
        ),
      );
    }

    final locked = _locked;
    final activeDirty = _drafts.containsKey(active);
    final activeLocked = locked.contains(active);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): () => unawaited(_save()),
        // Ctrl+` toggles the console, as in VS Code.
        const SingleActivator(LogicalKeyboardKey.backquote, control: true): _toggleConsole,
      },
      child: FocusScope(
        child: ColoredBox(
          color: c.editor,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _sidebarView(c, dark, files, locked, active),
                Expanded(child: _editorColumn(c, dark, locked, active, activeDirty, activeLocked)),
              ]),
            ),
            _statusBar(active, activeDirty, activeLocked),
          ]),
        ),
      ),
    );
  }

  Widget _sidebarView(CodeColors c, bool dark, List<ReactFile> files, Set<String> locked, String active) {
    Widget tab(String id, String label, IconData? icon) {
      final on = _sidebar == id;
      return Semantics(
        selected: on,
        button: true,
        child: Hoverable(
          onTap: () => setState(() => _sidebar = id),
          builder: (h) {
            final fg = on || h ? c.heading : (dark ? c.faint : c.muted);
            return Container(
              padding: const EdgeInsets.only(bottom: 2),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: on ? CodeColors.blue : Colors.transparent)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null) ...[Icon(icon, size: 12, color: fg), const SizedBox(width: 4)],
                Text(label, style: twText(11, weight: FontWeight.w600, color: fg).copyWith(letterSpacing: .8)),
              ]),
            );
          },
        ),
      );
    }

    return Container(
      width: 240,
      decoration: BoxDecoration(color: c.sidebar, border: Border(right: BorderSide(color: c.border))),
      child: ListView(padding: const EdgeInsets.only(bottom: 12), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
          child: Wrap(spacing: 12, runSpacing: 4, children: [
            tab('explorer', 'EXPLORER'.tr, null),
            tab('packages', 'PACKAGES'.tr, LucideIcons.package),
          ]),
        ),
        if (_sidebar == 'packages')
          CodePackagesPanel(
            api: _api,
            slug: _slug,
            version: _version,
            busy: _busy,
            onChange: _changePackages,
            onNotify: _panel.notify,
          ),
        if (_sidebar == 'explorer') ..._treeRows(_buildTree(files), 0, c, dark, locked, active),
      ]),
    );
  }

  List<Widget> _treeRows(_TreeNode node, int depth, CodeColors c, bool dark, Set<String> locked, String active) {
    final rows = <Widget>[];
    final folders = node.folders.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
    for (final MapEntry(key: name, value: folder) in folders) {
      final closed = _collapsed.contains(folder.path);
      rows.add(Semantics(
        button: true,
        expanded: !closed,
        child: Hoverable(
          onTap: () => _toggleFolder(folder.path),
          builder: (h) => Container(
            color: h ? c.hover : null,
            padding: EdgeInsets.only(left: depth * 12 + 8, right: 8, top: 4, bottom: 4),
            child: Row(children: [
              Icon(closed ? LucideIcons.chevronRight : LucideIcons.chevronDown, size: 14, color: c.text),
              const SizedBox(width: 4),
              Icon(closed ? LucideIcons.folder : LucideIcons.folderOpen, size: 14, color: const Color(0xFFDCB67A)),
              const SizedBox(width: 4),
              Expanded(child: Text(name, overflow: TextOverflow.ellipsis, maxLines: 1, style: twText(13, color: c.text))),
            ]),
          ),
        ),
      ));
      if (!closed) rows.addAll(_treeRows(folder, depth + 1, c, dark, locked, active));
    }
    for (final path in [...node.files]..sort()) {
      rows.add(_FileRow(
        key: ValueKey('file:$path'),
        path: path,
        depth: depth,
        colors: c,
        dark: dark,
        active: path == active,
        dirty: _drafts.containsKey(path),
        isLocked: locked.contains(path),
        confirming: _confirmingDelete == path,
        busy: _busy,
        onOpen: () => _openFile(path),
        onAskDelete: () => setState(() => _confirmingDelete = path),
        onDelete: () => unawaited(_confirmDelete(path)),
        onCancelDelete: () => setState(() => _confirmingDelete = ''),
      ));
    }
    return rows;
  }

  Widget _editorColumn(CodeColors c, bool dark, Set<String> locked, String active, bool activeDirty, bool activeLocked) {
    final canSave = activeDirty && !_saving && !widget.readOnly && !activeLocked;
    final tabs = _openTabs;
    return LayoutBuilder(builder: (context, box) {
      final consoleHeight = _consoleHeight.clamp(_consoleMinHeight, box.maxHeight * .8 < _consoleMinHeight ? _consoleMinHeight : box.maxHeight * .8);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Open-file tabs and Save.
        Container(
          color: c.sidebar,
          height: 36,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final path in tabs)
                    _EditorTab(
                      key: ValueKey('tab:$path'),
                      path: path,
                      colors: c,
                      dark: dark,
                      active: path == active,
                      dirty: _drafts.containsKey(path),
                      isLocked: locked.contains(path),
                      onSelect: () => setState(() => _activePath = path),
                      onClose: () => _closeTab(path),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(4),
              child: Semantics(
                button: true,
                label: 'Save'.tr,
                child: Hoverable(
                  tooltip: activeLocked ? lockedFileNote.tr : (widget.readOnly ? 'Wait for the current build to finish'.tr : 'Save and rebuild (Ctrl+S)'.tr),
                  onTap: canSave ? () => unawaited(_save()) : null,
                  builder: (h) {
                    final fg = canSave ? Colors.white : c.lock;
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: canSave ? (h ? CodeColors.buttonHovered : CodeColors.button) : null,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        _saving ? SpinIcon(size: 14, color: fg) : Icon(LucideIcons.save, size: 14, color: fg),
                        const SizedBox(width: 6),
                        Text('Save'.tr, style: twText(12, weight: FontWeight.w500, color: fg)),
                      ]),
                    );
                  },
                ),
              ),
            ),
          ]),
        ),
        if (active.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(children: [
              Flexible(
                child: Text(
                  active.split('/').join(' › '),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: twText(12, color: c.muted),
                ),
              ),
              if (activeLocked) ...[
                const SizedBox(width: 8),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: c.chip, borderRadius: BorderRadius.circular(4)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(LucideIcons.lock, size: 12, color: c.muted),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(lockedFileNote.tr, overflow: TextOverflow.ellipsis, maxLines: 1, style: twText(11, color: c.muted)),
                      ),
                    ]),
                  ),
                ),
              ],
            ]),
          ),
          Expanded(
            child: CodeEditorField(
              key: ValueKey('editor:$active'),
              controller: _controllerFor(active),
              readOnly: widget.readOnly || _saving || activeLocked,
              readOnlyMessage: activeLocked ? lockedFileNote.tr : null,
              onChanged: (value) => _handleChange(active, value),
            ),
          ),
        ] else
          Expanded(child: Center(child: Text('Select a file to open it.'.tr, style: twText(14, color: c.faint)))),
        // Kept mounted once opened, so closing it keeps the output, as in VS Code.
        if (_consoleUsed)
          Offstage(
            offstage: !_consoleOpen,
            child: Container(
              height: consoleHeight,
              decoration: BoxDecoration(color: c.terminalBg, border: Border(top: BorderSide(color: c.border))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Semantics(
                  label: 'Resize the terminal'.tr,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.resizeRow,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onVerticalDragUpdate: (details) => setState(() {
                        final max = box.maxHeight * .8;
                        _consoleHeight = (_consoleHeight - details.delta.dy).clamp(_consoleMinHeight, max < _consoleMinHeight ? _consoleMinHeight : max);
                      }),
                      onVerticalDragEnd: (_) {
                        // Without storage the size lasts until the app closes.
                        unawaited(_prefs?.setDouble(_consoleHeightKey, _consoleHeight.roundToDouble()).catchError((_) => false));
                      },
                      child: const SizedBox(height: 4),
                    ),
                  ),
                ),
                SizedBox(
                  height: 28,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(children: [
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: CodeColors.blue))),
                        child: Text('TERMINAL'.tr, style: twText(11, weight: FontWeight.w600, color: c.heading).copyWith(letterSpacing: .8)),
                      ),
                      const Spacer(),
                      Semantics(
                        button: true,
                        label: 'Close the terminal'.tr,
                        child: Hoverable(
                          tooltip: 'Close (Ctrl+`)'.tr,
                          onTap: () => setState(() => _consoleOpen = false),
                          builder: (h) => Container(
                            width: 24,
                            height: 24,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: h ? c.hover : null, borderRadius: BorderRadius.circular(4)),
                            child: Icon(LucideIcons.x, size: 16, color: dark ? c.text : c.muted),
                          ),
                        ),
                      ),
                    ]),
                  ),
                ),
                Expanded(
                  child: ReactConsolePanel(
                    slug: _slug,
                    open: _consoleOpen,
                    host: _host,
                    prefs: _prefs,
                    onClose: () => setState(() => _consoleOpen = false),
                  ),
                ),
              ]),
            ),
          ),
      ]);
    });
  }

  Widget _statusBar(String active, bool activeDirty, bool activeLocked) {
    final status = _saving
        ? 'Saving…'.tr
        : widget.readOnly
        ? 'Building… read-only until it finishes'.tr
        : activeLocked
        ? lockedFileNote.tr
        : activeDirty
        ? 'Unsaved changes'.tr
        : 'All changes saved'.tr;
    final style = twText(12, color: Colors.white);
    return Container(
      height: 24,
      color: CodeColors.statusBar,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(children: [
        Semantics(
          button: true,
          toggled: _consoleOpen,
          label: 'Terminal'.tr,
          child: Hoverable(
            tooltip: 'Toggle the terminal (Ctrl+`)'.tr,
            onTap: _toggleConsole,
            builder: (h) => Container(
              height: 24,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              color: h || _consoleOpen ? Colors.white.withValues(alpha: .2) : null,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(LucideIcons.squareTerminal, size: 14, color: Colors.white),
                const SizedBox(width: 4),
                Text('Terminal'.tr, style: style),
              ]),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(child: Text(status, overflow: TextOverflow.ellipsis, maxLines: 1, style: style)),
        if (active.isNotEmpty) ...[
          const SizedBox(width: 12),
          ListenableBuilder(
            listenable: _controllerFor(active),
            builder: (context, _) {
              final controller = _controllerFor(active);
              final text = controller.text;
              final offset = controller.selection.isValid ? controller.selection.extentOffset.clamp(0, text.length) : 0;
              final before = text.substring(0, offset);
              final line = '\n'.allMatches(before).length + 1;
              final column = offset - (before.lastIndexOf('\n') + 1) + 1;
              return Text('Ln {line}, Col {column}'.trf({'line': line, 'column': column}), style: style);
            },
          ),
          const SizedBox(width: 16),
          Text(languageOf(active).$2.tr, style: style),
          const SizedBox(width: 6),
        ],
      ]),
    );
  }
}

/// consoleContext: what the console's commands read and call.
class _CodeConsoleHost implements ConsoleHost {
  _CodeConsoleHost(this._s);
  final _ReactCodeViewState _s;

  @override
  List<String> get paths => [for (final f in _s._files ?? const <ReactFile>[]) f.path]..sort();

  @override
  Set<String> get locked => _s._locked;

  @override
  String contentOf(String path) => _s._contentOf(path);

  @override
  Map<String, String> get drafts => Map.unmodifiable(_s._drafts);

  @override
  String get activePath => _s._files == null ? '' : _s._active;

  @override
  bool get busy => _s._busy;

  @override
  void openFile(String path) => _s._openFromConsole(path);

  @override
  Future<void> saveFile(String path) => _s._saveFileAt(path);

  @override
  Future<void> createFile(String path) => _s._createFile(path);

  @override
  Future<void> deleteFile(String path) => _s._deleteFileAt(path);

  @override
  Future<BuildLog> buildLog([int? after]) async {
    try {
      return await _s._api.buildLog(_s._slug, after: after);
    } catch (error) {
      throw ConsoleHostError(reactErrorMessage(error, 'Could not read the build log.'.tr));
    }
  }

  @override
  Future<PackageList> packages() async {
    try {
      return await _s._api.packages(_s._slug);
    } catch (error) {
      throw ConsoleHostError(reactErrorMessage(error, 'Could not read the packages.'.tr));
    }
  }

  @override
  Future<PackageResult> addPackages(List<String> names) => _s._changePackages(true, names);

  @override
  Future<PackageResult> removePackages(List<String> names) => _s._changePackages(false, names);

  @override
  Future<void> rebuild() async {
    try {
      _s._panel.onSaved(await _s._api.rebuild(_s._slug));
    } catch (error) {
      throw ConsoleHostError(reactErrorMessage(error, 'Could not start the build.'.tr));
    }
  }

  @override
  void publish() => _s.widget.onPublish();

  @override
  Future<BuildOutcome> waitForBuild(ConsoleSignal signal) => _s._waitForBuild(signal);
}

/// FileRow: one file in the explorer. Files that aren't locked get a delete
/// button on hover, which asks again in the row itself before anything is sent.
class _FileRow extends StatelessWidget {
  const _FileRow({
    super.key,
    required this.path,
    required this.depth,
    required this.colors,
    required this.dark,
    required this.active,
    required this.dirty,
    required this.isLocked,
    required this.confirming,
    required this.busy,
    required this.onOpen,
    required this.onAskDelete,
    required this.onDelete,
    required this.onCancelDelete,
  });

  final String path;
  final int depth;
  final CodeColors colors;
  final bool dark;
  final bool active;
  final bool dirty;
  final bool isLocked;
  final bool confirming;
  final bool busy;
  final VoidCallback onOpen;
  final VoidCallback onAskDelete;
  final VoidCallback onDelete;
  final VoidCallback onCancelDelete;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    final name = path.split('/').last;
    final indent = depth * 12.0 + 26;

    if (confirming) {
      return Container(
        color: c.dangerBg,
        padding: EdgeInsets.only(left: indent, right: 8, top: 4, bottom: 4),
        child: Row(children: [
          Expanded(child: Text('Delete {name}?'.trf({'name': name}), overflow: TextOverflow.ellipsis, maxLines: 1, style: twText(13, color: c.danger))),
          const SizedBox(width: 6),
          Opacity(
            opacity: busy ? .5 : 1,
            child: Hoverable(
              onTap: busy ? null : onDelete,
              builder: (h) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: h && !busy ? CodeColors.deleteRedHover : CodeColors.deleteRed,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text('Delete'.tr, style: twText(11, weight: FontWeight.w600, color: Colors.white)),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Hoverable(
            onTap: onCancelDelete,
            builder: (h) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: h ? (dark ? const Color(0x1AFFFFFF) : const Color(0x1A000000)) : null,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text('Cancel'.tr, style: twText(11, color: c.danger)),
            ),
          ),
        ]),
      );
    }

    return Hoverable(
      builder: (rowHover) => Container(
        color: active ? c.active : (rowHover ? c.hover : null),
        child: Row(children: [
          Expanded(
            child: Hoverable(
              tooltip: isLocked ? '$path\n${lockedFileNote.tr}' : path,
              onTap: onOpen,
              builder: (_) => Padding(
                padding: EdgeInsets.only(left: indent, right: 4, top: 4, bottom: 4),
                child: Row(children: [
                  codeFileIcon(path, dark),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      name,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                      style: twText(13, color: active ? c.strong : c.text),
                    ),
                  ),
                  if (isLocked) ...[
                    const SizedBox(width: 4),
                    Semantics(label: 'Read-only'.tr, child: Icon(LucideIcons.lock, size: 12, color: c.lock)),
                  ],
                  if (dirty) ...[
                    const SizedBox(width: 6),
                    Tooltip(
                      message: 'Unsaved changes'.tr,
                      child: Container(width: 8, height: 8, decoration: BoxDecoration(color: c.dot, shape: BoxShape.circle)),
                    ),
                  ],
                ]),
              ),
            ),
          ),
          if (!isLocked && !busy)
            Opacity(
              opacity: rowHover ? 1 : 0,
              child: Semantics(
                button: true,
                label: 'Delete {name}'.trf({'name': name}),
                child: Hoverable(
                  tooltip: 'Delete {name}'.trf({'name': name}),
                  onTap: onAskDelete,
                  builder: (h) => Container(
                    width: 20,
                    height: 20,
                    margin: const EdgeInsets.only(right: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: h ? c.buttonHover : null, borderRadius: BorderRadius.circular(4)),
                    child: Icon(LucideIcons.trash2, size: 14, color: c.text),
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

/// One open-file tab: the file, a lock if it's read-only, and ✕ (a dot while
/// it has unsaved edits).
class _EditorTab extends StatelessWidget {
  const _EditorTab({
    super.key,
    required this.path,
    required this.colors,
    required this.dark,
    required this.active,
    required this.dirty,
    required this.isLocked,
    required this.onSelect,
    required this.onClose,
  });

  final String path;
  final CodeColors colors;
  final bool dark;
  final bool active;
  final bool dirty;
  final bool isLocked;
  final VoidCallback onSelect;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    final name = path.split('/').last;
    return Hoverable(
      builder: (tabHover) => Container(
        padding: const EdgeInsets.only(left: 12, right: 6),
        decoration: BoxDecoration(
          color: active ? c.editor : (tabHover ? c.tabHover : null),
          border: Border(right: BorderSide(color: c.border)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Semantics(
            selected: active,
            button: true,
            child: Hoverable(
              tooltip: path,
              onTap: onSelect,
              builder: (_) => Row(mainAxisSize: MainAxisSize.min, children: [
                codeFileIcon(path, dark),
                const SizedBox(width: 6),
                Text(name, style: twText(13, color: active ? c.strong : (dark ? const Color(0xFF969696) : const Color(0xFF616161)))),
                if (isLocked) ...[
                  const SizedBox(width: 6),
                  Semantics(label: 'Read-only'.tr, child: Icon(LucideIcons.lock, size: 12, color: c.lock)),
                ],
              ]),
            ),
          ),
          const SizedBox(width: 6),
          Semantics(
            button: true,
            label: 'Close {name}'.trf({'name': name}),
            child: Hoverable(
              onTap: onClose,
              builder: (h) => Container(
                width: 20,
                height: 20,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: h ? c.buttonHover : null, borderRadius: BorderRadius.circular(4)),
                child: dirty
                    ? Container(width: 8, height: 8, decoration: BoxDecoration(color: c.dot, shape: BoxShape.circle))
                    : Opacity(
                        opacity: active || tabHover ? 1 : 0,
                        child: Icon(LucideIcons.x, size: 14, color: c.text),
                      ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
