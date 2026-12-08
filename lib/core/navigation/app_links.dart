import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../features/shell/nav_registry.dart';
import '../config/app_config.dart';

/// Opens a web-app path (as the Weviy code writes them, e.g. `/livechat` or
/// `/react-site-builder/acme`) inside the desktop app when it has that screen,
/// and in the browser otherwise. One call site per link means a screen moves
/// in-app the moment its route is registered, with no link hunting.
abstract final class AppLinks {
  /// Paths with a native screen. Extended as screens are ported.
  static Iterable<String> get nativePaths => nativeScreens.keys;

  static bool isNative(String path) {
    final bare = Uri.parse(path).path;
    return nativePaths.contains(bare) ||
        pendingScreens.containsKey(bare) ||
        nativeSubScreenTitle(bare) != null ||
        isStandalone(bare);
  }

  static Future<void> open(BuildContext context, String path) async {
    final uri = Uri.parse(path);
    if (isStandalone(uri.path)) {
      // Keeps the query (?project=) and the way back.
      context.push(path);
      return;
    }
    if (isNative(uri.path)) {
      // With its query: /templates?type=react_app opens on that product.
      context.go(path);
      return;
    }
    await openWeb(path);
  }

  static Future<bool> openWeb(String path) =>
      launchUrl(Uri.parse('${AppConfig.webAppUrl}$path'), mode: LaunchMode.externalApplication);

  static Future<bool> openExternal(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
}
