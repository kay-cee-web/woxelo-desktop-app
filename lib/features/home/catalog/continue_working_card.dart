import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/navigation/app_links.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/popover.dart';
import '../../legal_builder/legal_builder_api.dart' show pendingLegalPromptProvider;
import '../../projects/widgets/react_project_card.dart';
import '../../website_builder/website_builder_api.dart' show pendingWebsitePromptProvider;
import 'continue_prompt.dart';
import 'recent_projects.dart';

/// builder-launcher/ContinueWorkingCard.jsx + continueWork.js — "or continue
/// where you left off", between the Home composer and the Templates band.
///
/// A typed message or suggestion is staged for the project's builder, which
/// sends it once on opening (see [continueInBuilder]).

// ── continueWork.js: suggestions ─────────────────────────────────────────────

@immutable
class ContinueSuggestion {
  const ContinueSuggestion(this.icon, this.title, this.description, this.prompt);

  final IconData icon;
  final String title;
  final String description;
  final String prompt;
}

/// SUGGESTION_WINDOW: how many suggestions show at once.
const suggestionWindow = 3;

const _websiteSuggestions = [
  ContinueSuggestion(LucideIcons.sparkles, /*tr*/ 'Sharpen the hero', /*tr*/ 'Rewrite the headline and subheading',
      /*tr*/ 'Rewrite the hero headline and subheading so they say what this site does in plain language, and make the call to action more direct.'),
  ContinueSuggestion(LucideIcons.star, /*tr*/ 'Add testimonials', /*tr*/ 'A social-proof section under the fold',
      /*tr*/ 'Add a testimonials section with three quotes, each with a name and role, styled to match the rest of the page.'),
  ContinueSuggestion(LucideIcons.users, /*tr*/ 'Add a contact section', /*tr*/ 'Form, address and opening hours',
      /*tr*/ 'Add a contact section with a simple form (name, email, message), our address, and opening hours.'),
  ContinueSuggestion(LucideIcons.smartphone, /*tr*/ 'Fix the mobile layout', /*tr*/ 'Check every section on a phone',
      /*tr*/ 'Go through the page at phone width and fix anything that overflows, wraps badly, or has text too small to read.'),
  ContinueSuggestion(LucideIcons.search, /*tr*/ 'Improve the SEO copy', /*tr*/ 'Titles, descriptions and headings',
      /*tr*/ 'Improve the page title, meta description and heading hierarchy for search, without changing the visible design.'),
  ContinueSuggestion(LucideIcons.palette, /*tr*/ 'Refresh the colour scheme', /*tr*/ 'A tighter, more consistent palette',
      /*tr*/ 'Tighten the colour scheme to one accent colour plus neutrals, and apply it consistently across every section.'),
  ContinueSuggestion(LucideIcons.panelsTopLeft, /*tr*/ 'Add a pricing section', /*tr*/ 'Three tiers with a highlighted plan',
      /*tr*/ 'Add a pricing section with three tiers, highlighting the middle one as the recommended plan.'),
];

const _mobileSuggestions = [
  ContinueSuggestion(LucideIcons.layers, /*tr*/ 'Add onboarding screens', /*tr*/ 'Three slides before the first launch',
      /*tr*/ 'Add a three-screen onboarding flow that runs the first time the app opens, with a skip option.'),
  ContinueSuggestion(LucideIcons.listTree, /*tr*/ 'Improve the navigation', /*tr*/ 'Make the main sections easier to reach',
      /*tr*/ 'Review the navigation and make the main sections reachable in one tap from the home screen.'),
  ContinueSuggestion(LucideIcons.boxes, /*tr*/ 'Add a settings screen', /*tr*/ 'Profile, notifications and theme',
      /*tr*/ 'Add a settings screen with profile details, notification toggles and a light/dark theme switch.'),
  ContinueSuggestion(LucideIcons.bell, /*tr*/ 'Add empty and error states', /*tr*/ 'So no screen is ever blank',
      /*tr*/ 'Give every list screen a proper empty state and error state, each with a short line of copy and a retry or create action.'),
  ContinueSuggestion(LucideIcons.sparkles, /*tr*/ 'Polish the visual design', /*tr*/ 'Consistent spacing and type scale',
      /*tr*/ 'Go through every screen and make the spacing, corner radii and type scale consistent.'),
  ContinueSuggestion(LucideIcons.fingerprintPattern, /*tr*/ 'Add sign-in', /*tr*/ 'Email plus biometric unlock',
      /*tr*/ 'Add a sign-in screen with email and password, and offer biometric unlock on returning launches.'),
];

