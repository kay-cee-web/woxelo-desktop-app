import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/widgets/hoverable.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, twText;
import '../settings_shared.dart';

/// (components)/settings/AppearancePanel.jsx: the colour theme, with the
/// copy from theme/themeChoices.js.
///
/// The web's Language card drives an in-page Google Translate widget; here it
/// switches the app's own translations (core/i18n/i18n.dart).
class AppearancePanel extends ConsumerWidget {
  const AppearancePanel({super.key});

  /// THEME_CHOICES.
  static const choices = [
    (ThemeMode.system, /*tr*/ 'System', /*tr*/ 'Follow your device setting', LucideIcons.monitor),
    (ThemeMode.light, /*tr*/ 'Light', /*tr*/ 'Always use the light theme', LucideIcons.sun),
    (ThemeMode.dark, /*tr*/ 'Dark', /*tr*/ 'Always use the dark theme', LucideIcons.moon),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = context.isDark;
    final mode = ref.watch(themeModeProvider);
    final language = ref.watch(languageProvider);
    final cards = [
      for (final (value, label, description, icon) in choices)
        _ThemeCard(
          mode: value,
          label: label.tr,
          description: description.tr,
          icon: icon,
          active: mode == value,
          onTap: () => ref.read(themeModeProvider.notifier).set(value),
        ),
    ];
    final wide = MediaQuery.sizeOf(context).width >= 640;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionCard(
        title: 'Theme'.tr,
        icon: LucideIcons.palette,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(
            "Choose how Woxelo looks to you. Select a single theme, or match your device and we'll switch automatically.".tr,
            style: twText(14, color: dark ? Tw.gray400 : Tw.gray500),
          ),
          const SizedBox(height: 16),
          if (wide)
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final (i, c) in cards.indexed) ...[if (i > 0) const SizedBox(width: 12), Expanded(child: c)],
              ]),
            )
          else
            for (final (i, c) in cards.indexed) ...[if (i > 0) const SizedBox(height: 12), c],
        ]),
      ),
      const SizedBox(height: 20),
      SectionCard(
        title: 'Language'.tr,
        icon: LucideIcons.languages,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(
            'Translate the interface. Your choice is remembered and applied across every page.'.tr,
            style: twText(14, color: dark ? Tw.gray400 : Tw.gray500),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(builder: (context, box) {
            // grid-cols-2 sm:grid-cols-3 lg:grid-cols-4, measured on the card.
            final cols = box.maxWidth >= 640 ? 4 : box.maxWidth >= 420 ? 3 : 2;
            final width = (box.maxWidth - 8 * (cols - 1)) / cols;
            return Wrap(spacing: 8, runSpacing: 8, children: [
              for (final l in offeredLanguages)
                SizedBox(
                  width: width,
                  child: _LanguageButton(
                    language: l,
                    active: language.code == l.code,
                    onTap: () => ref.read(languageProvider.notifier).set(l),
                  ),
                ),
            ]);
          }),
        ]),
      ),
    ]);
  }
}

/// One language in the grid: flag, the language's own name, a check when chosen.
class _LanguageButton extends StatelessWidget {
  const _LanguageButton({required this.language, required this.active, required this.onTap});

  final AppLanguage language;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final accent = dark ? Tw.primary400 : Tw.primary600;
    return Semantics(
      button: true,
      selected: active,
      label: language.name,
      child: Hoverable(
        onTap: onTap,
        builder: (hover) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: active ? Tw.primary600 : (dark ? Tw.gray600 : Tw.gray200)),
            color: active
                ? (dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50)
                : hover
                    ? (dark ? Tw.gray700 : Tw.gray50)
                    : null,
          ),
          child: Row(children: [
            Text(language.flag, style: const TextStyle(fontSize: 18, height: 1)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                language.nativeName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: twText(14, weight: FontWeight.w500, color: active ? accent : (dark ? Tw.white : Tw.gray900)),
              ),
            ),
            if (active) Icon(LucideIcons.check, size: 14, color: accent),
          ]),
        ),
      ),
    );
  }
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({
    required this.mode,
    required this.label,
    required this.description,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  final ThemeMode mode;
  final String label;
  final String description;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final accent = dark ? Tw.primary400 : Tw.primary600;
    return Semantics(
      button: true,
      selected: active,
      child: Hoverable(
        onTap: onTap,
        builder: (hover) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active
                  ? Tw.primary600
                  : hover
                      ? (dark ? Tw.gray500 : Tw.gray300)
                      : (dark ? Tw.gray600 : Tw.gray200),
            ),
            boxShadow: active ? [BoxShadow(color: Tw.primary500.withValues(alpha: .3), spreadRadius: 2)] : null,
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ThemePreview(mode: mode),
            const SizedBox(height: 12),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(icon, size: 15, color: active ? accent : Tw.gray400),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
                  Text(description, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
                ]),
              ),
              if (active)
                Padding(padding: const EdgeInsets.only(top: 2), child: Icon(LucideIcons.check, size: 15, color: accent)),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// ThemePreview: a miniature app (sidebar, title bar, lines) in that theme's
/// colours. System is light with the right half drawn dark.
class ThemePreview extends StatelessWidget {
  const ThemePreview({super.key, required this.mode});

  final ThemeMode mode;

  static const _darkShell = Color(0xFF131920);
  static const _darkSidebar = Color(0xFF1B232D);
  static const _darkLine = Color(0xFF263240);

  @override
  Widget build(BuildContext context) {
    final dark = mode == ThemeMode.dark;
    final line = dark ? _darkLine : Tw.gray200;
    Widget bar(double f, double h, Color c) => FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: f,
          child: Container(height: h, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(999))),
        );
    Widget content(Color l) => Padding(
          padding: const EdgeInsets.all(8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            bar(.5, 8, Tw.primary600),
            const SizedBox(height: 8),
            bar(1, 6, l),
            const SizedBox(height: 8),
            bar(.8, 6, l),
            const SizedBox(height: 8),
            bar(2 / 3, 6, l),
          ]),
        );

    return Container(
      height: 80,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark ? _darkShell : Tw.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: context.isDark ? Tw.gray600 : Tw.gray200),
      ),
      child: Stack(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: Container(
              color: dark ? _darkSidebar : Tw.gray100,
              padding: const EdgeInsets.all(8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                bar(1, 6, line),
                const SizedBox(height: 6),
                bar(.75, 6, line),
                const SizedBox(height: 6),
                bar(2 / 3, 6, line),
              ]),
            ),
          ),
          Expanded(flex: 3, child: content(line)),
        ]),
        if (mode == ThemeMode.system)
          Positioned.fill(
            child: Align(
              alignment: Alignment.centerRight,
              child: FractionallySizedBox(
                widthFactor: .5,
                heightFactor: 1,
                child: ColoredBox(color: _darkShell, child: content(_darkLine)),
              ),
            ),
          ),
      ]),
    );
  }
}
