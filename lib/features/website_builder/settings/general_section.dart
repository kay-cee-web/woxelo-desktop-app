import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/navigation/app_links.dart';
import '../../../core/theme/app_colors.dart';
import '../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, TwButton, twText;
import '../../react_builder/builder_chrome.dart' show PanelBody;
import '../website_settings_bindings.dart';
import 'settings_ui.dart';
import 'website_settings_api.dart';
import 'website_settings_state.dart';

/// Opens a share page in the browser; tests put their own here.
final websiteShareOpenerProvider = Provider<Future<bool> Function(String url)>((ref) => AppLinks.openExternal);

/// builder-settings/GeneralSection.jsx: the live status, Publish / Unpublish,
/// View live and Delete, then the site's address and custom domain. The
/// builder owns the actions; this draws them and their gating.
class GeneralSection extends StatelessWidget {
  const GeneralSection({super.key, required this.bindings, required this.notify, required this.onUrlUpdated});

  final WebsiteSettingsBindings bindings;
  final SettingsNotify notify;
  final ValueChanged<String> onUrlUpdated;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final b = bindings;
    final published = b.isPublished;
    final primary = dark ? Tw.primary400 : Tw.primary600;
    final red = dark ? Tw.red400 : Tw.red600;
    // Publishing and deleting are blocked for different reasons: both show.
    final notes = [
      if (!b.canPublish && b.publishBlockedReason.isNotEmpty) b.publishBlockedReason,
      if (!b.canDelete && b.deleteBlockedReason.isNotEmpty) b.deleteBlockedReason,
    ];
    return PanelBody(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SettingsGroupTitle('Site status'.tr, hint: 'Publishing makes your site reachable at its public address.'.tr),
        Container(
          margin: const EdgeInsets.only(bottom: 24),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: dark ? Tw.gray800 : Tw.gray200),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 10,
                height: 10,
                margin: const EdgeInsets.only(top: 5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: published ? const Color(0xFF22C55E) : (dark ? Tw.gray600 : Tw.gray300),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(published ? 'Published'.tr : 'Draft — not published'.tr,
                      style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
                  const SizedBox(height: 2),
                  Text(
                    published
                        ? 'Your site is live and anyone with the link can view it.'.tr
                        : 'Only you can see this site. Publish it to share the link.'.tr,
                    style: twText(12, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 19.5),
                  ),
                ]),
              ),
            ]),
            const SizedBox(height: 16),
            Wrap(spacing: 10, runSpacing: 10, children: [
              SettingsButton(
                label: b.isPublishing
                    ? (published ? 'Unpublishing…'.tr : 'Publishing…'.tr)
                    : (published ? 'Unpublish site'.tr : 'Publish site'.tr),
                busy: b.isPublishing,
                tooltip: !b.canPublish ? b.publishBlockedReason : (published ? 'Unpublish website'.tr : 'Publish website'.tr),
                color: published ? Tw.red600 : Tw.primary600,
                hoverColor: published ? Tw.red700 : Tw.primary700,
                onTap: b.isPublishing || !b.canPublish || b.isDeleting ? null : b.onPublishToggle,
              ),
              if (published && b.slug.isNotEmpty)
                SettingsButton(
                  label: 'View live'.tr,
                  icon: LucideIcons.externalLink,
                  busy: b.isViewLiveLoading,
                  weight: FontWeight.w500,
                  foreground: primary,
                  border: Tw.primary500,
                  hoverColor: dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50,
                  disabledOpacity: .6,
                  onTap: b.isViewLiveLoading ? null : b.onViewLive,
                ),
              SettingsButton(
                label: b.isDeleting ? 'Deleting…'.tr : 'Delete site'.tr,
                icon: LucideIcons.trash2,
                busy: b.isDeleting,
                tooltip: b.canDelete ? 'Delete this site permanently'.tr : b.deleteBlockedReason,
                foreground: red,
                border: dark ? Tw.red800 : Tw.red300,
                hoverColor: dark ? Tw.red900.withValues(alpha: .2) : Tw.red50,
                onTap: !b.canDelete || b.isDeleting || b.isPublishing ? null : b.onDeleteSite,
              ),
            ]),
            if (notes.isNotEmpty) const SizedBox(height: 12),
            for (final note in notes)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(note, style: twText(12, color: dark ? Tw.amber400 : Tw.amber600)),
              ),
            // Sharing a draft would hand someone a link that goes nowhere.
            if (published) ShareSiteLinks(websiteUrl: b.websiteUrl, siteName: b.siteName, notify: notify),
          ]),
        ),
        SiteAddressCard(tempName: b.tempName, slug: b.slug, notify: notify, onUrlUpdated: onUrlUpdated),
        CustomDomainCard(websiteId: b.websiteId, websiteUrl: b.websiteUrl, notify: notify),
      ]),
    );
  }
}