const _legalSuggestions = [
  ContinueSuggestion(LucideIcons.shieldCheck, /*tr*/ 'Cover GDPR', /*tr*/ 'Lawful basis, rights and transfers',
      /*tr*/ 'Expand this document to cover GDPR properly: lawful basis for processing, the data subject rights, and international transfers.'),
  ContinueSuggestion(LucideIcons.filePenLine, /*tr*/ 'Add a cookies section', /*tr*/ 'What is set, and why',
      /*tr*/ 'Add a cookies section listing the categories of cookies used, what each is for, and how to opt out.'),
  ContinueSuggestion(LucideIcons.users, /*tr*/ 'Add contact details', /*tr*/ 'Who to write to about data',
      /*tr*/ 'Add a contact section naming who to contact about data requests, with an email address and a postal address placeholder.'),
  ContinueSuggestion(LucideIcons.refreshCcw, /*tr*/ 'Add a changes clause', /*tr*/ 'How updates are communicated',
      /*tr*/ 'Add a clause explaining how this document may be updated and how users will be told when it changes.'),
  ContinueSuggestion(LucideIcons.search, /*tr*/ 'Make it plainer', /*tr*/ 'Same terms, less legalese',
      /*tr*/ 'Rewrite this in plain language, keeping every term legally equivalent but making it readable by a non-lawyer.'),
];

const _reactConverterSuggestions = [
  ContinueSuggestion(LucideIcons.palette, /*tr*/ 'Make the tab bar dark', /*tr*/ 'A dark bar with light icons', /*tr*/ 'Make the tab bar dark.'),
  ContinueSuggestion(
      LucideIcons.layers, /*tr*/ 'Use the floating tab style', /*tr*/ 'A rounded bar lifted off the bottom', /*tr*/ 'Use the floating tab style.'),
  ContinueSuggestion(LucideIcons.listTree, /*tr*/ 'Add a Contact tab', /*tr*/ 'Your contact page, one tap away', /*tr*/ 'Add a Contact tab.'),
  ContinueSuggestion(LucideIcons.panelsTopLeft, /*tr*/ 'Hide the website footer', /*tr*/ 'Cleaner pages inside the app',
      /*tr*/ 'Hide the website footer in the app.'),
  ContinueSuggestion(LucideIcons.smartphone, /*tr*/ 'Add a top bar', /*tr*/ 'An app title with a back button', /*tr*/ 'Show a top bar with a back button.'),
  ContinueSuggestion(
      LucideIcons.bell, /*tr*/ 'Turn on push notifications', /*tr*/ 'Message everyone with the app', /*tr*/ 'Turn on push notifications.'),
];

