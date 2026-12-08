import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../react_builder_api.dart';

/// reactSiteErrorMessage: the backend's own words, or [fallback].
String reactErrorMessage(Object error, String fallback) {
  final text = error is ApiException
      ? error.message
      : (error is ConsoleHostError ? error.message : (error is CommandError ? error.message : ''));
  return text.trim().isEmpty ? fallback : text;
}

/// react-site/reactConsoleCommands.js: the commands behind the console under
/// the Code view, after ebunode's features/terminal. Nothing runs on a
/// machine: every command reads the files the Code view already loaded, or
/// calls a route the builder already uses.
///
/// What the backend allows, probed on 2026-11-10: `/files` takes GET and PUT
/// only, and there's no route to delete, rename or move a file. A PUT for a
/// new path under src/ (.jsx, .js, .tsx, .ts, .css, .json, .svg or .md)
/// creates it; files marked `readonly` and other paths are refused with 422.
/// `/console` is the backend's real build log, which save, touch, build and
/// logs -f print as it grows.
///
/// A line is words with "double" or 'single' quotes and backslash escapes,
/// chained with `&&` (stop at the first failure) or `;` (run the next one
/// anyway).

/// ParseError: the line could not be read.
class ConsoleParseError implements Exception {
  const ConsoleParseError(this.message);
  final String message;

  @override
  String toString() => message;
}

/// CommandError: a command's own failure, printed in red; it stops an `&&` chain.
class CommandError implements Exception {
  const CommandError(this.message);
  final String message;

  @override
  String toString() => message;
}

/// What the Code view throws when a request fails: the backend's words.
class ConsoleHostError implements Exception {
  const ConsoleHostError(this.message);
  final String message;

  @override
  String toString() => message;
}

/// How a printed line is coloured (ReactConsolePanel.jsx's TONE).
enum ConsoleTone { normal, muted, success, error, warning, accent, input }

/// One step of a line: its words and how it joins the step before.
class ConsoleStep {
  const ConsoleStep(this.words, this.joiner);
  final List<String> words;

  /// '&&', ';' or null for the first.
  final String? joiner;
}

/// The web's AbortController: Ctrl+C stops a run.
class ConsoleSignal {
  bool _aborted = false;
  final _done = Completer<void>();

  bool get aborted => _aborted;
  Future<void> get whenAborted => _done.future;

  void abort() {
    if (_aborted) return;
    _aborted = true;
    _done.complete();
  }
}

/// How a build the console waited on ended (waitForBuild).
class BuildOutcome {
  const BuildOutcome({this.stopped = false, this.failed = false, this.error = ''});
  const BuildOutcome.stopped() : this(stopped: true);

  final bool stopped;
  final bool failed;
  final String error;
}

/// What the commands work with, read when they run so it's always current.
/// The Code view implements it (ReactSiteCodeEditor.jsx's consoleContext).
abstract class ConsoleHost {
  /// Sorted.
  List<String> get paths;
  Set<String> get locked;
  String contentOf(String path);
  Map<String, String> get drafts;
  String get activePath;

  /// A build or save is running: the editor is read-only.
  bool get busy;
  void openFile(String path);

  /// Each of these throws [ConsoleHostError] with the backend's words.
  Future<void> saveFile(String path);
  Future<void> createFile(String path);
  Future<void> deleteFile(String path);
  Future<BuildLog> buildLog([int? after]);
  Future<PackageList> packages();
  Future<PackageResult> addPackages(List<String> names);
  Future<PackageResult> removePackages(List<String> names);
  Future<void> rebuild();
  void publish();

  /// Resolves when the build that was just started ends.
  Future<BuildOutcome> waitForBuild(ConsoleSignal signal);
}

/// One command's run: where it prints, and what it may call.
class ConsoleRun {
  ConsoleRun({
    required this.host,
    required this.slug,
    required this.print,
    required this.signal,
    required this.clear,
    required this.close,
    required this.history,
  });

  final ConsoleHost host;
  final String slug;
  final void Function(String text, [ConsoleTone tone]) print;
  final ConsoleSignal signal;
  final void Function() clear;
  final void Function() close;
  final List<String> Function() history;

  Future<BuildOutcome> waitForBuild() => host.waitForBuild(signal);
}

final _space = RegExp(r'\s');