/// The browser-address-bar box the address and the domain sit in.
BoxDecoration _shell(bool dark, {bool editing = false}) => BoxDecoration(
      color: editing ? (dark ? Tw.gray800 : Tw.white) : (dark ? Tw.gray800 : Tw.gray50),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: editing ? Tw.blue500 : (dark ? Tw.gray700 : Tw.gray200)),
    );

/// The scheme and the domain around the name; they give way to the name when
/// the text is unusually wide.
Widget _fixed(String text, TextStyle style, double max) => ConstrainedBox(
      constraints: BoxConstraints(maxWidth: max),
      child: Text(text, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: style),
    );

InputDecoration _bare(String hint) => InputDecoration(
      hintText: hint,
      hintStyle: twText(14, color: Tw.gray400),
      isDense: true,
      filled: false,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      disabledBorder: InputBorder.none,
      contentPadding: const EdgeInsets.symmetric(vertical: 4),
    );

/// builder-settings/SiteAddressCard.jsx: the public URL and the slug.
///
/// Only the name segment (`temp_name`) is shown and edited, with `https://` and
/// `.woxelosites.com` fixed around it: the endpoint builds the address itself.
/// `website_url` is never a fallback, because the API returns it joined without
/// the separator ("nexorawoxelosites.com").
class SiteAddressCard extends ConsumerStatefulWidget {
  const SiteAddressCard({
    super.key,
    required this.tempName,
    required this.slug,
    required this.notify,
    required this.onUrlUpdated,
  });

  final String tempName;
  final String slug;
  final SettingsNotify notify;

  /// Gets the full address.
  final ValueChanged<String> onUrlUpdated;

  @override
  ConsumerState<SiteAddressCard> createState() => _SiteAddressCardState();
}

class _SiteAddressCardState extends ConsumerState<SiteAddressCard> {
  final _draft = TextEditingController();
  bool _editing = false;
  bool _saving = false;
  String _error = '';

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  String get _name => toUrlName(widget.tempName);

  void _edit() => setState(() {
        _draft.text = _name;
        _error = '';
        _editing = true;
      });

