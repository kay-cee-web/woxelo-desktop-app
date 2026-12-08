import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:woxelo_desktop/app.dart';
import 'package:woxelo_desktop/core/network/api_client.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/features/react_builder/react_builder_api.dart';
import 'package:woxelo_desktop/features/react_builder/react_builder_screen.dart';
import 'package:woxelo_desktop/features/react_builder/visual_edit_view.dart';
import 'package:woxelo_desktop/main.dart' as app;

/// Reads the real projects; keeps every save to itself.
class _SavesNowhere extends ReactBuilderApi {
  _SavesNowhere(super.client, super.product);

  final saves = <(String, String)>[];

  @override
  Future<ReactReply> saveFile(String slug, String filePath, String content) async {
    saves.add((filePath, content));
    return ReactReply({'message': 'Saved $filePath.'}, (await get(slug)).site);
  }
}

/// Click-to-edit in the real WebView2 on the newest website and app: a real
/// click selects an element, a change is written to the right file, and
/// nothing reaches the account.
///
///   flutter test integration_test/visual_edit_test.dart -d windows
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('click, change the text, save', (tester) async {
    Future<void> settle([int seconds = 3]) async {
      for (var i = 0; i < seconds * 4; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        await tester.pump();
      }
    }

    Future<void> shot(String name) async {
      final dir = Platform.environment['SHOT_DIR'];
      final script = Platform.environment['SHOT_SCRIPT'];
      if (dir == null || script == null) return;
      await Process.run('powershell', [
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', script, //
        '-Action', 'shot', '-Out', '$dir/v-$name.png',
      ]);
    }

    // ignore: avoid_print
    void log(String line) => print(line);

    await app.main();
    await settle(6);
    final outer = ProviderScope.containerOf(tester.element(find.byType(WoxeloApp)));
    final client = outer.read(apiClientProvider);
    final prefs = outer.read(sharedPreferencesProvider);

    for (final product in [ReactProduct.site, ReactProduct.app]) {
      final api = _SavesNowhere(client, product);
      final project = (await api.list()).where((p) => p.previewUrl.isNotEmpty).first;
      // The builder on its own, with the signed-in client and saves kept here.
      await tester.pumpWidget(ProviderScope(
        key: ValueKey(product),
        overrides: [
          apiClientProvider.overrideWithValue(client),
          sharedPreferencesProvider.overrideWithValue(prefs),
          reactBuilderApiProvider(product).overrideWithValue(api),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: ReactBuilderScreen(product: product, slug: project.slug)),
      ));
      await settle(8);
      await tester.tap(find.byTooltip('Click anything on the page to change it'));
      final view = find.byType(VisualEditView);
      for (var t = 0; t < 60 && !(view.evaluate().isNotEmpty && tester.state<VisualEditViewState>(view).drawn); t++) {
        await settle(1);
      }
      final state = tester.state<VisualEditViewState>(view);
      log('EDIT ${product.name} drawn: ${state.drawn}');
      await settle(4);
      await shot('${product.name}_open');
      expect(state.drawn, isTrue);

      // Click down the middle of the page until a piece of text is selected.
      final box = tester.getRect(view);
      const textField = '''(() => { const p = document.querySelector('aside[aria-label="Edit panel"]');
        const t = p && [...p.querySelectorAll('textarea')].find((e) => e.value.trim()); return p ? (t ? t.value : '') : null; })()''';
      Object? text;
      for (var y = product == ReactProduct.app ? .075 : .2; y < .85 && (text == null || '$text'.trim().isEmpty); y += .03) {
        final at = box.topLeft + Offset(box.width * (product == ReactProduct.app ? .39 : .3), box.height * y);
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: at);
        await mouse.moveTo(at);
        await mouse.down(at);
        await Future<void>.delayed(const Duration(milliseconds: 60));
        await mouse.up();
        await mouse.removePointer();
        await settle(2);
        text = await state.runScript(textField);
      }
      log('EDIT ${product.name} selected text: $text');
      await shot('${product.name}_selected');
      expect('${text ?? ''}'.trim(), isNotEmpty, reason: 'a click selects text and opens the edit panel');

      await state.runScript('''(() => { const t = [...document.querySelectorAll('aside[aria-label="Edit panel"] textarea')].find((e) => e.value.trim());
        t.focus(); Object.getOwnPropertyDescriptor(HTMLTextAreaElement.prototype, 'value').set.call(t, 'Desktop edit check');
        t.dispatchEvent(new Event('input', { bubbles: true })); t.blur(); })()''');
      for (var t = 0; t < 12 && api.saves.isEmpty; t++) {
        await settle(1);
      }
      await shot('${product.name}_changed');
      log('EDIT ${product.name} saved: ${api.saves.map((s) => s.$1).toList()}');
      expect(api.saves, isNotEmpty);
      expect(api.saves.last.$2, contains('Desktop edit check'));

      await tester.tap(find.byTooltip('Stop editing'));
      await settle(4);
      expect(view, findsNothing);
    }
    await tester.pumpWidget(const SizedBox());
    await settle(2);
  });
}