const _converterSuggestions = [
  ContinueSuggestion(LucideIcons.bell, /*tr*/ 'Enable push notifications', /*tr*/ 'Firebase FCM, ready to send',
      /*tr*/ 'Enable push notifications for this app through Firebase FCM.'),
  ContinueSuggestion(LucideIcons.palette, /*tr*/ 'Add a splash screen', /*tr*/ 'Custom branding on launch',
      /*tr*/ 'Add a branded splash screen using the site logo and its main colour.'),
  ContinueSuggestion(LucideIcons.link2, /*tr*/ 'Set up deep links', /*tr*/ 'Open site URLs in the app',
      /*tr*/ 'Set up universal links so URLs from the website open directly in the app.'),
  ContinueSuggestion(LucideIcons.listTree, /*tr*/ 'Add a drawer menu', /*tr*/ 'Native navigation to key pages',
      /*tr*/ 'Add a drawer menu with native navigation to the main pages of the site.'),
  ContinueSuggestion(
      LucideIcons.fingerprintPattern, /*tr*/ 'Add biometric unlock', /*tr*/ 'Touch and Face ID', /*tr*/ 'Require Touch ID or Face ID to open the app.'),
];

const _byType = {
  'website': _websiteSuggestions,
  'mobile_app': _mobileSuggestions,
  'legal_page': _legalSuggestions,
  'website_to_mobileapp': _converterSuggestions,
  'converted_website': _converterSuggestions,
  reactSiteType: _websiteSuggestions,
  reactFunnelType: _websiteSuggestions,
  reactAppType: _mobileSuggestions,
  reactConverterType: _reactConverterSuggestions,
};

/// suggestionsFor(project, page): a stable window per project id, stepped by
/// the refresh control rather than rerolled.
List<ContinueSuggestion> suggestionsFor(CardProject project, [int page = 0]) {
  final pool = _byType[project.type] ?? _websiteSuggestions;
  final seed = project.id.codeUnits.fold<int>(0, (sum, c) => sum + c);
  final start = seed + page * suggestionWindow;
  final count = suggestionWindow < pool.length ? suggestionWindow : pool.length;
  return [for (var i = 0; i < count; i++) pool[(start + i) % pool.length]];
}

/// canCarryPrompt: every kind but the old converter has a chat to carry a
/// typed message into.
bool canCarryPrompt(CardProject project) =>
    project.type != 'website_to_mobileapp' && project.type != 'converted_website';

/// stageContinuePrompt + router.push. The native builders (React, App
/// Converter, legal page, website) send the staged message when they open.
/// The older mobile app builders still open in the browser, whose
/// sessionStorage the desktop cannot write, so there the message is copied to
/// the clipboard and the toast says to paste it.
Future<void> continueInBuilder(BuildContext context, WidgetRef ref, CardProject project, String message) async {
  final text = message.trim();
  // The id stands in for a missing slug, as the dashboard's history cards do.
  final target = project.slug == null ? project.copyWith(slug: project.id) : project;
  final url = aiEditUrl(target);
  if (text.isNotEmpty && canCarryPrompt(project)) {
    if (!AppLinks.isNative(url)) {
      await Clipboard.setData(ClipboardData(text: text));
      if (context.mounted) {
        showToast(context,
            'Opening {name} in your browser — your message is copied, paste it into the chat.'.trf({'name': project.name}));
      }
    } else if (project.type == 'legal_page') {
      ref.read(pendingLegalPromptProvider.notifier).stage(text);
    } else if (url.startsWith('/website-builder-mode')) {
      ref.read(pendingWebsitePromptProvider.notifier).stage(text);
    } else {
      ref.read(continuePromptProvider.notifier).stage(target.slug!, text);
    }
  }
  if (context.mounted) await AppLinks.open(context, url);
}

// ── Relative time (builder-settings/activityFields.js) ───────────────────────

/// formatRelativeTime: "just now", "3 minutes ago", "yesterday", "last week"
/// — Intl.RelativeTimeFormat(en, { numeric: 'auto' }).
String formatRelativeTime(DateTime? date) {
  if (date == null) return '';
  final diff = date.difference(DateTime.now()).inMilliseconds;
  final distance = diff.abs();
  if (distance < 45000) return 'just now'.tr;
  const units = [
    ('year', 31536000000),
    ('month', 2592000000),
    ('week', 604800000),
    ('day', 86400000),
    ('hour', 3600000),
    ('minute', 60000),
  ];
  for (final (unit, step) in units) {
    if (distance >= step) return _relative(unit, (diff / step).round());
  }
  return 'just now'.tr;
}

