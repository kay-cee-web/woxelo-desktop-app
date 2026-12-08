import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_windows/webview_windows.dart';

import 'app.dart';
import 'core/i18n/i18n.dart';
import 'core/network/api_client.dart';
import 'core/theme/theme_controller.dart';
import 'features/auth/auth_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // By default WebView2 keeps its files next to the app, where an installed
  // app may not write and an update would meet them.
  final local = Platform.environment['LOCALAPPDATA'];
  if (Platform.isWindows && local != null) {
    try {
      await WebviewController.initializeEnvironment(userDataPath: '$local/Woxelo/WebView2'.replaceAll('/', Platform.pathSeparator));
    } catch (e) {
      debugPrint('[webview] $e'); // Not installed: previews say so themselves.
    }
  }

  // Geist is fetched once and cached; if the machine is offline on first run
  // the platform sans-serif stands in rather than the app failing to start.
  GoogleFonts.config.allowRuntimeFetching = true;

  // Window title, opening size and minimum size (960x640) are set by each
  // platform's runner: windows/runner, macos/Runner, linux/runner.

  final prefs = await SharedPreferences.getInstance();
  await Translations.load(prefs.getString(LanguageController.key) ?? 'en');

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        // A token the API rejects mid-session signs the person out.
        unauthorizedHandlerProvider.overrideWith(
          (ref) => () => ref.read(authControllerProvider.notifier).sessionExpired(),
        ),
      ],
      child: const WoxeloApp(),
    ),
  );
}
