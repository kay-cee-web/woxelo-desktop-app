import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:webview_windows/webview_windows.dart';

import '../../core/config/app_config.dart';
import '../../core/i18n/i18n.dart';
import '../../core/storage/session_store.dart';
import '../../core/theme/app_colors.dart';
import '../projects/widgets/react_project_card.dart' show Tw, TwButton, twText;
import '../react_builder/builder_preview.dart' show ExternalPreview;

/// The editors the web hosts as static pages in an iframe, signed in by
/// the token in their address:
///
///   website-editor/[slug]/page.jsx → /website-editor/index.html
///   mobile-editor/[slug]/page.jsx  → /mobileapp-builder/index.html
///   email-editor/[slug]/page.jsx   → /email-editor/index.html
///
/// The desktop loads the same pages in WebView2. When the editor tries to
/// leave (`history.back()` with nowhere to go back to, or `top.location = '/'`)
/// the screen closes instead of the editor navigating to the web dashboard.
enum HostedEditor {
  website('/website-editor/index.html', '/website-editor/'),
  mobile('/mobileapp-builder/index.html', '/mobileapp-builder/'),
  email('/email-editor/index.html', '/email-editor/');

  const HostedEditor(this.page, this.prefix);

  final String page;

  /// Any address under this is still the editor.
  final String prefix;
}

/// One hosted page: where it starts, and what counts as leaving it.
@immutable
class HostedPage {
  const HostedPage({required this.url, required this.stayPrefix, required this.onLeave});

  final String url;
  final String stayPrefix;
  final VoidCallback onLeave;
}

/// Whether hosted editors open in the app (WebView2) instead of the browser.
final hostedInAppProvider = Provider<bool>((ref) => Platform.isWindows && !Platform.environment.containsKey('FLUTTER_TEST'));

typedef HostedSurfaceBuilder = Widget Function(BuildContext context, HostedPage page);

/// What draws a hosted editor. Tests override it.
final hostedSurfaceProvider = Provider<HostedSurfaceBuilder>((ref) {
  if (Platform.isWindows) return (context, page) => HostedWebView(page: page);
  return (context, page) => ExternalPreview(url: page.url, message: 'This editor opens in your browser.'.tr);
});

/// The editor's address, as the web page builds it.
String hostedEditorUrl(HostedEditor editor, {required String slug, String? type, required String token}) =>
    '${AppConfig.webAppUrl}${editor.page}?slug=${Uri.encodeComponent(slug)}&type=${type ?? 'null'}'
    '&token=${Uri.encodeComponent(token)}';

class HostedEditorScreen extends ConsumerWidget {
  const HostedEditorScreen({super.key, required this.editor, required this.slug, this.type});

  final HostedEditor editor;
  final String slug;
  final String? type;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final token = ref.watch(sessionStoreProvider).token ?? '';
    void leave() {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/react-projects');
      }
    }

    final page = HostedPage(
      url: hostedEditorUrl(editor, slug: slug, type: type, token: token),
      stayPrefix: '${AppConfig.webAppUrl}${editor.prefix}',
      onLeave: leave,
    );
    return Scaffold(
      backgroundColor: context.isDark ? const Color(0xFF030712) : Tw.white,
      body: editor == HostedEditor.email
          // This one has no way back of its own.
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _EmailBar(onBack: leave),
              Expanded(child: ref.watch(hostedSurfaceProvider)(context, page)),
            ])
          : ref.watch(hostedSurfaceProvider)(context, page),
    );
  }
}

class _EmailBar extends StatelessWidget {
  const _EmailBar({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: dark ? AppColors.darkCard : Tw.white,
        border: Border(bottom: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray200)),
      ),
      child: Row(children: [
        TwButton(
          onTap: onBack,
          hoverColor: dark ? Tw.gray800 : Tw.gray100,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(LucideIcons.arrowLeft, size: 16, color: dark ? Tw.gray300 : Tw.gray700),
            const SizedBox(width: 8),
            Text('Back to campaign'.tr, style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray200 : Tw.gray700)),
          ]),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text('Save as Draft in the editor before you go back.'.tr,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
        ),
      ]),
    );
  }
}

