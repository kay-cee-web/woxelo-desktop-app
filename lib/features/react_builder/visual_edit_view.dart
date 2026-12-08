import 'dart:async';
import 'dart:convert';
import 'dart:io' show File, Platform;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_windows/webview_windows.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import 'builder_chrome.dart';
import 'react_chat_panel.dart' show builderGalleryPickerProvider;
import 'react_site_session.dart';

/// What the builder tells click-to-edit, and hears from it.
class VisualEditRequest {
  const VisualEditRequest({
    required this.session,
    required this.route,
    required this.device,
    required this.phone,
    required this.isApp,
    required this.model,
    required this.controller,
    required this.onPending,
    required this.onEnded,
    required this.onSend,
  });

  final ReactSiteSession session;
  final String route;

  /// desktop, tablet or mobile; apps use [phone] instead.
  final String device;
  final String phone;
  final bool isApp;
  final String model;
  final VisualEditController controller;

  /// Whether any edit isn't saved yet (or was refused).
  final ValueChanged<bool> onPending;

  /// It turned itself off ("Ask AI" hands the page to the AI).
  final VoidCallback onEnded;

  /// "Ask AI" about the selected element.
  final Future<void> Function(String text, String model) onSend;
}

class VisualEditController {
  Future<({bool ok, String message})> Function()? _flush;

  @visibleForTesting
  set flushForTest(Future<({bool ok, String message})> Function() flush) => _flush = flush;

  /// Saves what's pending. Not ok when the backend refused an edit, which
  /// then stays on screen with Retry and Discard.
  Future<({bool ok, String message})> flush() async => _flush == null ? (ok: true, message: '') : await _flush!();
}

typedef VisualEditBuilder = Widget Function(BuildContext context, VisualEditRequest request);

/// Null where there is no WebView2: Edit then opens the web builder.
final visualEditProvider = Provider<VisualEditBuilder?>(
  (ref) => Platform.isWindows && !Platform.environment.containsKey('FLUTTER_TEST')
      ? (context, request) => VisualEditView(request: request)
      : null,
);

const _host = 'editor.woxelo.local';

/// react-site/live: the web builder's click-to-edit itself, bundled by
/// tool/visual_editor and run in WebView2. It builds the project in the page
/// from its files, so edits show at once; the app reads and saves those files
/// for it. The page never sees the sign-in token, and can only name files of
/// the project that is open.
class VisualEditView extends ConsumerStatefulWidget {
  const VisualEditView({super.key, required this.request});

  final VisualEditRequest request;

  @override
  ConsumerState<VisualEditView> createState() => VisualEditViewState();
}

class VisualEditViewState extends ConsumerState<VisualEditView> {
  final _controller = WebviewController();
  final _subs = <StreamSubscription<Object?>>[];
  final _flushes = <int, Completer<({bool ok, String message})>>{};
  int _nextFlush = 1;
  bool _ready = false;
  bool _pageReady = false;
  bool _pending = false;
  String? _problem;

  /// The project has been built and shown in the page.
  bool drawn = false;

  /// For checks against the real page.
  Future<Object?> runScript(String script) => _controller.executeScript(script);

  ReactSiteSession get _session => widget.request.session;

  @override
  void initState() {
    super.initState();
    widget.request.controller._flush = _flush;
    _session.addListener(_sendState);
    unawaited(_init());
  }

  Future<void> _init() async {
    try {
      if (await WebviewController.getWebViewVersion() == null) {
        throw StateError('The Microsoft Edge WebView2 Runtime isn’t installed on this computer.'.tr);
      }
      final folder = '${File(Platform.resolvedExecutable).parent.path}\\data\\flutter_assets\\assets\\visual_editor';
      await _controller.initialize();
      await _controller.addVirtualHostNameMapping(_host, folder, WebviewHostResourceAccessKind.denyCors);
      await _controller.setPopupWindowPolicy(WebviewPopupWindowPolicy.deny);
      _subs.add(_controller.webMessage.listen(_onMessage));
      if (!mounted) return;
      setState(() => _ready = true);
      await _controller.loadUrl('https://$_host/index.html');
    } catch (e) {
      if (mounted) setState(() => _problem = '$e'.replaceFirst('Bad state: ', ''));
    }
  }