/// parseLine.
List<ConsoleStep> parseConsoleLine(String line) {
  final steps = <ConsoleStep>[];
  var words = <String>[];
  var word = StringBuffer();
  var inWord = false;
  String? quote;
  String? joiner;

  void endWord() {
    if (inWord) words.add(word.toString());
    word = StringBuffer();
    inWord = false;
  }

  void endStep(String next) {
    endWord();
    if (words.isEmpty) throw ConsoleParseError('syntax error near "{token}"'.trf({'token': next}));
    steps.add(ConsoleStep(words, joiner));
    words = [];
    joiner = next;
  }

  for (var index = 0; index < line.length; index += 1) {
    final char = line[index];
    if (quote != null) {
      if (char == quote) {
        quote = null;
      } else if (char == r'\' && quote == '"' && index + 1 < line.length) {
        word.write(line[index += 1]);
      } else {
        word.write(char);
      }
      continue;
    }
    if (char == '"' || char == "'") {
      quote = char;
      inWord = true;
    } else if (char == r'\' && index + 1 < line.length) {
      word.write(line[index += 1]);
      inWord = true;
    } else if (_space.hasMatch(char)) {
      endWord();
    } else if (char == '&' && index + 1 < line.length && line[index + 1] == '&') {
      endStep('&&');
      index += 1;
    } else if (char == ';') {
      endStep(';');
    } else if (char == '|' || char == '>' || char == '<' || char == r'$' || char == '`') {
      throw ConsoleParseError('"{char}" isn\'t supported. This console runs one command at a time, chained with && or ;'.trf({'char': char}));
    } else {
      word.write(char);
      inWord = true;
    }
  }
  if (quote != null) throw ConsoleParseError('missing closing {quote}'.trf({'quote': quote}));
  endWord();
  if (words.isNotEmpty) {
    steps.add(ConsoleStep(words, joiner));
  } else if (joiner != null) {
    throw ConsoleParseError('syntax error near "{token}"'.trf({'token': joiner}));
  }
  return steps;
}

// ── paths ──────────────────────────────────────────────────────────────────

String _clean(String? raw) => (raw ?? '')
    .trim()
    .replaceFirst(RegExp(r'^~/?'), '')
    .replaceFirst(RegExp(r'^\./'), '')
    .replaceFirst(RegExp(r'^/+'), '')
    .replaceFirst(RegExp(r'/+$'), '');

bool _folderExists(List<String> paths, String folder) =>
    folder.isEmpty || paths.any((path) => path.startsWith('$folder/'));

/// A file the person named: its full path, or a name only one file has (`Home.jsx`).
String _resolveFile(List<String> paths, String raw) {
  final wanted = _clean(raw);
  if (wanted.isEmpty) throw CommandError('Name a file.'.tr);
  if (paths.contains(wanted)) return wanted;
  final matches = paths.where((path) => path == wanted || path.endsWith('/$wanted')).toList();
  if (matches.length == 1) return matches.first;
  if (matches.length > 1) throw CommandError('"{name}" matches {count} files: {files}'.trf({'name': raw, 'count': matches.length, 'files': matches.join(', ')}));
  if (_folderExists(paths, wanted)) throw CommandError('{path} is a folder.'.trf({'path': wanted}));
  throw CommandError('No such file: {name}'.trf({'name': raw}));
}

String _resolveFolder(List<String> paths, String? raw) {
  final folder = _clean(raw);
  if (_folderExists(paths, folder)) return folder;
  if (paths.contains(folder)) throw CommandError('{path} is a file.'.trf({'path': folder}));
  throw CommandError('No such folder: {name}'.trf({'name': raw}));
}

/// What's directly inside a folder: its folders, then its files.
({List<String> folders, List<String> files}) _listFolder(List<String> paths, String folder) {
  final prefix = folder.isEmpty ? '' : '$folder/';
  final folders = <String>{};
  final files = <String>[];
  for (final path in paths) {
    if (!path.startsWith(prefix)) continue;
    final rest = path.substring(prefix.length);
    final slash = rest.indexOf('/');
    if (slash == -1) {
      files.add(rest);
    } else {
      folders.add(rest.substring(0, slash));
    }
  }
  return (folders: folders.toList()..sort(), files: files..sort());
}

void _drawTree(List<String> paths, String folder, ConsoleRun c, [String indent = '']) {
  final listed = _listFolder(paths, folder);
  final entries = [
    for (final name in listed.folders) (name, true),
    for (final name in listed.files) (name, false),
  ];
  for (var index = 0; index < entries.length; index++) {
    final (name, isFolder) = entries[index];
    final last = index == entries.length - 1;
    c.print('$indent${last ? '└── ' : '├── '}$name${isFolder ? '/' : ''}', isFolder ? ConsoleTone.accent : ConsoleTone.normal);
    if (isFolder) _drawTree(paths, folder.isEmpty ? name : '$folder/$name', c, '$indent${last ? '    ' : '│   '}');
  }
}

// ── commands ───────────────────────────────────────────────────────────────

