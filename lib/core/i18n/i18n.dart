import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import '../theme/theme_controller.dart' show sharedPreferencesProvider;

/// Interface translation.
///
/// The web drives Google Translate over the live page (GoogleTranslate.jsx);
/// the desktop ships real translations instead. Every visible English string
/// is its own key: `'Save changes'.tr`, or with values
/// `'Deleted {count} items'.trf({'count': n})`. The language files are
/// `assets/i18n/<code>.json`, mapping English text to the translation, and are
/// filled by `node tool/i18n/extract.mjs` (see tool/i18n/README.md). A string
/// with no entry shows in English.
///
/// Text from the server (project names, template copy, API messages) is not
/// translated: only the app's own words are.

/// One entry in Settings → Appearance → Language (GoogleTranslate.jsx LANGUAGES).
class AppLanguage {
  const AppLanguage(this.code, this.name, this.nativeName, this.flag);

  /// The web's code (`zh-CN`), also the asset file name.
  final String code;
  final String name;
  final String nativeName;
  final String flag;

  Locale get locale {
    final parts = code.split('-');
    return parts.length == 2 ? Locale(parts[0], parts[1]) : Locale(code);
  }

  bool get isRtl => code == 'ar';
}

/// In the order the web lists them.
const appLanguages = [
  AppLanguage('en', 'English', 'English', '🇬🇧'),
  AppLanguage('es', 'Spanish', 'Español', '🇪🇸'),
  AppLanguage('fr', 'French', 'Français', '🇫🇷'),
  AppLanguage('de', 'German', 'Deutsch', '🇩🇪'),
  AppLanguage('it', 'Italian', 'Italiano', '🇮🇹'),
  AppLanguage('pt', 'Portuguese', 'Português', '🇵🇹'),
  AppLanguage('zh-CN', 'Chinese', '中文', '🇨🇳'),
  AppLanguage('ja', 'Japanese', '日本語', '🇯🇵'),
  AppLanguage('ko', 'Korean', '한국어', '🇰🇷'),
  AppLanguage('ar', 'Arabic', 'العربية', '🇸🇦'),
  AppLanguage('ru', 'Russian', 'Русский', '🇷🇺'),
  AppLanguage('hi', 'Hindi', 'हिन्दी', '🇮🇳'),
  AppLanguage('nl', 'Dutch', 'Nederlands', '🇳🇱'),
  AppLanguage('tr', 'Turkish', 'Türkçe', '🇹🇷'),
  AppLanguage('pl', 'Polish', 'Polski', '🇵🇱'),
  AppLanguage('vi', 'Vietnamese', 'Tiếng Việt', '🇻🇳'),
];

/// The languages the app has translations for, so the picker offers them.
/// Add a code here once `assets/i18n/<code>.json` is complete
/// (`node tool/i18n/extract.mjs` shows how complete each one is).
const translatedLanguageCodes = {'en', 'es', 'fr', 'ar'};

List<AppLanguage> get offeredLanguages =>
    [for (final l in appLanguages) if (translatedLanguageCodes.contains(l.code)) l];

AppLanguage languageFor(String? code) =>
    appLanguages.firstWhere((l) => l.code == code, orElse: () => appLanguages.first);

/// The loaded strings of the current language. English has none: keys are English.
class Translations {
  Translations._();

  static Map<String, String> _strings = const {};
  static String _code = 'en';

  static String get code => _code;

  /// Reads `assets/i18n/<code>.json`. A missing or broken file leaves English.
  /// Also points `DateFormat` without a locale at this language, so month
  /// and weekday names follow it (number formats stay `en_US` on purpose:
  /// some are read back from fields).
  static Future<void> load(String code) async {
    await _setIntlLocale(code);
    if (code == 'en') {
      _strings = const {};
      _code = code;
      return;
    }
    try {
      final raw = await rootBundle.loadString('assets/i18n/$code.json');
      final map = (jsonDecode(raw) as Map<String, dynamic>)
          .map((k, v) => MapEntry(k, v is String ? v : '$v'))
        ..removeWhere((_, v) => v.isEmpty);
      _strings = map;
      _code = code;
    } catch (e) {
      debugPrint('[i18n] could not load $code: $e');
      _strings = const {};
      _code = 'en';
      await _setIntlLocale('en');
    }
  }

  static bool _dateDataReady = false;

  static Future<void> _setIntlLocale(String code) async {
    if (!_dateDataReady) {
      await initializeDateFormatting();
      _dateDataReady = true;
    }
    final tag = code.replaceAll('-', '_');
    // Digits stay 0-9 in dates, as everywhere else in the app (Arabic would
    // otherwise switch to ٠-٩ in dates only).
    DateFormat.useNativeDigitsByDefaultFor(tag, false);
    Intl.defaultLocale = DateFormat.localeExists(tag) ? tag : 'en_US';
  }

  /// Test hook: use [strings] as the current language.
  @visibleForTesting
  static void debugSet(String code, Map<String, String> strings) {
    _code = code;
    _strings = strings;
  }

  static String of(String english) => _strings[english] ?? english;
}

extension Translate on String {
  /// This English text in the current language.
  String get tr => Translations.of(this);

  /// [tr] with `{name}` placeholders filled from [values].
  String trf(Map<String, Object?> values) {
    var out = Translations.of(this);
    values.forEach((k, v) => out = out.replaceAll('{$k}', '${v ?? ''}'));
    return out;
  }
}

/// The chosen language, remembered across launches (the web's
/// `preferredLanguage` localStorage key).
class LanguageController extends Notifier<AppLanguage> {
  static const key = 'preferred_language';

  @override
  AppLanguage build() => languageFor(Translations.code);

  Future<void> set(AppLanguage language) async {
    if (language.code == state.code) return;
    await Translations.load(language.code);
    ref.read(sharedPreferencesProvider).setString(key, Translations.code);
    state = languageFor(Translations.code);
    // `.tr` reads a plain map, so nothing depends on it: rebuild every widget
    // once (keeps their state, unlike swapping the tree).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      void rebuild(Element e) {
        e.markNeedsBuild();
        e.visitChildren(rebuild);
      }

      WidgetsBinding.instance.rootElement?.visitChildren(rebuild);
    });
  }
}

final languageProvider = NotifierProvider<LanguageController, AppLanguage>(LanguageController.new);
