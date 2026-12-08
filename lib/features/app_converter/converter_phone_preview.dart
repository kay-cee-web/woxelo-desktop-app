import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:webview_windows/webview_windows.dart';

import '../../core/i18n/i18n.dart';
import '../projects/widgets/react_project_card.dart' show SpinIcon, Tw, twText;
import '../react_builder/builder_preview.dart';
import 'app_converter_api.dart';

/// ConverterPhonePreview.jsx: the real website inside a phone, with the app's
/// status bar and home indicator drawn around it.
///
/// `preview_url` serves the site through backend's shell script, which draws
/// the tab bar, top bar, splash and offline screens. It talks by postMessage:
///   to the page:   wx-config { config, platform }, wx-back, wx-splash, wx-offline { on }
///   from the page: wx-ready (send the config now), wx-page { url }
/// On the web the page sits in an iframe. Here it is the whole of an embedded
/// WebView2, so a small script bridges the page's own `message` events and
/// WebView2's host channel (see [ConverterWebPreview]).

/// DEVICES.
class ConverterDevice {
  const ConverterDevice(this.label, this.width, this.height, this.kind, this.platform);

  final String label;
  final double width;
  final double height;

  /// 'iphone', 'se' or 'android'.
  final String kind;

  /// 'ios' or 'android', sent with the config.
  final String platform;
}

const converterDevices = <String, ConverterDevice>{
  'iphone': ConverterDevice('iPhone 15', 393, 852, 'iphone', 'ios'),
  'se': ConverterDevice('iPhone SE', 375, 667, 'se', 'ios'),
  'pixel': ConverterDevice('Pixel 8', 412, 915, 'android', 'android'),
};

/// FRAME.
class _Frame {
  const _Frame(this.padding, this.radius, this.screenRadius, this.bar, this.home);

  final EdgeInsets padding;
  final double radius;
  final double screenRadius;
  final double bar;
  final double home;
}

const _frames = {
  'iphone': _Frame(EdgeInsets.all(12), 54, 42, 54, 26),
  'se': _Frame(EdgeInsets.symmetric(vertical: 60, horizontal: 14), 46, 4, 20, 0),
  'android': _Frame(EdgeInsets.all(10), 40, 30, 32, 18),
};

/// A CSS hex colour (`#abc` or `#aabbcc`), or null.
Color? hexColor(Object? value) {
  final raw = '${value ?? ''}'.trim().replaceFirst('#', '');
  final full = raw.length == 3 ? raw.split('').map((c) => '$c$c').join() : raw;
  if (full.length != 6) return null;
  final parsed = int.tryParse(full, radix: 16);
  return parsed == null ? null : Color(0xFF000000 | parsed);
}

/// isDark: a colour dark enough for white text.
bool isDarkHex(Object? hex) {
  final color = hexColor(hex ?? '#ffffff');
  if (color == null) return false;
  final r = (color.r * 255).round(), g = (color.g * 255).round(), b = (color.b * 255).round();
  return 0.299 * r + 0.587 * g + 0.114 * b < 150;
}

/// The host's side of the page's postMessage channel.
class ConverterPreviewLink {
  void Function(Json message)? _sink;

  /// Set by the preview: messages the page sends.
  void Function(Json message)? onMessage;

  /// Set by the preview: the page finished loading (the iframe's `onLoad`).
  VoidCallback? onLoaded;

  /// A surface that can talk to the page attaches its sender here.
  void attach(void Function(Json message) sink) => _sink = sink;
  void detach() => _sink = null;

  void post(Json message) => _sink?.call(message);
  void receive(Json message) => onMessage?.call(message);
  void loaded() => onLoaded?.call();
}

/// What a converter preview surface gets: the address, a key that changes to
/// load it again from scratch, and the message channel.
@immutable
class ConverterSurfaceRequest {
  const ConverterSurfaceRequest({required this.url, required this.frameKey, required this.link});

  final String url;
  final int frameKey;
  final ConverterPreviewLink link;
}

/// What draws the converter's page. [messaging] says whether it passes the
/// page's messages: without it there is no loading cover (nothing would lift
/// it) and the config is not pushed to the page.
class ConverterSurface {
  const ConverterSurface(this.build, {this.messaging = false});

  final Widget Function(BuildContext context, ConverterSurfaceRequest request) build;
  final bool messaging;
}