  @override
  void didUpdateWidget(VisualEditView oldWidget) {
    super.didUpdateWidget(oldWidget);
    widget.request.controller._flush = _flush;
    _sendState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sendState(); // The theme.
  }

  @override
  void dispose() {
    _session.removeListener(_sendState);
    if (widget.request.controller._flush == _flush) widget.request.controller._flush = null;
    for (final f in _flushes.values) {
      f.complete((ok: !_pending, message: 'The editor closed before your last edit was saved.'.tr));
    }
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    unawaited(_controller.dispose());
    super.dispose();
  }

  void _post(Map<String, Object?> message) => unawaited(_controller.postWebMessage(jsonEncode(message)));

  void _sendState() {
    if (!_pageReady || !mounted) return;
    final r = widget.request;
    _post({
      'type': 'state',
      'state': {
        'slug': _session.slug,
        'site': _session.site?.raw,
        'busy': _session.busy,
        'aiBusy': _session.aiBusy,
        'route': r.route,
        'device': r.device,
        'phone': r.phone,
        'isApp': r.isApp,
        'model': r.model,
        'dark': context.isDark,
      },
    });
  }

  Future<({bool ok, String message})> _flush() {
    if (!_pageReady) return Future.value((ok: true, message: ''));
    final id = _nextFlush++;
    final done = _flushes[id] = Completer<({bool ok, String message})>();
    _post({'type': 'flush', 'id': id});
    return done.future.timeout(const Duration(seconds: 45), onTimeout: () {
      _flushes.remove(id);
      return (ok: false, message: 'Your last edit is taking too long to save. Please try again.'.tr);
    });
  }

  void _onMessage(Object? message) {
    if (message is! Map || !mounted) return;
    switch (message['type']) {
      case 'ready':
        _pageReady = true;
        _sendState();
      case 'drawn':
        if (!drawn) setState(() => drawn = true);
      case 'status':
        _pending = (message['unsaved'] as num? ?? 0) > 0 || message['saving'] == true || '${message['saveError'] ?? ''}'.isNotEmpty;
        widget.request.onPending(_pending);
      case 'ended':
        widget.request.onEnded();
      case 'flushed':
        _flushes.remove(message['id'])?.complete((ok: message['ok'] == true, message: '${message['message'] ?? ''}'));
      case 'call':
        unawaited(_answer(message));
    }
  }

  Future<void> _answer(Map<dynamic, dynamic> message) async {
    final args = message['args'] is Map ? message['args'] as Map : const {};
    try {
      final data = await _run('${message['method']}', args);
      if (mounted) _post({'type': 'reply', 'id': message['id'], 'ok': true, 'data': data});
    } on ApiException catch (e) {
      if (!mounted) return;
      _post({
        'type': 'reply',
        'id': message['id'],
        'ok': false,
        'status': e.statusCode,
        'message': e.message,
        'body': e.body is Map ? e.body : {'message': e.message},
      });
    } catch (e) {
      if (mounted) _post({'type': 'reply', 'id': message['id'], 'ok': false, 'message': '$e'});
    }
  }

  Future<Object?> _run(String method, Map<dynamic, dynamic> args) async {
    switch (method) {
      case 'files':
        final files = await _session.api.files(_session.slug);
        return [
          for (final f in files) {'path': f.path, 'content': f.content, 'readonly': f.readonly},
        ];
      case 'save':
        final reply = await _session.api.saveFile(_session.slug, '${args['path']}', '${args['content']}');
        _session.applyReply(reply.site, reply);
        return {...reply.data, 'site': reply.site?.raw};
      case 'pickImage':
        return ref.read(builderGalleryPickerProvider)(context);
      case 'send':
        // Edits are saved by now. The AI works on the files next, so this closes.
        unawaited(widget.request.onSend('${args['text']}', '${args['model'] ?? ''}'));
        widget.request.onEnded();
        return {'ok': true};
    }
    throw StateError('Unknown call: $method');
  }

  @override
  Widget build(BuildContext context) {
    if (_problem != null) return BuilderLoader(title: 'Click-to-edit could not start'.tr, subtitle: _problem);
    return Stack(fit: StackFit.expand, children: [
      if (_ready) Webview(_controller),
      if (!drawn)
        IgnorePointer(
          child: BuilderLoader(title: 'Opening the editor'.tr, subtitle: 'Getting your pages ready to click…'.tr),
        ),
    ]);
  }
}