final _flag = RegExp(r'^-\w+$');

({Set<String> on, List<String> rest}) _flags(List<String> args) => (
  on: {for (final arg in args.where(_flag.hasMatch)) ...arg.substring(1).split('')},
  rest: args.where((arg) => !_flag.hasMatch(arg)).toList(),
);

/// How the backend's build log streams (`s`) are coloured.
const _logTones = {
  'cmd': ConsoleTone.accent,
  'ok': ConsoleTone.success,
  'info': ConsoleTone.muted,
  'out': ConsoleTone.normal,
  'err': ConsoleTone.error,
  'error': ConsoleTone.error,
  'warn': ConsoleTone.warning,
};
const _logPollMs = 1500;

void _printLog(List<BuildLogLine> lines, ConsoleRun c) {
  for (final entry in lines) {
    c.print(entry.line, _logTones[entry.kind] ?? ConsoleTone.normal);
  }
}

Future<void> _pause(int ms, ConsoleSignal signal) {
  final done = Completer<void>();
  final timer = Timer(Duration(milliseconds: ms), () {
    if (!done.isCompleted) done.complete();
  });
  unawaited(signal.whenAborted.then((_) {
    timer.cancel();
    if (!done.isCompleted) done.complete();
  }));
  return done.future;
}

/// Where the build log ends now, so a build started next prints only its own lines.
Future<int?> _logCursor(ConsoleRun c) async {
  try {
    return (await c.host.buildLog()).last;
  } catch (_) {
    return null;
  }
}

/// Prints the build log from [from] until [until] settles, then once more for
/// the last lines. A dropped poll just tries again; the log is only for watching.
Future<BuildOutcome> _followLog(ConsoleRun c, int from, Future<BuildOutcome> until) async {
  var cursor = from;
  var settled = false;
  final result = until.whenComplete(() => settled = true);
  Future<void> flush() async {
    try {
      final log = await c.host.buildLog(cursor);
      if (!c.signal.aborted) _printLog(log.lines, c);
      cursor = log.last;
    } catch (_) {
      // Try again on the next tick.
    }
  }

  while (!settled && !c.signal.aborted) {
    await _pause(_logPollMs, c.signal);
    await flush();
  }
  if (!c.signal.aborted) await flush();
  return result;
}

/// Waits for the build the builder is polling, prints its log, and reports how it ended.
Future<int> _reportBuild(ConsoleRun c, int? from) async {
  c.print('Building… Ctrl+C stops watching; the build carries on.'.tr, ConsoleTone.muted);
  final result = from == null ? await c.waitForBuild() : await _followLog(c, from, c.waitForBuild());
  if (result.stopped) return 0;
  if (result.failed) {
    c.print('Build failed: {error}'.trf({'error': result.error.isEmpty ? 'no reason given'.tr : result.error}), ConsoleTone.error);
    return 1;
  }
  c.print('Built. The preview is up to date. Publish to put it live.'.tr, ConsoleTone.success);
  return 0;
}

const _notAvailable = {
  'files': /*tr*/ "{command} isn't available: the backend can't move or copy files. Create one with touch, delete one with rm, or ask the AI in the chat.",
  'shell': /*tr*/ "{command} isn't available: this isn't a shell on the server. Builds run on Woxelo's servers; use npm install, npm run build and logs.",
  'git': /*tr*/ "{command} isn't available. Version history is in Quick Actions, where you can restore an earlier version.",
  'cd': /*tr*/ "{command} isn't available. The console always works from the project's root. Name the folder instead: ls src/pages",
};

const _unavailable = {
  'mkdir': 'files', 'rmdir': 'files', 'mv': 'files', 'cp': 'files',
  'npx': 'shell', 'bun': 'shell', 'node': 'shell', 'tsc': 'shell', 'curl': 'shell', 'wget': 'shell', 'sudo': 'shell', 'bash': 'shell', 'sh': 'shell',
  'git': 'git', 'cd': 'cd',
};

/// Other names the terminal accepts, after backend's "Packages, Code & Terminal" doc.
const _aliases = {'dir': 'ls', 'cls': 'clear', '?': 'help'};

/// `cat` prints this many lines at most.
const _catMaxLines = 300;

/// Flags npm takes but the backend ignores: everything is a regular dependency.
const _ignoredNpmFlags = {'-D', '--save-dev', '-S', '--save', '-E', '--save-exact'};

const _npmRegistry = 'https://registry.npmjs.org';

void _printPackageLines(List<String> lines, ConsoleRun c) {
  for (final line in lines) {
    c.print(line, line.startsWith('+') ? ConsoleTone.success : (line.startsWith('-') ? ConsoleTone.warning : ConsoleTone.normal));
  }
}