/// On Windows an embedded WebView2 with the message bridge; elsewhere (and
/// under `flutter test`) the builders' shared [previewSurfaceProvider], which
/// tests override.
final converterPreviewSurfaceProvider = Provider<ConverterSurface>((ref) {
  if (Platform.isWindows && !Platform.environment.containsKey('FLUTTER_TEST')) {
    return ConverterSurface(
      (context, request) => ConverterWebPreview(key: ValueKey(request.frameKey), request: request),
      messaging: true,
    );
  }
  final base = ref.watch(previewSurfaceProvider);
  return ConverterSurface((context, request) => KeyedSubtree(
    key: ValueKey(request.frameKey),
    child: base(context, PreviewRequest(url: request.url, reloadToken: request.frameKey)),
  ));
});

/// Stands in for the web's iframe host. The shell only speaks when it has a
/// parent (`if (window.parent !== window) parent.postMessage(…)`), and at the
/// top level of WebView2 it has none, so this gives it one that forwards to
/// the app. `window.parent` is replaceable by design; `window.top` is not.
const _bridgeScript = r'''
(function () {
  if (window.__wxBridge || window.top !== window) return;
  window.__wxBridge = true;
  var host = window.chrome && window.chrome.webview;
  if (!host) return;
  window.parent = {
    postMessage: function (data) {
      if (data && typeof data === 'object' && (data.type === 'wx-ready' || data.type === 'wx-page')) host.postMessage(data);
    }
  };
  host.addEventListener('message', function (event) {
    window.postMessage(event.data, '*');
  });
})();
''';

/// The page in WebView2, with [_bridgeScript] on every document.
class ConverterWebPreview extends StatefulWidget {
  const ConverterWebPreview({super.key, required this.request});

  final ConverterSurfaceRequest request;

  @override
  State<ConverterWebPreview> createState() => _ConverterWebPreviewState();
}

class _ConverterWebPreviewState extends State<ConverterWebPreview> {
  final _controller = WebviewController();
  final _subs = <StreamSubscription<Object?>>[];
  bool _ready = false;
  String? _problem;

  @override
  void initState() {
    super.initState();
    unawaited(_init());
  }

  Future<void> _init() async {
    final link = widget.request.link;
    try {
      final version = await WebviewController.getWebViewVersion();
      if (version == null) {
        if (mounted) setState(() => _problem = 'runtime');
        link.loaded();
        return;
      }
      await _controller.initialize();
      await _controller.setPopupWindowPolicy(WebviewPopupWindowPolicy.deny);
      await _controller.setBackgroundColor(Colors.white);
      await _controller.addScriptToExecuteOnDocumentCreated(_bridgeScript);
      await _controller.addScriptToExecuteOnDocumentCreated(hideScrollbarsScript);
      _subs.add(_controller.webMessage.listen((message) {
        if (message is Map) link.receive(asJson(message));
      }, onError: (_) {}));
      _subs.add(_controller.loadingState.listen((state) {
        // The iframe's onLoad, then a beat for the shell to draw.
        if (state == LoadingState.navigationCompleted) {
          Future.delayed(const Duration(milliseconds: 400), link.loaded);
        }
      }));
      // A reload may have replaced this one, and the link is the new one's.
      if (!mounted) return;
      link.attach((message) => unawaited(_controller.postWebMessage(jsonEncode(message))));
      setState(() => _ready = true);
      await _controller.loadUrl(widget.request.url);
    } catch (e) {
      if (mounted) setState(() => _problem = '$e');
      link.loaded();
    }
  }

  @override
  void dispose() {
    widget.request.link.detach();
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    unawaited(_controller.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_problem != null) {
      return ExternalPreview(
        url: widget.request.url,
        message: _problem == 'runtime'
            ? 'The preview needs the Microsoft Edge WebView2 Runtime, which isn’t installed on this computer.'.tr
            : 'The preview could not start here.'.tr,
      );
    }
    if (!_ready) return const ColoredBox(color: Tw.white);
    return Webview(_controller);
  }
}

/// The preview's controls the header and settings use (the web's ref).
class ConverterPreviewController {
  ConverterPhonePreviewState? _state;

  void back() => _state?._post({'type': 'wx-back'});
  void splash() => _state?._post({'type': 'wx-splash'});
  void offline(bool on) => _state?._post({'type': 'wx-offline', 'on': on});

  /// Reloads, on [url] when given (see [reloadAddress]).
  void reload([String? url]) => _state?._reload(url);
}

