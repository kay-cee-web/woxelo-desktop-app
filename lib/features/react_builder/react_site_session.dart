import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/network/api_exception.dart';
import '../../core/i18n/i18n.dart';
import 'react_builder_api.dart';

/// useReactSite.js: one React site, app or funnel in the builder. Loads it,
/// polls while the backend works on it, and sends chat messages.
///
/// Two kinds of backend work look the same in `status`:
///   • the AI changing the project (a chat message, or the first generation),
///     which locks the chat — [aiBusy]
///   • the quiet build a few seconds after a file save, which only refreshes
///     the preview link and what Publish puts live
/// [busy] is either one.
class ReactSiteSession extends ChangeNotifier {
  ReactSiteSession({
    required this.api,
    required this.slug,
    this.pollInterval = const Duration(seconds: 3),
    ReactSite? handoffSite,
    List<ReactChat> handoffChats = const [],
  }) : _site = handoffSite,
       _chats = [...handoffChats],
       _loading = handoffSite == null,
       _handoff = handoffSite != null;

  final ReactBuilderApi api;
  final String slug;
  final Duration pollInterval;
  final bool _handoff;

  ReactSite? _site;
  List<ReactChat> _chats;
  bool _loading;
  bool _notFound = false;
  String _loadError = '';
  bool _aiRun = false;
  bool _buildDue = false;
  bool _disposed = false;
  Timer? _poll;
  Timer? _buildTimer;
  String _lastBuildError = '';

  /// Called once per distinct failed build (it arrives through polling).
  void Function(String message)? onBuildFailed;

  ReactSite? get site => _site;

  /// Oldest first, the order the thread is read in.
  List<ReactChat> get chats => List.unmodifiable(_chats);
  bool get loading => _loading;
  bool get notFound => _notFound;
  String get loadError => _loadError;

  bool get busy => _site?.isBusy ?? false;

  /// The AI's run: it starts queued or generating and keeps the flag through
  /// its own build. A project's first build counts too.
  bool get aiBusy => busy && (_aiRun || (_site?.previewUrl.isEmpty ?? true));

  /// A build is running or about to: Publish waits for it.
  bool get building => busy || _buildDue;

  /// First load. A handed-over project stays on screen if this fails.
  Future<void> load() async {
    try {
      final next = await api.get(slug);
      if (_disposed) return;
      // The backend may not have stored the opening message yet.
      if (next.chats.isNotEmpty || !_handoff) _chats = next.chats.reversed.toList();
      _setSite(next.site);
      if (next.site == null && !_handoff) _notFound = true;
    } on ApiException catch (e) {
      if (_disposed || _handoff) return;
      if (e.statusCode == 404) {
        _notFound = true;
      } else {
        _loadError = e.message.isEmpty ? 'Could not load this project.'.tr : e.message;
      }
    } finally {
      if (!_disposed) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  /// Reads the project and its thread again.
  Future<ReactSite?> refresh() async {
    final next = await api.get(slug);
    if (_disposed) return next.site;
    _chats = next.chats.reversed.toList();
    _setSite(next.site);
    return next.site;
  }

  /// Takes a record a request answered with (a save, restore or publish).
  void setSite(ReactSite? next) {
    if (next == null || _disposed) return;
    _setSite(next);
  }

  /// applySite: a reply's record, or a refresh when it had none; a save's
  /// `build_in` schedules a look once its build should have started.
  void applyReply(ReactSite? next, [ReactReply? reply]) {
    if (next != null) {
      setSite(next);
    } else {
      unawaited(refresh().catchError((_) => null));
    }
    if (reply != null && reply.hasBuildIn) expectBuild(reply.buildIn);
  }

  void _setSite(ReactSite? next) {
    _site = next;
    final isBusy = next?.isBusy ?? false;
    if (_aiRun && !isBusy) _aiRun = false;
    if (!_aiRun && isBusy && (next!.status == 'queued' || next.status == 'generating')) _aiRun = true;

    final failure = next?.status == 'failed' ? next!.buildError : '';
    if (failure.isNotEmpty && failure != _lastBuildError) {
      _lastBuildError = failure;
      onBuildFailed?.call('Build failed (status "failed"): {error}'.trf({'error': failure}));
    } else if (failure.isEmpty) {
      _lastBuildError = '';
    }

    _syncPolling();
    notifyListeners();
  }

  /// A dropped poll is not a failed build: it tries again on the next tick.
  void _syncPolling() {
    if (busy) {
      _poll ??= Timer.periodic(pollInterval, (_) => unawaited(refresh().catchError((_) => null)));
    } else {
      _poll?.cancel();
      _poll = null;
    }
  }

  /// A save answers "ready" and its build starts [seconds] later; look again then.
  void expectBuild([num? seconds]) {
    _buildTimer?.cancel();
    _buildDue = true;
    notifyListeners();
    final wait = Duration(milliseconds: (((seconds ?? 8) + 2) * 1000).round());
    _buildTimer = Timer(wait, () async {
      try {
        await refresh();
      } catch (_) {
        // The next poll or save catches up.
      } finally {
        if (!_disposed) {
          _buildDue = false;
          notifyListeners();
        }
      }
    });
  }

  /// Sends a message. The backend refuses with a 409 while any build runs
  /// ("I'm still working on the last change…"), handing back the record it is
  /// working on, so polling shows it finish.
  Future<({bool ok, String message})> sendMessage(String message, {String? model, Map<String, dynamic> context = const {}}) async {
    final pending = ReactChat(id: 'pending-${DateTime.now().microsecondsSinceEpoch}', role: 'user', message: message);
    _chats = [..._chats, pending];
    notifyListeners();
    try {
      final next = await api.chat(slug, message, model: model, context: context);
      if (next != null) setSite(next);
      return (ok: true, message: '');
    } on ApiException catch (e) {
      if (_disposed) return (ok: false, message: e.message);
      _chats = _chats.where((c) => c.id != pending.id).toList();
      if (e.statusCode == 409) {
        final working = api.recordFrom(e.body);
        if (working != null) _setSite(working);
      }
      notifyListeners();
      return (ok: false, message: e.message.isEmpty ? 'Your message could not be sent. Please try again.'.tr : e.message);
    }
  }

  Future<({bool ok, String message})> rebuild() async {
    try {
      final next = await api.rebuild(slug);
      if (next != null) setSite(next);
      return (ok: true, message: '');
    } on ApiException catch (e) {
      return (ok: false, message: e.message);
    }
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _poll?.cancel();
    _buildTimer?.cancel();
    super.dispose();
  }
}