  void _cancel() {
    if (_saving) return;
    setState(() {
      _editing = false;
      _error = '';
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final draft = _draft.text;
    final problem = validateUrlName(draft);
    if (problem.isNotEmpty) {
      setState(() => _error = problem);
      return;
    }
    if (toUrlName(draft) == _name) {
      _cancel();
      return;
    }
    if (widget.slug.isEmpty) {
      setState(() => _error = 'This site has no slug yet. Reload the project and try again.'.tr);
      return;
    }
    final (notify, onUrlUpdated) = (widget.notify, widget.onUrlUpdated);
    setState(() {
      _saving = true;
      _error = '';
    });
    try {
      final result = await ref.read(websiteSettingsApiProvider).updateAddress(slug: widget.slug, name: draft);
      onUrlUpdated(buildSiteUrl(result.name.isEmpty ? draft : result.name));
      notify(result.message);
      if (mounted) {
        setState(() {
          _saving = false;
          _editing = false;
        });
      }
    } catch (e) {
      final message = settingsErrorText(e, 'Failed to update the site address'.tr);
      notify(message, error: true);
      if (mounted) {
        setState(() {
          _saving = false;
          _error = message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final muted = twText(14, color: settingsMuted(context));
    final name = _name;
    Widget iconButton(IconData icon, String tooltip, VoidCallback? onTap) => TwButton(
          onTap: onTap,
          tooltip: tooltip,
          radius: 6,
          padding: const EdgeInsets.all(6),
          hoverColor: dark ? Tw.gray700 : Tw.gray100,
          child: Icon(icon, size: 14, color: settingsMuted(context)),
        );

    final Widget field;
    if (name.isEmpty) {
      field = Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
        ),
        child: Text('Your public URL appears here once the site is published.'.tr, style: muted),
      );
    } else if (_editing) {
      field = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CallbackShortcuts(
          // Esc leaves the field, not the whole drawer.
          bindings: {const SingleActivator(LogicalKeyboardKey.escape): _cancel},
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
            decoration: _shell(dark, editing: true),
            child: Row(children: [
              _fixed('https://', muted, 60),
              const SizedBox(width: 8),
              Expanded(
                child: Semantics(
                  label: 'Site address name'.tr,
                  child: TextField(
                    key: const ValueKey('site-address-name'),
                    controller: _draft,
                    autofocus: true,
                    readOnly: _saving,
                    onChanged: (_) => setState(() => _error = ''),
                    onSubmitted: (_) => unawaited(_save()),
                    onEditingComplete: () {},
                    style: twText(14, color: dark ? Tw.gray100 : Tw.gray800),
                    decoration: _bare('my-site'),
                  ),
                ),
              ),
              _fixed('.$siteDomain', muted, 130),
              const SizedBox(width: 8),
              TwButton(
                onTap: _saving ? null : () => unawaited(_save()),
                tooltip: 'Save address'.tr,
                radius: 6,
                padding: const EdgeInsets.all(6),
                color: Tw.primary600,
                hoverColor: Tw.primary700,
                child: _saving
                    ? const SpinIcon(size: 14, color: Tw.white)
                    : const Icon(LucideIcons.check, size: 14, color: Tw.white),
              ),
              const SizedBox(width: 8),
              iconButton(LucideIcons.x, 'Cancel'.tr, _saving ? null : _cancel),
            ]),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _error.isNotEmpty
              ? _error
              : 'Letters, numbers and hyphens only. Changing this changes where your site is reachable — old links will stop working.'.tr,
          style: twText(12, color: _error.isNotEmpty ? (dark ? Tw.red400 : Tw.red500) : settingsMuted(context)),
        ),
      ]);
    } else {
      field = Container(
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        decoration: _shell(dark),
        child: Row(children: [
          _fixed('https://', muted, 60),
          const SizedBox(width: 8),
          Expanded(
            child: Row(children: [
              Flexible(
                child: Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: twText(14, color: dark ? Tw.gray200 : Tw.gray700)),
              ),
              _fixed('.$siteDomain', muted, 130),
            ]),
          ),
          const SizedBox(width: 8),
          SettingsCopyButton(value: buildSiteUrl(name), label: 'public URL'.tr, bare: true),
          const SizedBox(width: 8),
          iconButton(LucideIcons.pencil, 'Edit site address'.tr, _edit),
        ]),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SettingsGroupTitle('Site address'.tr),
      SettingsLabel('Public URL'.tr),
      field,
      const SizedBox(height: 20),
      if (widget.slug.isNotEmpty) ...[
        SettingsLabel('Site slug'.tr),
        Row(children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: _shell(dark),
              child: SelectableText(widget.slug, style: _mono(12, dark ? Tw.gray300 : Tw.gray600)),
            ),
          ),
          const SizedBox(width: 8),
          SettingsCopyButton(value: widget.slug, label: 'site slug'.tr),
        ]),
        const SizedBox(height: 20),
      ],
    ]);
  }
}

TextStyle _mono(double size, Color color) => twText(size, color: color)
    .copyWith(fontFamily: 'monospace', fontFamilyFallback: const ['Consolas', 'Courier New']);

/// builder-settings/CustomDomainSection.jsx: the address the site answers on
/// today, and the three steps to connect another. There is no website picker:
/// the target is the site that is open.
class CustomDomainCard extends ConsumerStatefulWidget {
  const CustomDomainCard({super.key, required this.websiteId, required this.websiteUrl, required this.notify});

  /// The website item's id, not the project's.
  final Object? websiteId;
  final String websiteUrl;
  final SettingsNotify notify;

  @override
  ConsumerState<CustomDomainCard> createState() => _CustomDomainCardState();
}

class _CustomDomainCardState extends ConsumerState<CustomDomainCard> {
  final _domain = TextEditingController();
  bool _open = false;
  bool _connecting = false;
  String _error = '';
  String _connected = '';

