import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_exception.dart';
import 'app_converter_api.dart';

/// useAppConverter.js: one converted app. Loads it, keeps its settings, saves
/// them a moment after each change, talks to the assistant and watches builds.
///
/// Settings are one `config` object that the preview reads live, so every
/// change goes into local state straight away and is saved shortly after, as
/// backend's reference page does. Toasts show only what the backend said.
class AppConverterSession extends ChangeNotifier {
  AppConverterSession({required this.api, required this.slug});

  final AppConverterApi api;
  final String slug;

  static const saveDelay = Duration(milliseconds: 700);
  static const buildPoll = Duration(seconds: 8);

  Json? _app;
  Json? _config;
  String loadError = '';
  bool loading = true;

  /// 'saving', 'saved' or 'error'.
  String saveState = 'saved';
  bool sending = false;

  /// The error toast (15 s on the web).
  void Function(String message)? onError;

  /// The success toast.
  void Function(String message)? onSuccess;

  Timer? _saveTimer;
  Timer? _pollTimer;
  bool _disposed = false;

  Json? get app => _app;
  Json? get config => _config;

  void notify(String message) {
    if (message.isNotEmpty) onError?.call(message);
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    try {
      final next = await api.get(slug);
      if (_disposed) return;
      if (next == null) {
        loadError = 'The backend returned no app.'.tr;
      } else {
        _app = next;
        _config = cloneJson(next['config']);
      }
    } on ApiException catch (e) {
      loadError = e.message.isEmpty ? 'Could not load this app.'.tr : e.message;
    } catch (_) {
      loadError = 'Could not load this app.'.tr;
    }
    loading = false;
    _syncPoll();
    _changed();
  }

  Future<void> _save() async {
    _saveTimer = null;
    try {
      final saved = await api.saveConfig(slug, _config ?? {});
      if (saved != null && _app != null) _app = {..._app!, 'config': saved};
      saveState = 'saved';
    } on ApiException catch (e) {
      saveState = 'error';
      notify(e.message.isEmpty ? 'Your changes could not be saved.'.tr : e.message);
    }
    _changed();
  }

  /// Replaces the config locally and saves it shortly after.
  void _commit(Json next) {
    if (_disposed) return;
    _config = next;
    saveState = 'saving';
    _saveTimer?.cancel();
    _saveTimer = Timer(saveDelay, () => unawaited(_save()));
    _changed();
  }

  void setConfig(String path, Object? value) => _commit(setPath(_config ?? {}, path, value));

  void updateConfig(void Function(Json next) change) {
    final next = cloneJson(_config);
    change(next);
    _commit(next);
  }

  /// Replaces the app record, as the web's `setApp(current => …)`.
  void setApp(Json Function(Json current) change) {
    if (_app == null) return;
    _app = change(_app!);
    _syncPoll();
    _changed();
  }

  /// Merges what the secrets and builds routes hand back.
  void mergeApp(Json? next) {
    if (next == null || _app == null) return;
    const keys = ['secrets', 'missing', 'deep_links', 'builds', 'analysis', 'version_name', 'version_code'];
    setApp((current) => {
      ...current,
      for (final key in keys)
        if (next.containsKey(key)) key: next[key],
    });
  }

  /// Resolves whether the message went.
  Future<bool> sendChat(String message) async {
    if (_app == null) return false;
    sending = true;
    _app = {
      ..._app!,
      'chats': [...asJsonList(_app!['chats']), {'role': 'user', 'content': message}],
    };
    _changed();
    try {
      final result = await api.chat(slug, message);
      if (_disposed) return true;
      if (result['config'] is Map) _config = cloneJson(result['config']);
      _app = {
        ..._app!,
        'config': result['config'] ?? _app!['config'],
        'chats': [
          ...asJsonList(_app!['chats']),
          {'role': 'assistant', 'content': '${result['reply'] ?? ''}', 'changed': result['changed'] is List ? result['changed'] : const []},
        ],
      };
      return true;
    } on ApiException catch (e) {
      if (_disposed) return false;
      final chats = asJsonList(_app!['chats']);
      _app = {..._app!, 'chats': chats.isEmpty ? chats : chats.sublist(0, chats.length - 1)};
      notify(e.message.isEmpty ? 'Your message could not be sent.'.tr : e.message);
      return false;
    } finally {
      sending = false;
      _changed();
    }
  }

  List<Json> get builds => asJsonList(_app?['builds']);

  bool get buildRunning => builds.any((b) => converterBuildRunning.contains(b['status']));

  /// Builds take 10–20 minutes. While one runs, the list is read every few seconds.
  void _syncPoll() {
    if (_disposed) return;
    if (!buildRunning) {
      _pollTimer?.cancel();
      _pollTimer = null;
      return;
    }
    _pollTimer ??= Timer(buildPoll, () => unawaited(_tick()));
  }

  Future<void> _tick() async {
    try {
      final result = await api.builds(slug);
      if (_disposed) return;
      final before = [
        for (final b in builds)
          if (converterBuildRunning.contains(b['status'])) '${b['id']}',
      ];
      final fresh = asJsonList(result['builds']);
      for (final build in fresh.where((b) => before.contains('${b['id']}'))) {
        final name = build['platform'] == 'ios' ? 'iOS' : 'Android';
        final files = build['files'] is List ? build['files'] as List : const [];
        if (build['status'] == 'finished' && files.isNotEmpty) {
          onSuccess?.call('{platform} app is ready to download.'.trf({'platform': name}));
        }
        if (build['status'] == 'finished' && files.isEmpty) {
          notify('{platform} build finished, but the backend returned no files to download.'.trf({'platform': name}));
        }
        if (build['status'] == 'failed') {
          final error = '${build['error'] ?? ''}';
          notify(error.isNotEmpty
              ? '{platform} build failed: {error}'.trf({'platform': name, 'error': error})
              : '{platform} build failed.'.trf({'platform': name}));
        }
      }
      _app = {
        ..._app!,
        'builds': result['builds'] ?? _app!['builds'],
        'missing': result['missing'] ?? _app!['missing'],
      };
    } catch (e) {
      debugPrint('⚠️ [appConverter] Could not read the builds: $e');
    }
    if (_disposed) return;
    _pollTimer = null;
    _syncPoll();
    _changed();
  }

  /// The app was deleted: a change still waiting has nowhere to go.
  void discard() {
    _saveTimer?.cancel();
    _saveTimer = null;
  }

  @override
  void dispose() {
    _disposed = true;
    _pollTimer?.cancel();
    // A change still waiting to save is sent before the page goes.
    if (_saveTimer != null) {
      _saveTimer!.cancel();
      final config = _config;
      if (config != null) unawaited(api.saveConfig(slug, config).then((_) {}, onError: (_) {}));
    }
    super.dispose();
  }
}
