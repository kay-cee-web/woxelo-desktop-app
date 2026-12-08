import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:woxelo_desktop/core/i18n/i18n.dart';

void main() {
  tearDown(() => Translations.debugSet('en', const {}));

  test('English text is its own key and falls back when untranslated', () {
    Translations.debugSet('es', const {'Save': 'Guardar', 'Hi {name}': 'Hola {name}'});
    expect('Save'.tr, 'Guardar');
    expect('Not translated'.tr, 'Not translated');
    expect('Hi {name}'.trf({'name': 'Ana'}), 'Hola Ana');
    expect('{n} of {total}'.trf({'n': 1, 'total': 3}), '1 of 3');
  });

  test('the web list of languages, English first, Arabic right to left', () {
    expect(appLanguages.map((l) => l.code), [
      'en', 'es', 'fr', 'de', 'it', 'pt', 'zh-CN', 'ja', 'ko', 'ar', 'ru', 'hi', 'nl', 'tr', 'pl', 'vi', //
    ]);
    expect(languageFor('zh-CN').locale, const Locale('zh', 'CN'));
    expect(languageFor('ar').isRtl, isTrue);
    expect(languageFor('xx').code, 'en');
  });

  test('every shipped language file is valid and keeps placeholders', () {
    final dir = Directory('assets/i18n');
    if (!dir.existsSync()) return;
    Set<String> holes(String s) => {for (final m in RegExp(r'\{(\w+)\}').allMatches(s)) m.group(1)!};
    for (final f in dir.listSync().whereType<File>().where((f) => f.path.endsWith('.json'))) {
      final map = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      for (final e in map.entries) {
        expect(holes(e.value as String), holes(e.key), reason: '${f.path}: ${e.key}');
      }
    }
  });
}