  @override
  void dispose() {
    _domain.dispose();
    super.dispose();
  }

  String get _host =>
      widget.websiteUrl.trim().replaceFirst(RegExp(r'^https?://', caseSensitive: false), '').split('/').first;

  Future<void> _connect() async {
    if (_connecting) return;
    final problem = validateDomain(_domain.text);
    if (problem.isNotEmpty || !hasId(widget.websiteId)) {
      setState(() =>
          _error = problem.isNotEmpty ? problem : 'This site has no id yet. Reload the project and try again.'.tr);
      return;
    }
    final notify = widget.notify;
    setState(() {
      _connecting = true;
      _error = '';
    });
    try {
      final result = await ref
          .read(websiteSettingsApiProvider)
          .connectDomain(websiteId: widget.websiteId!, domain: _domain.text);
      notify(result.message);
      if (mounted) {
        setState(() {
          _connecting = false;
          _connected = result.domain;
          _domain.clear();
        });
      }
    } catch (e) {
      final message = settingsErrorText(e, 'Failed to connect domain'.tr);
      notify(message, error: true);
      if (mounted) {
        setState(() {
          _connecting = false;
          _error = message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final host = _host;
    final current = Row(children: [
      Icon(LucideIcons.globe, size: 16, color: settingsMuted(context)),
      const SizedBox(width: 8),
      Expanded(
        child: Text(host.isEmpty ? 'No public address yet'.tr : host,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: twText(14, color: host.isEmpty ? settingsMuted(context) : (dark ? Tw.gray200 : Tw.gray700))),
      ),
    ]);
    final toggle = TwButton(
      onTap: () => setState(() => _open = !_open),
      radius: 6,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      color: dark ? Tw.gray900 : Tw.white,
      hoverColor: dark ? Tw.gray800 : Tw.gray50,
      border: dark ? Tw.gray700 : Tw.gray200,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (!_open) ...[
          const Icon(LucideIcons.plus, size: 14, color: Tw.gray400),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(_open ? 'Cancel'.tr : 'Connect a custom domain'.tr,
              style: twText(12, weight: FontWeight.w600, color: dark ? Tw.gray200 : Tw.gray700)),
        ),
      ]),
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SettingsLabel('Domain'.tr),
      Container(
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        decoration: _shell(dark),
        // Side by side the domain in use, which is the point of this row,
        // would be cut off in the drawer's narrowest width.
        child: LayoutBuilder(
          builder: (context, box) => box.maxWidth < 420
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: current),
                  toggle,
                ])
              : Row(children: [Expanded(child: current), const SizedBox(width: 8), toggle]),
        ),
      ),
      if (_open) ...[const SizedBox(height: 12), _steps(dark)],
    ]);
  }

  Widget _steps(bool dark) {
    Widget step(String title, String text, double bottom) => Padding(
          padding: EdgeInsets.only(bottom: bottom),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
            const SizedBox(height: 4),
            Text(text, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 19.5)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: dark ? Tw.gray900.withValues(alpha: .4) : Tw.gray50.withValues(alpha: .4),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? Tw.gray800 : Tw.gray200),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        step(
          '1. Point your nameservers here'.tr,
          "At your registrar (GoDaddy, Namecheap, …), edit the domain's DNS settings and replace its nameservers with these two.".tr,
          12,
        ),
        for (final nameserver in woxeloNameservers)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
            decoration: BoxDecoration(
              color: dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: dark ? Tw.primary700 : Tw.primary100),
            ),
            child: Row(children: [
              Expanded(
                child: SelectableText(nameserver, style: _mono(12, dark ? Tw.primary300 : Tw.primary700)),
              ),
              const SizedBox(width: 8),
              SettingsCopyButton(value: nameserver, label: 'nameserver {name}'.trf({'name': nameserver})),
            ]),
          ),
        const SizedBox(height: 8),
        step(
          '2. Give DNS time to propagate'.tr,
          'Changes can take up to 48 hours, though they are usually much quicker.'.tr,
          16,
        ),
        step(
          '3. Connect the domain'.tr,
          'We detect the domain, link it to this site and install an SSL certificate automatically.'.tr,
          12,
        ),
        Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Domain name'.tr, style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700)),
          Text('without www — e.g. techie.com'.tr, style: twText(12, color: Tw.gray400)),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: dark ? Tw.gray800 : Tw.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
              ),
              child: Row(children: [
                const Icon(LucideIcons.globe, size: 16, color: Tw.gray400),
                const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    label: 'Custom domain'.tr,
                    child: TextField(
                      key: const ValueKey('custom-domain'),
                      controller: _domain,
                      readOnly: _connecting,
                      onChanged: (_) => setState(() => _error = ''),
                      onSubmitted: (_) => unawaited(_connect()),
                      onEditingComplete: () {},
                      style: twText(14, color: dark ? Tw.gray100 : Tw.gray800),
                      decoration: _bare('techie.com'),
                    ),
                  ),
                ),
              ]),
            ),
          ),
          const SizedBox(width: 8),
          SettingsButton(
            label: _connecting ? 'Connecting…'.tr : 'Connect domain'.tr,
            busy: _connecting,
            color: Tw.primary600,
            hoverColor: Tw.primary700,
            disabledOpacity: .4,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            onTap: _connecting || _domain.text.trim().isEmpty ? null : () => unawaited(_connect()),
          ),
        ]),
        if (_error.isNotEmpty) ...[
          const SizedBox(height: 12),
          SettingsCallout.error(_error, bottom: 0),
        ] else if (_connected.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: dark ? settingsGreen.bgDark : settingsGreen.bg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: dark ? settingsGreen.borderDark : settingsGreen.border),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(LucideIcons.circleCheck, size: 16, color: dark ? settingsGreen.dark : settingsGreen.light),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    // One sentence for translators; the domain goes where {domain} is.
                    for (final (i, part) in '{domain} is connected. It goes live once DNS propagates and the SSL '
                            'certificate is issued. Manage every connected domain from the Custom Domain page.'
                        .tr
                        .split('{domain}')
                        .indexed) ...[
                      if (i > 0) TextSpan(text: _connected, style: const TextStyle(fontWeight: FontWeight.w600)),
                      TextSpan(text: part),
                    ],
                  ]),
                  style: twText(12,
                      color: dark ? const Color(0xFFBBF7D0) : const Color(0xFF166534), lineHeight: 19.5),
                ),
              ),
            ]),
          ),
      ]),
    );
  }
}