/// One whole phrase per unit and direction, so each translates on its own.
/// [n] is negative in the past.
String _relative(String unit, int n) {
  final past = n < 0;
  final count = n.abs();
  if (count == 1) {
    return switch (unit) {
      'year' => past ? 'last year'.tr : 'next year'.tr,
      'month' => past ? 'last month'.tr : 'next month'.tr,
      'week' => past ? 'last week'.tr : 'next week'.tr,
      'day' => past ? 'yesterday'.tr : 'tomorrow'.tr,
      'hour' => past ? '1 hour ago'.tr : 'in 1 hour'.tr,
      _ => past ? '1 minute ago'.tr : 'in 1 minute'.tr,
    };
  }
  final values = {'n': count};
  return switch (unit) {
    'year' => past ? '{n} years ago'.trf(values) : 'in {n} years'.trf(values),
    'month' => past ? '{n} months ago'.trf(values) : 'in {n} months'.trf(values),
    'week' => past ? '{n} weeks ago'.trf(values) : 'in {n} weeks'.trf(values),
    'day' => past ? '{n} days ago'.trf(values) : 'in {n} days'.trf(values),
    'hour' => past ? '{n} hours ago'.trf(values) : 'in {n} hours'.trf(values),
    _ => past ? '{n} minutes ago'.trf(values) : 'in {n} minutes'.trf(values),
  };
}

// ── The section HomeView renders ─────────────────────────────────────────────

/// HomeView's `showContinue && <PageSection className="pb-8 pt-8">`: the
/// "or continue where you left off" divider and the card, hidden until there
/// is a project to resume. Full width; applies its own page inset.
class ContinueWorkingSection extends ConsumerWidget {
  const ContinueWorkingSection({super.key, this.busy = false});