/// Adds or removes packages, prints the backend's own lines and message, then
/// follows the rebuild it starts. Nothing changed (200) means no build.
Future<int> _changePackages(ConsoleRun c, bool add, List<String> names) async {
  // No check for a running build here: the backend answers 409 in its own words.
  final from = await _logCursor(c);
  final result = add ? await c.host.addPackages(names) : await c.host.removePackages(names);
  _printPackageLines(result.lines, c);
  final message = result.message ?? '';
  if (!result.changed) {
    if (message.isNotEmpty) c.print(message, ConsoleTone.muted);
    return 0;
  }
  if (message.isNotEmpty) c.print(message);
  return _reportBuild(c, from);
}

Future<int> _rebuildNow(ConsoleRun c) async {
  final from = await _logCursor(c);
  await c.host.rebuild();
  return _reportBuild(c, from);
}

/// npm's registry. Its error text is shown as it came. Tests may replace it.
Future<Object?> Function(String url, ConsoleSignal signal) consoleRegistryFetch = _registryJson;

Future<Object?> _registryJson(String url, ConsoleSignal signal) async {
  final cancel = CancelToken();
  unawaited(signal.whenAborted.then((_) => cancel.cancel()));
  final Response<String> response;
  try {
    response = await Dio().get<String>(
      url,
      cancelToken: cancel,
      options: Options(
        responseType: ResponseType.plain,
        headers: {'Accept': 'application/json'},
        validateStatus: (_) => true,
      ),
    );
  } on DioException catch (e) {
    if (signal.aborted) rethrow;
    throw CommandError("Couldn't reach npm: {error}".trf({'error': e.message ?? 'no answer'.tr}));
  }
  final text = response.data ?? '';
  Object? data;
  try {
    data = jsonDecode(text);
  } catch (_) {
    // Not JSON: shown as it came below.
  }
  final status = response.statusCode ?? 0;
  if (status < 200 || status >= 300) {
    final map = data is Map ? data : const {};
    final why = map['error'] ?? map['message'] ?? (text.length > 200 ? text.substring(0, 200) : text);
    throw CommandError('npm answered {status}: {reason}'.trf({'status': status, 'reason': why}));
  }
  return data;
}

String _formatBytes(Object? value) {
  if (value is! num || !value.isFinite) return '';
  if (value < 1024) return '$value B';
  if (value < 1024 * 1024) return '${(value / 1024).toStringAsFixed(1)} kB';
  return '${(value / 1024 / 1024).toStringAsFixed(1)} MB';
}

Future<int> _npmSearch(ConsoleRun c, List<String> words) async {
  if (words.isEmpty) throw CommandError('usage: {usage}'.trf({'usage': 'npm search <words>'}));
  final data = await consoleRegistryFetch(
    '$_npmRegistry/-/v1/search?size=10&text=${Uri.encodeComponent(words.join(' '))}',
    c.signal,
  );
  final results = data is Map && data['objects'] is List ? data['objects'] as List : const [];
  if (results.isEmpty) {
    c.print('No packages found.'.tr, ConsoleTone.muted);
    return 1;
  }
  for (final result in results) {
    final item = result is Map && result['package'] is Map ? result['package'] as Map : const {};
    c.print('${item['name']}@${item['version']}', ConsoleTone.accent);
    final description = '${item['description'] ?? ''}';
    if (description.isNotEmpty) c.print('  $description');
  }
  return 0;
}

Future<int> _npmView(ConsoleRun c, List<String> args) async {
  if (args.isEmpty) throw CommandError('usage: {usage}'.trf({'usage': 'npm view <package>'}));
  final spec = args.first;
  // "@scope/name@1.2.3" or "name@^2": the name is everything before the last @ after the first character.
  final at = spec.lastIndexOf('@');
  final name = at > 0 ? spec.substring(0, at) : spec;
  // /<name>/latest is one version's manifest; the full document can be megabytes.
  final data = await consoleRegistryFetch('$_npmRegistry/${name.replaceFirst('/', '%2F')}/latest', c.signal);
  final version = data is Map ? data : const {};
  String field(String key) => version[key] == null ? '' : '${version[key]}';
  c.print('${field('name').isEmpty ? name : field('name')}@${field('version').isEmpty ? '?' : field('version')}', ConsoleTone.accent);
  if (field('description').isNotEmpty) c.print(field('description'));
  final dist = version['dist'] is Map ? version['dist'] as Map : const {};
  final size = _formatBytes(dist['unpackedSize']);
  if (size.isNotEmpty) c.print('unpacked size: {size}'.trf({'size': size}));
  final peers = version['peerDependencies'] is Map ? (version['peerDependencies'] as Map).entries.toList() : const [];
  if (peers.isNotEmpty) c.print('peer dependencies: {list}'.trf({'list': peers.map((e) => '${e.key}@${e.value}').join(', ')}));
  if (field('homepage').isNotEmpty) c.print('homepage: {url}'.trf({'url': field('homepage')}));
  if (field('deprecated').isNotEmpty) c.print('deprecated: {reason}'.trf({'reason': field('deprecated')}), ConsoleTone.warning);
  return 0;
}

