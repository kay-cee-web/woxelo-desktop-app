import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:woxelo_desktop/app.dart';
import 'package:woxelo_desktop/core/network/api_exception.dart';
import 'package:woxelo_desktop/core/storage/session_store.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/features/auth/auth_controller.dart';
import 'package:woxelo_desktop/features/auth/data/app_user.dart';

/// A login was saved on this device.
class _SavedSession extends SessionStore {
  @override
  String? get token => 'saved-token';
}

/// The server can't be reached for the launch check.
class _Offline extends AuthController {
  @override
  Future<AppUser?> build() async => throw const ApiException('Network unreachable');
}

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  testWidgets('offline at launch with a saved login: retry on the splash, not the login screen', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        sessionStoreProvider.overrideWithValue(_SavedSession()),
        authControllerProvider.overrideWith(_Offline.new),
      ],
      child: const WoxeloApp(),
    ));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.text("Can't reach Woxelo right now."), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Welcome back'), findsNothing, reason: 'the saved login is kept');
  });
}
