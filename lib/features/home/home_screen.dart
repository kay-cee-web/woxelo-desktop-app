import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/navigation/app_links.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/form_widgets.dart';
import '../shell/page_frame.dart';
import 'builder/builder_launch.dart';
import 'builder/builder_modes.dart';
import 'builder/launch_dialogs.dart';
import 'builder/typewriter.dart';
import 'catalog/catalog_section.dart';
import 'catalog/continue_working_card.dart';
import 'catalog/recent_projects.dart';
import 'composer/builder_models.dart';
import 'composer/converter_feature_showcase.dart';
import 'composer/prompt_composer.dart';
import 'hero/builder_hero_intro.dart';
import 'hero/builder_type_chips.dart';
import 'hero/hero_backdrop.dart';
import 'hero/hero_palette.dart';

/// (pages)/HomeView.jsx: pick a builder, describe it, send.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _input = TextEditingController();
  late final Typewriter _typewriter = Typewriter(modeFor(ref.read(builderModeProvider)).placeholders);
  String _selectedType = '';
  String? _inputError;
  bool _busy = false;
  bool _focused = false;

  /// Once the composer is engaged the hero stays tall for the rest of the visit.
  bool _heroLatched = false;

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _input.dispose();
    _typewriter.dispose();
    super.dispose();
  }

  void _changeMode(String modeId) {
    ref.read(builderModeProvider.notifier).set(modeId);
    _typewriter.phrases = modeFor(modeId).placeholders;
    setState(() {
      _selectedType = '';
      _inputError = null;
      _input.clear();
    });
  }

  void _selectType(String id) {
    final mode = modeFor(ref.read(builderModeProvider));
    setState(() {
      _selectedType = id;
      _inputError = null;
      // The prefill is /*tr*/-marked English; the person sends it in their language.
      _input.text = mode.prefillFor(id).tr;
    });
  }

  Future<void> _submit() async {
    final modeId = ref.read(builderModeProvider);
    final input = _input.text.trim();
    if (input.isEmpty || _busy) return;

    final problem = validateComposerInput(modeId, input);
    if (problem != null) {
      setState(() => _inputError = problem);
      return;
    }

    setState(() {
      _inputError = null;
      _busy = true;
    });
    final launcher = ref.read(builderLauncherProvider);
    final model = modeSupportsModel(modeId) ? ref.read(builderModelProvider) : null;

    LaunchResult result;
    if (modeFor(modeId).isUrl) {
      final host = Uri.tryParse(input.startsWith('http') ? input : 'https://$input')?.host ?? input;
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => ConverterProgressDialog(host: host),
      );
      result = await launcher.launchConverter(input);
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
    } else {
      result = await launcher.launchReact(modeId, input, model: model);
    }
    if (!mounted) return;
    setState(() => _busy = false);

    switch (result) {
      case LaunchCreated(:final webPath):
        _input.clear();
        // The new project shows in Recent designs and the catalog right away.
        ref.invalidate(recentProjectsProvider);
        ref.invalidate(modeHistoryProvider);
        await AppLinks.open(context, webPath);
      case LaunchReply(:final reply):
        _input.clear();
        await showNewProjectChat(context, modeId: modeId, firstMessage: input, firstReply: reply, model: model);
        ref.invalidate(recentProjectsProvider);
        ref.invalidate(modeHistoryProvider);
      case LaunchFailed(:final message):
        showToast(context, message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final modeId = ref.watch(builderModeProvider);
    final mode = modeFor(modeId);
    final recent = ref.watch(recentProjectsProvider(continueProjectCount));
    final showContinue = (recent.value ?? const []).isNotEmpty;
    final hasHistory = recent.isLoading || showContinue;

    final engaged = _focused || _input.text.trim().isNotEmpty;
    if (engaged && !_heroLatched) _heroLatched = true;
    final heroFills = _heroLatched || engaged || !showContinue;

    return LayoutBuilder(builder: (context, box) {
      // HERO_FILL_CSS: the viewport left after the top bar, the section band
      // (56) and the sidebar profile row (73). The page area already excludes
      // the top bar and banner.
      final fillHeight = (box.maxHeight - 56 - 73).clamp(0.0, double.infinity);

      return PageFrame(padded: false, children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeOut,
          constraints: BoxConstraints(minHeight: heroFills ? fillHeight : 0),
          decoration: heroBandStyle(dark),
          // The Stack is as tall as the content, but never under minHeight, and
          // centres the content in whatever height it gets.
          child: Stack(alignment: Alignment.center, children: [
            Positioned.fill(child: RotatingHeroBackdrop(dark: dark)),
            _heroContent(mode, modeId, hasHistory),
          ]),
        ),
        ContinueWorkingSection(busy: _busy),
        CatalogSection(mode: modeId, hasHistory: hasHistory),
      ]);
    });
  }

  /// `PageSection` > `main.max-w-4xl.mx-auto.py-8`: intro, composer, chips.
  Widget _heroContent(BuilderMode mode, String modeId, bool hasHistory) {
    final dark = context.isDark;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: pageInset(context)),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 896),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              BuilderHeroIntro(mode: mode, hero: heroText(dark)),
              PromptComposer(
                mode: mode,
                activeModeId: modeId,
                controller: _input,
                onModeChange: _changeMode,
                startExpanded: !hasHistory,
                onSubmit: _submit,
                typedPlaceholder: _typewriter,
                model: ref.watch(builderModelProvider),
                onModelChange: (id) {
                  ref.read(builderModelProvider.notifier).set(id);
                  warnAboutModelCost(context, id);
                },
                platform: ref.watch(builderPlatformProvider),
                onPlatformChange: (id) => ref.read(builderPlatformProvider.notifier).set(id),
                error: _inputError,
                onFocusChange: (f) => setState(() => _focused = f),
                busy: _busy,
              ),
              const SizedBox(height: 16),
              if (mode.isUrl)
                ConverterFeatureShowcase(padding: ConverterFeatureShowcase.homePadding(context))
              else
                BuilderTypeChips(types: mode.types, selected: _selectedType, onSelect: _selectType, disabled: _busy),
            ]),
          ),
        ),
      ),
    );
  }
}