Future<int> _listPackages(ConsoleRun c) async {
  final list = await c.host.packages();
  c.print('Woxelo setup (always installed)'.tr, ConsoleTone.accent);
  for (final p in list.core) {
    c.print('  ${p.name}@${p.version}');
  }
  c.print('Added ({count} of {max})'.trf({'count': list.packages.length, 'max': list.max}), ConsoleTone.accent);
  if (list.packages.isEmpty) c.print('  ${'none'.tr}', ConsoleTone.muted);
  for (final p in list.packages) {
    c.print('  ${p.name}@${p.version}');
  }
  return 0;
}

/// npm, and the yarn/pnpm words for the same things.
Future<int> _runNpm(ConsoleRun c, List<String> args) async {
  final sub = args.isEmpty ? '' : args.first;
  final names = args.skip(1).where((arg) => !_ignoredNpmFlags.contains(arg)).toList();
  switch (sub) {
    case 'install' || 'i' || 'add':
      return names.isNotEmpty ? _changePackages(c, true, names) : _rebuildNow(c);
    case 'uninstall' || 'rm' || 'remove' || 'un' || 'r':
      if (names.isEmpty) throw CommandError('usage: {usage}'.trf({'usage': 'npm uninstall <package>…'}));
      return _changePackages(c, false, names);
    case 'ls' || 'list':
      return _listPackages(c);
    case 'build':
      return _rebuildNow(c);
    case 'run':
      final script = names.isEmpty ? '' : names.first;
      if (script == 'build') return _rebuildNow(c);
      if (const ['dev', 'start', 'preview'].contains(script)) return _runNpm(c, [script]);
      throw CommandError('npm run {script}: only build, dev, start and preview are available.'.trf({'script': script}));
    case 'dev' || 'start' || 'preview':
      c.print('The live preview runs on Woxelo: open the Preview tab at the top. Saved changes rebuild it.'.tr, ConsoleTone.muted);
      return 0;
    case 'search' || 's' || 'find':
      return _npmSearch(c, names);
    case 'view' || 'info' || 'show':
      return _npmView(c, names);
    default:
      throw CommandError('npm {command}: not available here. Type help to see the npm commands.'.trf({'command': sub}));
  }
}

/// One entry of [consoleCommands].
class ConsoleCommand {
  const ConsoleCommand({required this.usage, required this.summary, required this.group, this.run});

  final String usage;
  final String summary;
  final String group;

  /// Null for the help-only entries (`npm ls`, …).
  final Future<int?> Function(ConsoleRun c, List<String> args)? run;
}