  /// The composer above is creating something (isCreatingFromDescription).
  final bool busy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projects = ref.watch(recentProjectsProvider(continueProjectCount)).value ?? const [];
    if (projects.isEmpty) return const SizedBox.shrink();
    final dark = context.isDark;
    final line = Expanded(child: Container(height: 1, color: dark ? Tw.darkBorder : Tw.gray200));

    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 32, 32, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1024),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                line,
                const SizedBox(width: 16),
                Text('or continue where you left off'.tr, style: twText(12, color: dark ? Tw.gray500 : Tw.gray400)),
                const SizedBox(width: 16),
                line,
              ]),
              const SizedBox(height: 20),
              ContinueWorkingCard(
                projects: projects,
                busy: busy,
                onContinue: (project, message) => continueInBuilder(context, ref, project, message),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── ContinueWorkingCard ──────────────────────────────────────────────────────

/// [projects]: recent rows, newest first. [onContinue] gets the project and
/// the message, which may be ''.
class ContinueWorkingCard extends StatefulWidget {
  const ContinueWorkingCard({super.key, required this.projects, required this.onContinue, this.busy = false});

  final List<CardProject> projects;
  final Future<void> Function(CardProject project, String message) onContinue;

  /// A hand-off is in flight.
  final bool busy;

  @override
  State<ContinueWorkingCard> createState() => _ContinueWorkingCardState();
}

class _ContinueWorkingCardState extends State<ContinueWorkingCard> {
  String? _activeId;
  int _page = 0;
  final _message = TextEditingController();
  final _focus = FocusNode();
  bool _sending = false;

  bool get _busy => widget.busy || _sending;

  @override
  void initState() {
    super.initState();
    _message.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _message.dispose();
    _focus.dispose();
    super.dispose();
  }

  CardProject? get _active =>
      widget.projects.where((p) => p.id == _activeId).firstOrNull ?? widget.projects.firstOrNull;

  Future<void> _send(CardProject active, String text) async {
    if (_busy) return;
    setState(() => _sending = true);
    _message.clear();
    try {
      await widget.onContinue(active, text);
    } finally {
      // The web stays busy through the navigation; here the app stays open
      // while the browser takes over, so the card frees up again.
      if (mounted) setState(() => _sending = false);
    }
  }

  void _switchTo(String id) => setState(() {
        _activeId = id;
        _page = 0;
        _message.clear();
      });

  @override
  Widget build(BuildContext context) {
    final active = _active;
    if (active == null) return const SizedBox.shrink();
    final dark = context.isDark;
    final suggestions = suggestionsFor(active, _page);
    final carries = canCarryPrompt(active);
    final when = formatRelativeTime(active.touched);
    final edited = 'edited {when}'.trf({'when': when});

    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 8,
          runSpacing: 4,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text("What's next for".tr, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
            ),
            _ProjectPicker(projects: widget.projects, active: active, onSelect: _switchTo),
          ],
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: Text('Smart suggestions'.tr,
                style: twText(12, weight: FontWeight.w500, color: dark ? Tw.gray500 : Tw.gray400)),
          ),
          Hoverable(
            tooltip: 'Show other suggestions'.tr,
            onTap: () => setState(() => _page++),
            builder: (hover) => Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: hover ? (dark ? Tw.gray800 : Tw.gray100) : null,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(LucideIcons.refreshCw,
                  size: 14, color: hover ? (dark ? Tw.gray300 : Tw.gray600) : Tw.gray400),
            ),
          ),
        ]),
        const SizedBox(height: 6),
        for (var i = 0; i < suggestions.length; i++) ...[
          if (i > 0) const SizedBox(height: 6),
          _SuggestionRow(
            key: ValueKey(suggestions[i].title),
            suggestion: suggestions[i],
            onTap: _busy ? null : () => _send(active, suggestions[i].prompt.tr),
          ),
        ],
        const SizedBox(height: 12),
        _Composer(
          controller: _message,
          focusNode: _focus,
          busy: _busy,
          sending: _sending,
          placeholder: carries
              ? 'What would you like to change in {name}?'.trf({'name': active.name})
              : 'Open {name} to keep configuring it'.trf({'name': active.name}),
          onSend: () => _send(active, _message.text),
        ),
        if (!carries) ...[
          const SizedBox(height: 8),
          Text('This one opens straight in its builder — messages are sent from there.'.tr,
              style: twText(12, color: dark ? Tw.gray500 : Tw.gray400)),
        ],
      ],
    );

    final right = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ProjectPreview(key: ValueKey('${active.type}-${active.id}'), project: active, onOpen: () => _send(active, '')),
        const SizedBox(height: 8),
        Text(
          '${projectTypeLabel(active.type)}'
          '${active.category != null ? ' · ${active.category!.label}' : ''}'
          '${when.isNotEmpty ? ' · $edited' : ''}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: twText(12, color: dark ? Tw.gray500 : Tw.gray400),
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard.withValues(alpha: .4) : Tw.white.withValues(alpha: .7),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
      ),
      child: LayoutBuilder(
        builder: (context, box) => box.maxWidth >= 640
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: left),
                const SizedBox(width: 20),
                Expanded(child: right),
              ])
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                left,
                const SizedBox(height: 20),
                right,
              ]),
      ),
    );
  }
}

/// Switches which recent project the card is about.
class _ProjectPicker extends StatelessWidget {
  const _ProjectPicker({required this.projects, required this.active, required this.onSelect});

