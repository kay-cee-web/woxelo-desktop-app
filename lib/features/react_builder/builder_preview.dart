import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:webview_windows/webview_windows.dart';

import '../../core/i18n/i18n.dart';
import '../../core/navigation/app_links.dart';
import '../../core/theme/app_colors.dart';
import '../projects/widgets/react_project_card.dart' show SpinIcon, Tw, TwButton, twText;

/// The page a builder's preview should show: the backend's latest build
/// (`site.preview_url`) at one route. [revision] changes force a fresh load
/// even when the address is reused (reactSitePreviewSrc's `?v=`).
@immutable
class PreviewRequest {
  const PreviewRequest({required this.url, this.revision = '', this.reloadToken = 0, this.phone = false});

  final String url;
  final String revision;

  /// Bumped by the header's reload button.
  final int reloadToken;

  /// Shown inside a phone, which has no desktop scrollbar.
  final bool phone;

  /// reactSitePreviewSrc: `<url><route>?v=<version>`.
  static String src(String url, String route, String version) =>
      '${url.replaceFirst(RegExp(r'/$'), '')}$route?v=${Uri.encodeComponent(version)}';

  @override
  bool operator ==(Object other) =>
      other is PreviewRequest && other.url == url && other.revision == revision && other.reloadToken == reloadToken;

  @override
  int get hashCode => Object.hash(url, revision, reloadToken);
}

/// Hides the desktop scrollbar the web clips off a phone's edge (PREVIEW_SCROLLBAR_CLIP):
/// it would narrow the page, and phones have none. Scrolling still works.
const hideScrollbarsScript = r'''
document.addEventListener('DOMContentLoaded', function () {
  var style = document.createElement('style');
  style.textContent = '::-webkit-scrollbar{display:none}';
  (document.head || document.documentElement).appendChild(style);
});
''';

typedef PreviewSurfaceBuilder = Widget Function(BuildContext context, PreviewRequest request);

/// What draws a live page. On Windows an embedded Edge WebView2; elsewhere
/// (and where the runtime is missing) a card that opens it in the browser.
/// Tests override this with a plain widget.
final previewSurfaceProvider = Provider<PreviewSurfaceBuilder>((ref) {
  if (Platform.isWindows) return (context, request) => WebPreview(request: request);
  return (context, request) => ExternalPreview(url: request.url);
});

/// The preview drawn by WebView2, kept as one controller for its lifetime.
class WebPreview extends StatefulWidget {
  const WebPreview({super.key, required this.request});

  final PreviewRequest request;

  @override
  State<WebPreview> createState() => _WebPreviewState();
}

class _WebPreviewState extends State<WebPreview> {
  final _controller = WebviewController();
  final _subs = <StreamSubscription<Object?>>[];
  bool _ready = false;
  bool _loading = true;
  String? _problem;

  @override
  void initState() {
    super.initState();
    unawaited(_init());
  }

  Future<void> _init() async {
    try {
      final version = await WebviewController.getWebViewVersion();
      if (version == null) {
        if (mounted) setState(() => _problem = 'runtime');
        return;
      }
      await _controller.initialize();
      // Links that open a new window go to the browser instead of a stray popup.
      await _controller.setPopupWindowPolicy(WebviewPopupWindowPolicy.deny);
      await _controller.setBackgroundColor(Colors.white);
      if (widget.request.phone) await _controller.addScriptToExecuteOnDocumentCreated(hideScrollbarsScript);
      _subs.add(_controller.loadingState.listen((s) {
        if (mounted) setState(() => _loading = s == LoadingState.loading);
      }));
      if (!mounted) return;
      setState(() => _ready = true);
      await _controller.loadUrl(widget.request.url);
    } catch (e) {
      if (mounted) setState(() => _problem = '$e');
    }
  }

  @override
  void didUpdateWidget(WebPreview old) {
    super.didUpdateWidget(old);
    if (!_ready) return;
    if (old.request.url != widget.request.url || old.request.revision != widget.request.revision) {
      unawaited(_controller.loadUrl(widget.request.url));
    } else if (old.request.reloadToken != widget.request.reloadToken) {
      unawaited(_controller.reload());
    }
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
        url: widget.request.url,
        message: _problem == 'runtime'
            ? 'The preview needs the Microsoft Edge WebView2 Runtime, which isn’t installed on this computer.'.tr
            : 'The preview could not start here.'.tr,
      );
    }
    if (!_ready) return const _PreviewSpinner();
    return Stack(
      fit: StackFit.expand,
      children: [
        Webview(_controller),
        if (_loading) const IgnorePointer(child: _PreviewSpinner(translucent: true)),
      ],
    );
  }
}

class _PreviewSpinner extends StatelessWidget {
  const _PreviewSpinner({this.translucent = false});

  final bool translucent;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: translucent ? const Color(0x00000000) : (context.isDark ? AppColors.darkPage : Tw.white),
    child: Align(
      alignment: translucent ? Alignment.topCenter : Alignment.center,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const SpinIcon(size: 14, color: Tw.gray400),
          const SizedBox(width: 8),
          Text('Loading preview…'.tr, style: twText(13, color: Tw.gray400)),
        ]),
      ),
    ),
  );
}