/// COMMANDS, in the web's order.
final Map<String, ConsoleCommand> consoleCommands = {
  'ls': ConsoleCommand(
    usage: 'ls [folder]', summary: /*tr*/ "List a folder (the project's root by default)", group: 'Files',
    run: (c, args) async {
      final paths = c.host.paths;
      final folder = _resolveFolder(paths, args.firstOrNull);
      final listed = _listFolder(paths, folder);
      for (final name in listed.folders) {
        c.print('$name/', ConsoleTone.accent);
      }
      for (final name in listed.files) {
        c.print(name);
      }
      return 0;
    },
  ),
  'tree': ConsoleCommand(
    usage: 'tree [folder]', summary: /*tr*/ 'Show a folder and everything in it', group: 'Files',
    run: (c, args) async {
      final paths = c.host.paths;
      final folder = _resolveFolder(paths, args.firstOrNull);
      c.print(folder.isEmpty ? '.' : folder, ConsoleTone.accent);
      _drawTree(paths, folder, c);
      return 0;
    },
  ),
  'cat': ConsoleCommand(
    usage: 'cat <file>…', summary: /*tr*/ 'Print a file (first 300 lines), with any unsaved edits', group: 'Files',
    run: (c, args) async {
      if (args.isEmpty) throw CommandError('usage: {usage}'.trf({'usage': 'cat <file>…'}));
      for (final raw in args) {
        final path = _resolveFile(c.host.paths, raw);
        final lines = c.host.contentOf(path).split('\n');
        c.print(lines.take(_catMaxLines).join('\n'));
        if (lines.length > _catMaxLines) {
          c.print('… {count} more lines. open {path} to see them all.'.trf({'count': lines.length - _catMaxLines, 'path': path}), ConsoleTone.muted);
        }
      }
      return 0;
    },
  ),
  'open': ConsoleCommand(
    usage: 'open <file>', summary: /*tr*/ 'Open a file in the editor', group: 'Files',
    run: (c, args) async {
      if (args.isEmpty) throw CommandError('usage: {usage}'.trf({'usage': 'open <file>'}));
      c.host.openFile(_resolveFile(c.host.paths, args.first));
      return 0;
    },
  ),
  'grep': ConsoleCommand(
    usage: 'grep [-i] <text> [folder]', summary: /*tr*/ "Find text in the project's files", group: 'Files',
    run: (c, args) async {
      final parsed = _flags(args);
      final needle = parsed.rest.firstOrNull;
      if (needle == null || needle.isEmpty) throw CommandError('usage: {usage}'.trf({'usage': 'grep [-i] <text> [folder]'}));
      final paths = c.host.paths;
      final folder = _resolveFolder(paths, parsed.rest.length > 1 ? parsed.rest[1] : null);
      final ignoreCase = parsed.on.contains('i');
      final wanted = ignoreCase ? needle.toLowerCase() : needle;
      var found = 0;
      for (final path in paths.where((item) => folder.isEmpty || item.startsWith('$folder/'))) {
        final lines = c.host.contentOf(path).split('\n');
        for (var index = 0; index < lines.length; index++) {
          final line = lines[index];
          if (!(ignoreCase ? line.toLowerCase() : line).contains(wanted)) continue;
          found += 1;
          c.print('$path:${index + 1}: ${line.trim()}');
        }
      }
      if (found == 0) {
        c.print('No matches.'.tr, ConsoleTone.muted);
        return 1;
      }
      return 0;
    },
  ),
  'find': ConsoleCommand(
    usage: 'find <name>', summary: /*tr*/ 'Find files whose name contains this', group: 'Files',
    run: (c, args) async {
      if (args.isEmpty || args.first.isEmpty) throw CommandError('usage: {usage}'.trf({'usage': 'find <name>'}));
      final wanted = args.first.toLowerCase().replaceAll('*', '');
      final matches = c.host.paths.where((path) => path.split('/').last.toLowerCase().contains(wanted)).toList();
      for (final path in matches) {
        c.print(path);
      }
      if (matches.isEmpty) {
        c.print('No files found.'.tr, ConsoleTone.muted);
        return 1;
      }
      return 0;
    },
  ),
  'status': ConsoleCommand(
    usage: 'status', summary: /*tr*/ 'Unsaved files, and whether a build is running', group: 'Edits',
    run: (c, args) async {
      final busy = c.host.busy;
      c.print(busy ? 'A build is running. Saving waits until it finishes.'.tr : 'No build running.'.tr,
          busy ? ConsoleTone.warning : ConsoleTone.muted);
      final unsaved = c.host.drafts.keys.toList()..sort();
      if (unsaved.isEmpty) {
        c.print('All changes saved.'.tr, ConsoleTone.success);
        return 0;
      }
      c.print('Unsaved:'.tr, ConsoleTone.warning);
      for (final path in unsaved) {
        c.print('  $path', ConsoleTone.warning);
      }
      return 0;
    },
  ),
  'save': ConsoleCommand(
    usage: 'save [file]', summary: /*tr*/ 'Save a file (the open one by default) and rebuild', group: 'Edits',
    run: (c, args) async {
      final path = args.isNotEmpty ? _resolveFile(c.host.paths, args.first) : c.host.activePath;
      if (path.isEmpty) throw CommandError('No file is open. Name one: {example}'.trf({'example': 'save src/pages/Home.jsx'}));
      if (c.host.locked.contains(path)) throw CommandError("{path} can't be edited: it's part of the Woxelo setup.".trf({'path': path}));
      if (!c.host.drafts.containsKey(path)) {
        c.print('{path} has no unsaved changes.'.trf({'path': path}), ConsoleTone.muted);
        return 0;
      }
      final from = await _logCursor(c);
      await c.host.saveFile(path);
      c.print('Saved {path}.'.trf({'path': path}), ConsoleTone.success);
      return _reportBuild(c, from);
    },
  ),
  'touch': ConsoleCommand(
    usage: 'touch <src/file>', summary: /*tr*/ 'Create an empty file under src/ and rebuild', group: 'Edits',
    run: (c, args) async {
      final path = _clean(args.firstOrNull);
      if (path.isEmpty) throw CommandError('usage: {usage}'.trf({'usage': 'touch src/components/Card.jsx'}));
      if (c.host.paths.contains(path)) {
        c.print('{path} already exists.'.trf({'path': path}), ConsoleTone.muted);
        return 0;
      }
      final from = await _logCursor(c);
      await c.host.createFile(path);
      c.print('Created {path}.'.trf({'path': path}), ConsoleTone.success);
      return _reportBuild(c, from);
    },
  ),
  'rm': ConsoleCommand(
    usage: 'rm <file>', summary: /*tr*/ 'Delete a file and rebuild (restore it from Versions)', group: 'Edits',
    run: (c, args) async {
      final rest = _flags(args).rest;
      if (rest.isEmpty) throw CommandError('usage: {usage}'.trf({'usage': 'rm src/components/Card.jsx'}));
      final path = _resolveFile(c.host.paths, rest.first);
      final from = await _logCursor(c);
      await c.host.deleteFile(path);
      c.print('Deleted {path}.'.trf({'path': path}), ConsoleTone.success);
      return _reportBuild(c, from);
    },
  ),
  'build': ConsoleCommand(
    usage: 'build', summary: /*tr*/ 'Rebuild from the saved files (no AI tokens)', group: 'Build',
    run: (c, args) => _rebuildNow(c),
  ),
  'logs': ConsoleCommand(
    usage: 'logs [-f]', summary: /*tr*/ "The last build's output on Woxelo's servers; -f follows a running build", group: 'Build',
    run: (c, args) async {
      final log = await c.host.buildLog();
      // The log runs across builds; show the latest one.
      final start = log.lines.map((entry) => entry.line).toList().lastIndexOf('── Build started ──');
      final latest = start == -1 ? log.lines : log.lines.sublist(start - 1 < 0 ? 0 : start - 1);
      if (latest.isEmpty) c.print('No builds logged yet.'.tr, ConsoleTone.muted);
      _printLog(latest, c);
      if (!_flags(args).on.contains('f')) return 0;
      if (!c.host.busy) {
        c.print('No build running.'.tr, ConsoleTone.muted);
        return 0;
      }
      return _reportBuild(c, log.last);
    },
  ),
  'npm': ConsoleCommand(
    usage: 'npm install <pkg>…', summary: /*tr*/ 'Add packages (i, add) and rebuild; with no name, reinstall and rebuild', group: 'Packages',
    run: _runNpm,
  ),
  'npm uninstall': const ConsoleCommand(usage: 'npm uninstall <pkg>…', summary: /*tr*/ 'Remove packages (rm, remove, un) and rebuild', group: 'Packages'),
  'npm ls': const ConsoleCommand(usage: 'npm ls', summary: /*tr*/ "This project's packages and Woxelo's core ones", group: 'Packages'),
  'npm run build': const ConsoleCommand(usage: 'npm run build', summary: /*tr*/ 'Rebuild (also reinstalls packages)', group: 'Packages'),
  'npm run dev': const ConsoleCommand(usage: 'npm run dev', summary: /*tr*/ 'Where the live preview is (start, preview)', group: 'Packages'),
  'npm search': const ConsoleCommand(usage: 'npm search <words>', summary: /*tr*/ 'Search npm (s, find)', group: 'Packages'),
  'npm view': const ConsoleCommand(usage: 'npm view <pkg>', summary: /*tr*/ 'Version, size, peer dependencies, homepage (info, show)', group: 'Packages'),
  'yarn': ConsoleCommand(
    usage: 'yarn add|remove <pkg>…', summary: /*tr*/ 'The same as npm install / uninstall; yarn alone reinstalls', group: 'Packages',
    run: (c, args) async {
      final sub = args.firstOrNull;
      final rest = args.skip(1).toList();
      if (sub == null || sub == 'install') return _runNpm(c, ['install']);
      if (sub == 'add') return _runNpm(c, ['install', ...rest]);
      if (sub == 'remove') return _runNpm(c, ['uninstall', ...rest]);
      return _runNpm(c, args);
    },
  ),
  'pnpm': ConsoleCommand(
    usage: 'pnpm add|remove <pkg>…', summary: /*tr*/ 'The same as npm install / uninstall', group: 'Packages',
    run: _runNpm,
  ),
  'publish': ConsoleCommand(
    usage: 'publish', summary: /*tr*/ 'Open Publish, to put the latest build live', group: 'Build',
    run: (c, args) async {
      c.host.publish();
      return 0;
    },
  ),
  'help': ConsoleCommand(
    usage: 'help [command]', summary: /*tr*/ 'List the commands, or explain one', group: 'Console',
    run: (c, args) async {
      if (args.isNotEmpty) {
        final command = consoleCommands[args.join(' ')] ?? consoleCommands[_aliases[args.first] ?? args.first];
        if (command == null) throw CommandError('No such command: {name}'.trf({'name': args.join(' ')}));
        c.print(command.usage, ConsoleTone.accent);
        c.print(command.summary.tr);
        return 0;
      }
      for (final group in const [/*tr*/ 'Files', /*tr*/ 'Edits', /*tr*/ 'Packages', /*tr*/ 'Build', /*tr*/ 'Console']) {
        c.print(group.tr, ConsoleTone.accent);
        for (final command in consoleCommands.values.where((command) => command.group == group)) {
          c.print('  ${command.usage.padRight(28)}${command.summary.tr}');
        }
      }
      c.print('Chain commands with && or ;  ·  ↑/↓ history  ·  Tab completes  ·  Ctrl+C stops  ·  Ctrl+L clears'.tr, ConsoleTone.muted);
      return 0;
    },
  ),
  'clear': ConsoleCommand(
    usage: 'clear', summary: /*tr*/ 'Clear the console (Ctrl+L)', group: 'Console',
    run: (c, args) async {
      c.clear();
      return 0;
    },
  ),
  'history': ConsoleCommand(
    usage: 'history', summary: /*tr*/ 'The commands run before', group: 'Console',
    run: (c, args) async {
      final past = c.history();
      for (var index = 0; index < past.length; index++) {
        c.print('${'${index + 1}'.padLeft(4)}  ${past[index]}');
      }
      return 0;
    },
  ),
  'echo': ConsoleCommand(
    usage: 'echo <text>', summary: /*tr*/ 'Print text', group: 'Console',
    run: (c, args) async {
      c.print(args.join(' '));
      return 0;
    },
  ),
  'pwd': ConsoleCommand(
    usage: 'pwd', summary: /*tr*/ "The project's folder", group: 'Console',
    run: (c, args) async {
      c.print('~/${c.slug}');
      return 0;
    },
  ),
  'exit': ConsoleCommand(
    usage: 'exit', summary: /*tr*/ 'Close the console', group: 'Console',
    run: (c, args) async {
      c.close();
      return 0;
    },
  ),
};

