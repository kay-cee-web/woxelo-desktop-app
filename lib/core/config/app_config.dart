/// Build-time configuration.
///
/// Every value can be overridden without touching code, e.g. to point a build
/// at a staging backend:
///
///   flutter run -d windows --dart-define=API_BASE_URL=https://staging.example.com/api/woxelo-userend
abstract final class AppConfig {
  /// The Laravel API the web app talks to (`NEXT_PUBLIC_API_BASE_URL`).
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://api.woxelo.com/api/woxelo-userend',
  );

  /// The hosted web dashboard. Screens that have not been rebuilt natively yet
  /// offer to open their web equivalent here.
  static const webAppUrl = String.fromEnvironment(
    'WEB_APP_URL',
    defaultValue: 'https://app.woxelo.com',
  );

  static const appName = 'Woxelo';

  /// The page a signed-in session opens on. Development aid for checking one
  /// screen: `--dart-define=INITIAL_LOCATION=/react-projects`.
  static const initialLocation = String.fromEnvironment('INITIAL_LOCATION', defaultValue: '/');
}