/// WebView2 with the web page's loader over it until the editor has loaded.
class HostedWebView extends StatefulWidget {
  const HostedWebView({super.key, required this.page});

  final HostedPage page;

  @override
  State<HostedWebView> createState() => _HostedWebViewState();
}

/// Turns the editor's own way out into a message this screen hears.
const _leaveScript = '''
(() => {
  const leave = () => window.chrome && window.chrome.webview && window.chrome.webview.postMessage('woxelo:leave');
  const back = history.back.bind(history);
  history.back = () => (history.length <= 1 ? leave() : back());
})();
''';

class _HostedWebViewState extends State<HostedWebView> {
  final _controller = WebviewController();
  final _subs = <StreamSubscription<Object?>>[];
  bool _ready = false;
  bool _loaded = false;
  bool _left = false;
  String? _problem;

  @override
  void initState() {
    super.initState();
    unawaited(_init());
  }

  Future<void> _init() async {
    try {
      if (await WebviewController.getWebViewVersion() == null) {
        if (mounted) setState(() => _problem = 'runtime');
        return;
      }
      await _controller.initialize();
      // Preview and the like open their own window: in this one they would replace
      // the editor, and its unsaved work, with no way back.
      await _controller.setPopupWindowPolicy(WebviewPopupWindowPolicy.allow);
      await _controller.addScriptToExecuteOnDocumentCreated(_leaveScript);
      _subs
        ..add(_controller.loadingState.listen((s) {
          if (s == LoadingState.navigationCompleted && mounted && !_loaded) setState(() => _loaded = true);
        }))
        ..add(_controller.url.listen(_onUrl))
        ..add(_controller.webMessage.listen((m) {
          if ('$m' == 'woxelo:leave') _leave();
        }));
      if (!mounted) return;
      setState(() => _ready = true);
      await _controller.loadUrl(widget.page.url);
    } catch (e) {
      if (mounted) setState(() => _problem = '$e');
    }
  }

  /// Payment and sign-in redirects stay inside; the web dashboard does not.
  void _onUrl(String url) {
    final dashboard = url.startsWith(AppConfig.webAppUrl) && !url.startsWith(widget.page.stayPrefix);
    if (dashboard) _leave();
  }

  void _leave() {
    if (_left || !mounted) return;
    _left = true;
    widget.page.onLeave();
  }

  @override
  void dispose() {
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
        url: widget.page.url,
        message: _problem == 'runtime'
            ? 'This editor needs the Microsoft Edge WebView2 Runtime, which isn’t installed on this computer.'.tr
            : 'This editor could not start here.'.tr,
      );
    }
    return Stack(fit: StackFit.expand, children: [
      if (_ready) Webview(_controller),
      if (!_loaded) const EditorLoader(),
    ]);
  }
}

/// The web page's "Opening editor" loader.
class EditorLoader extends StatelessWidget {
  const EditorLoader({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return ColoredBox(
      color: dark ? const Color(0xFF030712) : Tw.white,
      child: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: dark ? const Color(0xFF2E1065) : Tw.primary50,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(LucideIcons.layoutGrid, size: 28, color: Tw.primary500),
          ),
          const SizedBox(height: 24),
          Text('Opening editor'.tr, style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700)),
          const SizedBox(height: 4),
          Text('Setting up your workspace…'.tr, style: twText(12, color: dark ? Tw.gray600 : Tw.gray400)),
          const SizedBox(height: 24),
          SizedBox(
            width: 160,
            child: LinearProgressIndicator(
              minHeight: 2,
              borderRadius: BorderRadius.circular(999),
              color: Tw.primary500,
              backgroundColor: dark ? Tw.gray800 : Tw.gray100,
            ),
          ),
        ]),
      ),
    );
  }
}