/// The reload address: [page]'s path on the preview address, keeping its
/// signed `__wx` pass, as backend's page does. An address without a pass
/// falls back to asking for the page by `u`.
String reloadAddress(String previewUrl, String? page) {
  final address = Uri.tryParse(previewUrl);
  if (address == null) return previewUrl;
  if (page == null || page.isEmpty) return previewUrl;
  final target = Uri.tryParse(page);
  if (target == null) return previewUrl;
  final pass = address.queryParameters['__wx'];
  if (pass != null) {
    final query = <String, List<String>>{
      for (final entry in target.queryParametersAll.entries)
        if (!entry.key.startsWith('__wx')) entry.key: entry.value,
      '__wx': [pass],
    };
    return address.replace(path: target.path, queryParameters: query).toString();
  }
  return address.replace(queryParameters: {...address.queryParametersAll, 'u': [page]}).toString();
}

class ConverterPhonePreview extends ConsumerStatefulWidget {
  const ConverterPhonePreview({
    super.key,
    required this.previewUrl,
    required this.config,
    required this.device,
    required this.controller,
    this.onPage,
  });

  final String previewUrl;

  /// The app's settings, sent to the page on every change.
  final Json? config;

  /// A key of [converterDevices].
  final String device;
  final ConverterPreviewController controller;

  /// As the page navigates.
  final ValueChanged<String>? onPage;

  @override
  ConsumerState<ConverterPhonePreview> createState() => ConverterPhonePreviewState();
}

class ConverterPhonePreviewState extends ConsumerState<ConverterPhonePreview> {
  final _link = ConverterPreviewLink();
  late String _src = widget.previewUrl;
  int _frameKey = 0;
  bool _loading = true;

  /// The page found its host and asked for the config (wx-ready).
  bool shellReady = false;
  String _clock = _clockNow();
  Timer? _clockTimer;
  Timer? _loadingTimer;

  static String _clockNow() => DateFormat('h:mm').format(DateTime.now());

  ConverterDevice get _spec => converterDevices[widget.device] ?? converterDevices['iphone']!;