/// runCommand: runs one command. Returns 0 when it worked.
Future<int> runConsoleCommand(List<String> words, ConsoleRun c) async {
  final typed = words.first;
  final args = words.sublist(1);
  final name = _aliases[typed] ?? typed;
  final command = consoleCommands[name];
  if (command == null || command.run == null) {
    final why = _notAvailable[_unavailable[name]];
    c.print(why != null ? why.trf({'command': name}) : '{command}: command not found. Type help to see the commands.'.trf({'command': typed}),
        why != null ? ConsoleTone.warning : ConsoleTone.error);
    return 127;
  }
  try {
    return await command.run!(c, args) ?? 0;
  } catch (error) {
    if (c.signal.aborted) return 130;
    c.print(
      error is CommandError ? error.message : '$name: ${_messageOf(error)}',
      ConsoleTone.error,
    );
    return 1;
  }
}

String _messageOf(Object error) {
  final text = switch (error) {
    ConsoleHostError(:final message) => message,
    ConsoleParseError(:final message) => message,
    _ => '',
  };
  return text.isEmpty ? 'something went wrong'.tr : text;
}

/// complete: Tab completes a command name, or the last word as a file or folder.
({String line, List<String> options}) completeConsoleLine(String line, List<String> paths) {
  final words = line.split(RegExp(r'\s+'));
  final last = words.removeLast();
  List<String> fullPaths() => [
    for (final path in paths)
      for (final (index, _) in path.split('/').indexed)
        path.split('/').sublist(0, index + 1).join('/') + (index < path.split('/').length - 1 ? '/' : ''),
  ];
  // A bare name completes to the file's name alone, which commands accept when only one file has it.
  List<String> names() => [for (final path in paths) path.split('/').last];
  final candidates = words.isEmpty
      ? consoleCommands.keys.where((key) => !key.contains(' ')).toList()
      : {...(last.contains('/') || !names().any((name) => name.startsWith(last)) ? fullPaths() : names())}.toList();
  final matches = candidates.where((candidate) => candidate.startsWith(last)).toList()..sort();
  if (matches.isEmpty) return (line: line, options: const []);

  var shared = matches.first;
  for (final match in matches) {
    while (!match.startsWith(shared)) {
      shared = shared.substring(0, shared.length - 1);
    }
  }
  final done = matches.length == 1 && !shared.endsWith('/');
  final next = [...words, shared].join(' ') + (done ? ' ' : '');
  return (line: next, options: matches.length > 1 && shared == last ? matches : const []);
}
