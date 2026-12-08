import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:woxelo_desktop/core/theme/app_theme.dart';
import 'package:woxelo_desktop/core/theme/theme_controller.dart';
import 'package:woxelo_desktop/features/home/builder/builder_modes.dart';
import 'package:woxelo_desktop/features/home/composer/builder_models.dart';
import 'package:woxelo_desktop/features/home/composer/converter_feature_showcase.dart';
import 'package:woxelo_desktop/features/home/composer/prompt_composer.dart';

class _Host extends ConsumerStatefulWidget {
  const _Host({required this.onSubmit, this.startExpanded = false});

  final VoidCallback onSubmit;
  final bool startExpanded;

  @override
  ConsumerState<_Host> createState() => _HostState();
}

class _HostState extends ConsumerState<_Host> {
  final controller = TextEditingController();
  final placeholder = ValueNotifier('Build a bakery site');

  @override
  void dispose() {
    controller.dispose();
    placeholder.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final modeId = ref.watch(builderModeProvider);
    return Scaffold(
      body: Center(
        child: SizedBox(
          width: 900,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PromptComposer(
                mode: modeFor(modeId),
                activeModeId: modeId,
                onModeChange: ref.read(builderModeProvider.notifier).set,
                startExpanded: widget.startExpanded,
                controller: controller,
                onSubmit: widget.onSubmit,
                typedPlaceholder: placeholder,
                model: ref.watch(builderModelProvider),
                onModelChange: ref.read(builderModelProvider.notifier).set,
                platform: ref.watch(builderPlatformProvider),
                onPlatformChange: ref.read(builderPlatformProvider.notifier).set,
              ),
              const SizedBox(height: 16),
              if (modeFor(modeId).isUrl) const ConverterFeatureShowcase(padding: EdgeInsets.only(top: 40)),
            ],
          ),
        ),
      ),
    );
  }
}

Future<SharedPreferences> _prefs() async {
  SharedPreferences.setMockInitialValues({});
  return SharedPreferences.getInstance();
}

Future<void> _pump(WidgetTester tester, Widget host, {required bool dark, required SharedPreferences prefs}) async {
  tester.view.physicalSize = const Size(1360, 860);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    child: MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: host,
    ),
  ));
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  setUpAll(() => AppTheme.useGoogleFonts = false);

  for (final dark in [false, true]) {
    final label = dark ? 'dark' : 'light';

    testWidgets('composer collapses at rest, expands on focus, Enter submits ($label)', (tester) async {
      final prefs = await _prefs();
      var submits = 0;
      await _pump(tester, _Host(onSubmit: () => submits++), dark: dark, prefs: prefs);

      // At rest: no model pill, no hint.
      expect(find.text('Model'), findsNothing);
      expect(find.textContaining('for a new line', findRichText: true), findsNothing);
      expect(find.text('Build a bakery site|'), findsOneWidget);

      await tester.tap(find.byType(TextField));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Model'), findsOneWidget);
      // One sentence (key names styled), so translators get it whole.
      expect(find.text('Shift + Enter for a new line', findRichText: true), findsOneWidget);
      expect(find.text('Website'), findsOneWidget);
      // Focus survived the collapsed → expanded relayout.
      expect(tester.testTextInput.hasAnyClients, isTrue);

      await tester.enterText(find.byType(TextField), 'A bakery');
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(submits, 1);
      expect(find.text('A bakery'), findsOneWidget);

      // Model menu: GPT group open on the default, tick + badge visible.
      await tester.tap(find.text('Model'));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('GPT-5.6 Luna'), findsOneWidget);
      expect(find.text('Recommended'), findsOneWidget);
      expect(find.text('Claude Opus 5.5'), findsNothing);
      await tester.tap(find.text('Claude'));
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.text('Claude Opus 5.5'));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('GPT-5.6 Luna'), findsNothing);
      expect(prefs.getString(BuilderModelController.storageKey), 'claude-opus-5-5');

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('converter mode shows platform pill and feature panels ($label)', (tester) async {
      final prefs = await _prefs();
      await _pump(tester, _Host(onSubmit: () {}, startExpanded: true), dark: dark, prefs: prefs);

      await tester.tap(find.text('App Converter'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Model'), findsNothing);
      expect(find.text('Android'), findsOneWidget);
      expect(find.text('Enter your website, e.g. https://yourwebsite.com'), findsOneWidget);
      expect(find.text('No code required'), findsOneWidget);
      expect(find.text('Push Notifications'), findsOneWidget);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.text('Deep Links')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Marketing'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await mouse.moveTo(const Offset(5, 5));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Marketing'), findsNothing);

      await tester.tap(find.text('Android'));
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.text('iOS'));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('iOS'), findsOneWidget);
      expect(find.text('Android'), findsNothing);

      await tester.pumpWidget(const SizedBox());
    });
  }
}