  @override
  void initState() {
    super.initState();
    widget.controller._state = this;
    _link
      ..onMessage = _onMessage
      ..onLoaded = () {
        if (mounted) setState(() => _loading = false);
      };
    _clockTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() => _clock = _clockNow());
    });
    _armLoadingTimer();
  }

  @override
  void didUpdateWidget(ConverterPhonePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      if (oldWidget.controller._state == this) oldWidget.controller._state = null;
      widget.controller._state = this;
    }
    if (!identical(oldWidget.config, widget.config) || oldWidget.device != widget.device) _sendConfig();
  }

  @override
  void dispose() {
    if (widget.controller._state == this) widget.controller._state = null;
    _clockTimer?.cancel();
    _loadingTimer?.cancel();
    _link
      ..onMessage = null
      ..onLoaded = null;
    super.dispose();
  }

  /// A page that never says it's ready still shows, after a while.
  void _armLoadingTimer() {
    _loadingTimer?.cancel();
    _loadingTimer = Timer(const Duration(seconds: 12), () {
      if (mounted) setState(() => _loading = false);
    });
  }

  void _post(Json message) => _link.post(message);

  void _sendConfig() {
    final config = widget.config;
    if (config != null) _post({'type': 'wx-config', 'config': config, 'platform': _spec.platform});
  }

  void _onMessage(Json message) {
    if (!mounted) return;
    final type = message['type'];
    if (type == 'wx-ready') {
      shellReady = true;
      setState(() => _loading = false);
      _sendConfig();
    }
    final url = message['url'];
    if (type == 'wx-page' && url is String && url.isNotEmpty) widget.onPage?.call(url);
  }

  void _reload(String? url) {
    // The same address twice wouldn't reload, so the surface is remounted instead.
    setState(() {
      _loading = true;
      _src = reloadAddress(widget.previewUrl, url);
      _frameKey++;
    });
    _armLoadingTimer();
  }

  @override
  Widget build(BuildContext context) {
    final surface = ref.watch(converterPreviewSurfaceProvider);
    final spec = _spec;
    final frame = _frames[spec.kind]!;
    final config = widget.config ?? const {};
    final header = asJson(config['header']);
    final theme = asJson(config['theme']);
    final tabs = asJson(config['tabs']);
    final barBackground = hexColor(header['enabled'] == true ? header['background'] : theme['status_bar_color']);
    final barText = theme['status_bar'] == 'light' ? Tw.white : const Color(0xFF0B0D12);
    final items = tabs['items'] is List ? tabs['items'] as List : const [];
    final tabsShown = tabs['enabled'] == true && items.isNotEmpty && tabs['style'] != 'floating';
    final homeBackground = tabsShown ? (hexColor(tabs['background']) ?? Tw.white) : Tw.white;

    final outerW = spec.width + frame.padding.horizontal;
    final outerH = spec.height + frame.padding.vertical;

    final barStyle = switch (spec.kind) {
      'android' => twText(12.5, weight: FontWeight.w600, color: barText, lineHeight: 16),
      'se' => twText(11.5, weight: FontWeight.w700, color: barText, lineHeight: 16),
      _ => twText(15, weight: FontWeight.w700, color: barText, lineHeight: 20),
    };
    final barPadding = switch (spec.kind) {
      'android' => const EdgeInsets.symmetric(horizontal: 18),
      'se' => const EdgeInsets.symmetric(horizontal: 8),
      _ => const EdgeInsets.only(left: 34, right: 30),
    };

    final statusBar = Container(
      height: frame.bar,
      color: barBackground,
      padding: barPadding,
      child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
        Row(children: [
          Text(_clock, style: barStyle),
          const Spacer(),
          _SystemIcons(color: barText),
        ]),
        if (spec.kind == 'iphone')
          Positioned(
            top: 11,
            child: Container(width: 120, height: 34, decoration: BoxDecoration(color: Tw.black, borderRadius: BorderRadius.circular(20))),
          ),
        if (spec.kind == 'android')
          Positioned(top: 10, child: Container(width: 12, height: 12, decoration: const BoxDecoration(color: Tw.black, shape: BoxShape.circle))),
      ]),
    );

    final page = _src.isEmpty
        ? Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text('No preview yet.'.tr, textAlign: TextAlign.center, style: twText(14, color: Tw.gray500)),
            ),
          )
        : Builder(builder: (context) => surface.build(context, ConverterSurfaceRequest(url: _src, frameKey: _frameKey, link: _link)));

    final screen = ClipRRect(
      borderRadius: BorderRadius.circular(frame.screenRadius),
      child: Container(
        width: spec.width,
        height: spec.height,
        color: Tw.white,
        child: Stack(children: [
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            statusBar,
            Expanded(child: page),
            if (frame.home > 0)
              Container(
                height: frame.home,
                color: homeBackground,
                alignment: Alignment.center,
                child: Opacity(
                  opacity: .85,
                  child: Container(
                    width: spec.kind == 'android' ? 90 : 134,
                    height: spec.kind == 'android' ? 4 : 5,
                    decoration: BoxDecoration(
                      color: tabsShown && isDarkHex(tabs['background']) ? Tw.white : const Color(0xFF0B0D12),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ),
          ]),
          if (_loading && surface.messaging && _src.isNotEmpty)
            const Positioned.fill(
              child: ColoredBox(color: Tw.white, child: Center(child: SpinIcon(size: 28, color: Tw.primary600))),
            ),
        ]),
      ),
    );

    final phone = Container(
      width: outerW,
      height: outerH,
      padding: frame.padding,
      decoration: BoxDecoration(
        color: const Color(0xFF0B0D12),
        borderRadius: BorderRadius.circular(frame.radius),
        border: Border.all(color: const Color(0xFF3B404C), width: 1),
        boxShadow: const [
          BoxShadow(color: Color(0xFF2A2E38), spreadRadius: 2),
          BoxShadow(color: Color(0x470F1A3E), blurRadius: 80, offset: Offset(0, 30)),
        ],
      ),
      child: Stack(clipBehavior: Clip.none, children: [
        screen,
        if (spec.kind == 'se')
          Positioned(
            bottom: -50,
            left: (spec.width - 46) / 2,
            child: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0xFF2A2E38), width: 2)),
            ),
          ),
      ]),
    );

    // The phone keeps its real size and is scaled down to fit the space it has.
    return LayoutBuilder(builder: (context, box) {
      final availH = box.maxHeight.isFinite ? box.maxHeight - 24 : outerH;
      final availW = box.maxWidth.isFinite ? box.maxWidth - 24 : outerW;
      final scale = math.max(.1, math.min(1.0, math.min(availH / outerH, availW / outerW)));
      return Center(
        child: SizedBox(width: outerW * scale, height: outerH * scale, child: FittedBox(child: phone)),
      );
    });
  }
}

/// SystemIcons: signal, wifi and battery.
class _SystemIcons extends StatelessWidget {
  const _SystemIcons({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(LucideIcons.signal, size: 15, color: color),
      const SizedBox(width: 5),
      Icon(LucideIcons.wifi, size: 15, color: color),
      const SizedBox(width: 5),
      Icon(LucideIcons.batteryFull, size: 18, color: color),
    ]),
  );
}