/// The preview where it can't be embedded: a card with the address.
class ExternalPreview extends StatelessWidget {
  const ExternalPreview({super.key, required this.url, this.message});

  final String url;
  final String? message;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return ColoredBox(
      color: dark ? AppColors.darkPage : const Color(0xFFF0F2F5),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(LucideIcons.monitorSmartphone, size: 32, color: dark ? Tw.gray400 : Tw.gray500),
              const SizedBox(height: 12),
              Text(
                message ?? 'The preview opens in your browser.'.tr,
                textAlign: TextAlign.center,
                style: twText(14, color: dark ? Tw.gray300 : Tw.gray600),
              ),
              const SizedBox(height: 16),
              TwButton(
                onTap: () => AppLinks.openExternal(url),
                color: Tw.primary600,
                hoverColor: Tw.primary700,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(LucideIcons.externalLink, size: 16, color: Tw.white),
                  const SizedBox(width: 8),
                  Text('Open preview'.tr, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// viewportPresets.js: Desktop fills the space; the others are capped.
class ViewportPreset {
  const ViewportPreset(this.id, this.label, this.icon, this.width, this.description);

  final String id;
  final String label;
  final IconData icon;
  final double? width;
  final String description;
}

const viewportPresets = [
  ViewportPreset('desktop', /*tr*/ 'Desktop', LucideIcons.monitor, null, /*tr*/ 'Full width'),
  ViewportPreset('tablet', /*tr*/ 'Tablet', LucideIcons.tablet, 768, '768px'),
  ViewportPreset('mobile', /*tr*/ 'Mobile', LucideIcons.smartphone, 375, '375px'),
];

/// PhonePreviewFrame.jsx's DEVICES: real logical sizes.
class PhoneDevice {
  const PhoneDevice(this.id, this.label, this.width, this.height);

  final String id;
  final String label;
  final double width;
  final double height;
}

const phoneDevices = [
  PhoneDevice('iphone-se', 'iPhone SE', 350, 667),
  PhoneDevice('iphone-14-pro', 'iPhone 14 Pro', 393, 852),
  PhoneDevice('iphone-14-pm', 'iPhone 14 Pro Max', 430, 932),
  PhoneDevice('pixel-9', 'Pixel 9', 412, 915),
  PhoneDevice('galaxy-s23', 'Samsung Galaxy S23', 360, 780),
];

PhoneDevice phoneDeviceFor(String id) => phoneDevices.where((d) => d.id == id).firstOrNull ?? phoneDevices.first;

/// viewportWrapperStyle: the page centred at the preset's width.
///
/// The same widgets at every size: a different tree would recreate the WebView
/// inside, and with it lose the page's scroll and any unsaved edits.
class ViewportFrame extends StatelessWidget {
  const ViewportFrame({super.key, required this.preset, required this.child});

  final String preset;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final width = viewportPresets.where((p) => p.id == preset).firstOrNull?.width;
    final side = width == null
        ? BorderSide.none
        : BorderSide(color: context.isDark ? AppColors.darkBorder : Tw.gray200);
    return Center(
      child: Container(
        constraints: BoxConstraints(maxWidth: width ?? double.infinity),
        // Drawn over the page, so the page gets the full width it is named for.
        foregroundDecoration: BoxDecoration(border: Border.symmetric(vertical: side)),
        child: child,
      ),
    );
  }
}

/// PhonePreviewFrame.jsx: a bezel at the device's real size, scaled down to
/// fit [heightFactor] of the pane. The page inside is laid out at the phone's
/// logical width, so it shows its mobile layout.
class PhoneFrame extends StatelessWidget {
  const PhoneFrame({super.key, required this.device, required this.child, this.heightFactor = .95});

  final PhoneDevice device;
  final Widget child;
  final double heightFactor;

  static const _bezel = 12.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final outerW = device.width + _bezel * 2;
      final outerH = device.height + _bezel * 2;
      final availH = box.maxHeight.isFinite ? box.maxHeight * heightFactor : outerH;
      final availW = box.maxWidth.isFinite ? box.maxWidth - 32 : outerW;
      final scale = [1.0, availH / outerH, availW / outerW].reduce((a, b) => a < b ? a : b).clamp(.2, 1.0);
      return Center(
        child: SizedBox(
          width: outerW * scale,
          height: outerH * scale,
          child: FittedBox(
            child: Container(
              width: outerW,
              height: outerH,
              padding: const EdgeInsets.all(_bezel),
              decoration: BoxDecoration(
                color: const Color(0xFF111827),
                borderRadius: BorderRadius.circular(48),
                boxShadow: Tw.shadowXl,
              ),
              child: ClipRRect(borderRadius: BorderRadius.circular(36), child: child),
            ),
          ),
        ),
      );
    });
  }
}