// ── ShareSiteLinks.jsx ──────────────────────────────────────────────────────

class _Platform {
  const _Platform(this.label, this.color, this.mark, this.build);

  final String label;

  /// The brand's colour; null for X, whose near-black vanishes in dark mode.
  final Color? color;

  /// Simple Icons (CC0), 24×24.
  final String mark;

  /// Gets the already encoded url and title.
  final String Function(String url, String title) build;
}

final _platforms = [
  _Platform(
    'Facebook',
    const Color(0xFF1877F2),
    'M9.101 23.691v-7.98H6.627v-3.667h2.474v-1.58c0-4.085 1.848-5.978 5.858-5.978.401 0 .955.042 1.468.103a8.68 8.68 0 0 1 1.141.195v3.325a8.623 8.623 0 0 0-.653-.036 26.805 26.805 0 0 0-.733-.009c-.707 0-1.259.096-1.675.309a1.686 1.686 0 0 0-.679.622c-.258.42-.374.995-.374 1.752v1.297h3.919l-.386 2.103-.287 1.564h-3.246v8.245C19.396 23.238 24 18.179 24 12.044c0-6.627-5.373-12-12-12s-12 5.373-12 12c0 5.628 3.874 10.35 9.101 11.647Z',
    (url, _) => 'https://www.facebook.com/sharer/sharer.php?u=$url',
  ),
  _Platform(
    'LinkedIn',
    const Color(0xFF0A66C2),
    'M20.447 20.452h-3.554v-5.569c0-1.328-.027-3.037-1.852-3.037-1.853 0-2.136 1.445-2.136 2.939v5.667H9.351V9h3.414v1.561h.046c.477-.9 1.637-1.85 3.37-1.85 3.601 0 4.267 2.37 4.267 5.455v6.286zM5.337 7.433a2.062 2.062 0 0 1-2.063-2.065 2.064 2.064 0 1 1 2.063 2.065zm1.782 13.019H3.555V9h3.564v11.452zM22.225 0H1.771C.792 0 0 .774 0 1.729v20.542C0 23.227.792 24 1.771 24h20.451C23.2 24 24 23.227 24 22.271V1.729C24 .774 23.2 0 22.222 0h.003z',
    (url, _) => 'https://www.linkedin.com/sharing/share-offsite/?url=$url',
  ),
  _Platform(
    'X',
    null,
    'M18.901 1.153h3.68l-8.04 9.19L24 22.846h-7.406l-5.8-7.584-6.638 7.584H.474l8.6-9.83L0 1.154h7.594l5.243 6.932ZM17.61 20.644h2.039L6.486 3.24H4.298Z',
    (url, title) => 'https://twitter.com/intent/tweet?url=$url&text=$title',
  ),
  _Platform(
    'WhatsApp',
    const Color(0xFF25D366),
    'M17.472 14.382c-.297-.149-1.758-.867-2.03-.967-.273-.099-.471-.148-.67.15-.197.297-.767.966-.94 1.164-.173.199-.347.223-.644.075-.297-.149-1.255-.463-2.39-1.475-.883-.788-1.48-1.761-1.653-2.059-.173-.297-.018-.458.13-.606.134-.133.298-.347.446-.52.149-.174.198-.298.298-.497.099-.198.05-.371-.025-.52-.075-.149-.669-1.612-.916-2.207-.242-.579-.487-.5-.669-.51-.173-.008-.371-.01-.57-.01-.198 0-.52.074-.792.372-.272.297-1.04 1.016-1.04 2.479 0 1.462 1.065 2.875 1.213 3.074.149.198 2.096 3.2 5.077 4.487.709.306 1.262.489 1.694.625.712.227 1.36.195 1.871.118.571-.085 1.758-.719 2.006-1.413.248-.694.248-1.289.173-1.413-.074-.124-.272-.198-.57-.347m-5.421 7.403h-.004a9.87 9.87 0 0 1-5.031-1.378l-.361-.214-3.741.982.998-3.648-.235-.374a9.86 9.86 0 0 1-1.51-5.26c.001-5.45 4.436-9.884 9.888-9.884 2.64 0 5.122 1.03 6.988 2.898a9.825 9.825 0 0 1 2.893 6.994c-.003 5.45-4.437 9.884-9.885 9.884m8.413-18.297A11.815 11.815 0 0 0 12.05 0C5.495 0 .16 5.335.157 11.892c0 2.096.547 4.142 1.588 5.945L.057 24l6.305-1.654a11.882 11.882 0 0 0 5.683 1.448h.005c6.554 0 11.89-5.335 11.893-11.893A11.821 11.821 0 0 0 20.885 3.488',
    (url, title) => 'https://wa.me/?text=$title%20$url',
  ),
  _Platform(
    'Reddit',
    const Color(0xFFFF4500),
    'M12 0A12 12 0 0 0 0 12a12 12 0 0 0 12 12 12 12 0 0 0 12-12A12 12 0 0 0 12 0zm5.01 4.744c.688 0 1.25.561 1.25 1.249a1.25 1.25 0 0 1-2.498.056l-2.597-.547-.8 3.747c1.824.07 3.48.632 4.674 1.488.308-.309.73-.491 1.207-.491.968 0 1.754.786 1.754 1.754 0 .716-.435 1.333-1.01 1.614a3.111 3.111 0 0 1 .042.52c0 2.694-3.13 4.87-7.004 4.87-3.874 0-7.004-2.176-7.004-4.87 0-.183.015-.366.043-.534A1.748 1.748 0 0 1 4.028 12.9c0-.968.786-1.754 1.754-1.754.463 0 .898.196 1.207.49 1.207-.883 2.878-1.43 4.744-1.487l.885-4.182a.342.342 0 0 1 .14-.197.35.35 0 0 1 .238-.042l2.906.617a1.214 1.214 0 0 1 1.108-.701zM9.25 12C8.561 12 8 12.562 8 13.25c0 .687.561 1.248 1.25 1.248.687 0 1.248-.561 1.248-1.249 0-.688-.561-1.249-1.249-1.249zm5.5 0c-.687 0-1.248.561-1.248 1.25 0 .687.561 1.248 1.249 1.248.688 0 1.249-.561 1.249-1.249 0-.688-.562-1.249-1.25-1.249zm-5.466 3.99a.327.327 0 0 0-.231.094.33.33 0 0 0 0 .463c.842.842 2.484.913 2.961.913.477 0 2.105-.056 2.961-.913a.361.361 0 0 0 .029-.463.33.33 0 0 0-.464 0c-.547.533-1.684.73-2.512.73-.828 0-1.979-.196-2.512-.73a.326.326 0 0 0-.232-.095z',
    (url, title) => 'https://www.reddit.com/submit?url=$url&title=$title',
  ),
];