  final List<CardProject> projects;
  final CardProject active;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final enabled = projects.length > 1;
    return Popover(
      offset: const Offset(0, 6),
      anchor: (context, toggle, open) => Hoverable(
        onTap: enabled ? toggle : null,
        builder: (hover) => ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 256),
          child: Container(
            padding: const EdgeInsets.only(bottom: 2),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: !enabled
                      ? Colors.transparent
                      : hover
                          ? (dark ? Tw.gray400 : Tw.gray500)
                          : (dark ? Tw.gray600 : Tw.gray300),
                ),
              ),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Flexible(
                child: Text(active.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: twText(16, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
              ),
              if (enabled) ...[
                const SizedBox(width: 4),
                const Icon(LucideIcons.chevronDown, size: 16, color: Tw.gray400),
              ],
            ]),
          ),
        ),
      ),
      panel: (context, close) => PopoverCard(
        width: 256,
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 288),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final project in projects)
                  _PickerOption(
                    key: ValueKey('${project.type}-${project.id}'),
                    project: project,
                    selected: project.id == active.id,
                    onTap: () {
                      close();
                      onSelect(project.id);
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PickerOption extends StatelessWidget {
  const _PickerOption({super.key, required this.project, required this.selected, required this.onTap});

  final CardProject project;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: onTap,
      builder: (hover) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        color: selected
            ? (dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50)
            : hover
                ? (dark ? Tw.gray800 : Tw.gray50)
                : null,
        child: Row(children: [
          Icon(projectIconFor(project.type), size: 16, color: Tw.gray400),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(project.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: twText(14,
                      weight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: selected
                          ? (dark ? Tw.primary300 : Tw.primary700)
                          : (dark ? Tw.gray300 : Tw.gray700))),
              Text(projectTypeLabel(project.type),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: twText(11, color: dark ? Tw.gray500 : Tw.gray400, lineHeight: 16)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _SuggestionRow extends StatelessWidget {
  const _SuggestionRow({super.key, required this.suggestion, required this.onTap});

  final ContinueSuggestion suggestion;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Opacity(
      opacity: onTap == null ? .6 : 1,
      child: Hoverable(
        onTap: onTap,
        builder: (hover) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: hover && onTap != null ? (dark ? Tw.gray800 : Tw.gray100) : (dark ? Tw.darkBg : Tw.gray50),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: dark ? Tw.darkCard : Tw.white,
                borderRadius: BorderRadius.circular(8),
                boxShadow: Tw.shadowSm,
              ),
              child: Icon(suggestion.icon, size: 16, color: dark ? Tw.gray400 : Tw.gray500),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(suggestion.title.tr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
                Text(suggestion.description.tr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// The free-text version of a suggestion. Enter sends, Shift+Enter breaks the
/// line. The web's dictation button hides itself where speech input is not
/// supported, which is the case here.
class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.focusNode,
    required this.busy,
    required this.sending,
    required this.placeholder,
    required this.onSend,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool busy;
  final bool sending;
  final String placeholder;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final canSend = !busy && controller.text.trim().isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: (node, event) {
            if (event is KeyDownEvent &&
                (event.logicalKey == LogicalKeyboardKey.enter || event.logicalKey == LogicalKeyboardKey.numpadEnter) &&
                !HardwareKeyboard.instance.isShiftPressed) {
              if (controller.text.trim().isNotEmpty) onSend();
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: Opacity(
            opacity: busy ? .5 : 1,
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              enabled: !busy,
              minLines: 2,
              maxLines: 2,
              keyboardType: TextInputType.multiline,
              style: twText(14, color: dark ? Tw.white : Tw.gray900, lineHeight: 24),
              decoration: InputDecoration(
                isCollapsed: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                hintText: placeholder,
                hintMaxLines: 2,
                hintStyle: twText(14, color: dark ? Tw.gray500 : Tw.gray400, lineHeight: 24),
              ),
            ),
          ),
        ),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          Opacity(
            opacity: canSend || sending ? 1 : .4,
            child: Hoverable(
              tooltip: 'Continue building'.tr,
              onTap: canSend ? onSend : null,
              builder: (_) => Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: dark ? Tw.darkBold : Tw.gray900,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: sending
                    ? SpinIcon(size: 16, color: dark ? Tw.darkBg : Tw.white)
                    : Icon(LucideIcons.arrowUp, size: 16, color: dark ? Tw.darkBg : Tw.white),
              ),
            ),
          ),
        ]),
      ]),
    );
  }
}

/// The project's face, or the reason there isn't one. The web renders the
/// stored markup or `preview_url` scaled down in an iframe; the desktop has no
/// web view yet, so it shows the web's no-preview state — and, for a phone
/// app that has a preview, the phone bezel it would be drawn in.
class _ProjectPreview extends StatelessWidget {
  const _ProjectPreview({super.key, required this.project, required this.onOpen});

  final CardProject project;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final onPhone = isMobileAppType(project.type) && project.thumbnailUrl.isNotEmpty;

    final noPreview = Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark ? const [Tw.darkBg, Tw.darkCard] : const [Tw.gray50, Tw.gray100],
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(projectIconFor(project.type), size: 32, color: dark ? Tw.gray600 : Tw.gray300),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text('No preview yet — open it to keep building.'.tr,
                textAlign: TextAlign.center, style: twText(12, color: dark ? Tw.gray500 : Tw.gray400)),
          ),
        ],
      ),
    );

    return AspectRatio(
      aspectRatio: 16 / 10,
      child: Hoverable(
        onTap: onOpen,
        tooltip: 'Open {name} in the AI builder'.trf({'name': project.name}),
        builder: (hover) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          clipBehavior: Clip.antiAlias,
          decoration: onPhone
              ? const BoxDecoration()
              : BoxDecoration(
                  color: dark ? Tw.darkBg : Tw.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: hover
                        ? (dark ? Tw.primary900.withValues(alpha: .6) : Tw.primary300)
                        : (dark ? Tw.darkBorder : Tw.gray200),
                  ),
                ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (onPhone) _PhoneBezel(icon: projectIconFor(project.type)) else noPreview,
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                color: Tw.gray900.withValues(alpha: hover ? .05 : 0),
                padding: const EdgeInsets.all(12),
                alignment: Alignment.bottomRight,
                child: AnimatedOpacity(
                  opacity: hover || kTouchUi ? 1 : 0,
                  duration: const Duration(milliseconds: 150),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: dark ? Tw.darkCard.withValues(alpha: .95) : Tw.white.withValues(alpha: .95),
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: Tw.shadowSm,
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(LucideIcons.monitorPlay, size: 14, color: dark ? Tw.gray200 : Tw.gray700),
                      const SizedBox(width: 6),
                      Text('Edit with AI'.tr,
                          style: twText(12, weight: FontWeight.w600, color: dark ? Tw.gray200 : Tw.gray700)),
                    ]),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// PhonePreviewFrame at `iphone-14-pm` (430 × 932), contain-fit with a 10px
/// gutter: an 8px gray-700 bezel, 2.75rem corners, side buttons.
class _PhoneBezel extends StatelessWidget {
  const _PhoneBezel({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(10),
      child: FittedBox(
        child: SizedBox(
          width: 430,
          height: 932,
          child: Stack(children: [
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  color: Tw.white,
                  borderRadius: BorderRadius.circular(44),
                  border: Border.all(color: Tw.gray700, width: 8),
                  boxShadow: Tw.shadow2xl,
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 96, color: Tw.gray300),
              ),
            ),
            Positioned(right: 0, top: 128, child: _side(64, left: false)),
            Positioned(left: 0, top: 96, child: _side(48, left: true)),
            Positioned(left: 0, top: 160, child: _side(48, left: true)),
          ]),
        ),
      ),
    );
  }

  Widget _side(double height, {required bool left}) => Container(
        width: 4,
        height: height,
        decoration: BoxDecoration(
          color: Tw.gray700,
          borderRadius: left
              ? const BorderRadius.horizontal(right: Radius.circular(8))
              : const BorderRadius.horizontal(left: Radius.circular(8)),
        ),
      );
}