/// One share link per network (a plain URL opened in the browser) and Copy
/// link. Nothing is loaded from the networks.
class ShareSiteLinks extends ConsumerStatefulWidget {
  const ShareSiteLinks({super.key, required this.websiteUrl, required this.siteName, required this.notify});

  final String websiteUrl;
  final String siteName;
  final SettingsNotify notify;

  @override
  ConsumerState<ShareSiteLinks> createState() => _ShareSiteLinksState();
}

class _ShareSiteLinksState extends ConsumerState<ShareSiteLinks> {
  bool _copied = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// The stored value is often a bare host.
  String get _url {
    final url = widget.websiteUrl.trim();
    return url.isEmpty || RegExp(r'^https?://', caseSensitive: false).hasMatch(url) ? url : 'https://$url';
  }

  Future<void> _copy() async {
    try {
      await Clipboard.setData(ClipboardData(text: _url));
    } catch (_) {
      widget.notify('Could not copy the link.'.tr, error: true);
      return;
    }
    if (!mounted) return;
    setState(() => _copied = true);
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  void _share(_Platform p) {
    final title = widget.siteName.isEmpty ? 'Check out my new website' : 'Check out ${widget.siteName}';
    unawaited(ref.read(websiteShareOpenerProvider)(
        p.build(Uri.encodeComponent(_url), Uri.encodeComponent(title))));
  }

  @override
  Widget build(BuildContext context) {
    if (_url.isEmpty) return const SizedBox.shrink();
    final dark = context.isDark;
    final copyColor = _copied
        ? (dark ? settingsGreen.dark : const Color(0xFF15803D))
        : (dark ? Tw.gray400 : Tw.gray600);
    return Container(
      margin: const EdgeInsets.only(top: 20),
      padding: const EdgeInsets.only(top: 16),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: dark ? Tw.gray800 : Tw.gray200))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Sharing options'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final p in _platforms)
            TwButton(
              onTap: () => _share(p),
              tooltip: 'Share on {network}'.trf({'network': p.label}),
              width: 40,
              height: 40,
              alignment: Alignment.center,
              color: dark ? Tw.gray800 : Tw.white,
              border: dark ? Tw.gray700 : Tw.gray200,
              hoverColor: Color.alphaBlend(
                  (p.color ?? (dark ? Tw.gray100 : Tw.gray900)).withValues(alpha: .1), dark ? Tw.gray800 : Tw.white),
              child: SvgPicture.string(
                '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="${p.mark}"/></svg>',
                width: 18,
                height: 18,
                colorFilter: ColorFilter.mode(p.color ?? (dark ? Tw.gray100 : Tw.gray900), BlendMode.srcIn),
              ),
            ),
          TwButton(
            onTap: () => unawaited(_copy()),
            tooltip: _copied ? 'Link copied'.tr : 'Copy link'.tr,
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            color: _copied ? (dark ? settingsGreen.bgDark : settingsGreen.bg) : (dark ? Tw.gray800 : Tw.white),
            border: _copied
                ? (dark ? settingsGreen.borderDark : settingsGreen.border)
                : (dark ? Tw.gray700 : Tw.gray200),
            hoverColor: _copied ? null : (dark ? Tw.gray700 : Tw.gray50),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(_copied ? LucideIcons.check : LucideIcons.copy, size: 14, color: copyColor),
              const SizedBox(width: 6),
              Text(_copied ? 'Copied'.tr : 'Copy link'.tr, style: twText(12, weight: FontWeight.w500, color: copyColor)),
            ]),
          ),
        ]),
      ]),
    );
  }
}
