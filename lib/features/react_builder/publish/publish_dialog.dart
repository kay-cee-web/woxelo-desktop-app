import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/navigation/app_links.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, twText, showWoxeloDialog;
import '../builder_chrome.dart';
import '../react_builder_api.dart';
import 'publish_domains.dart';
import 'publish_widgets.dart';

/// ReactSitePublishModal.jsx
/// (weviy/src/app/(components)/react-site/ReactSitePublishModal.jsx): the React
/// builder's Publish dialog — the live address, publishing, and custom domains
/// in one place.
///
/// Apps (`panel.product == ReactProduct.app`) have a fixed address and no custom
/// domains (the web's `manageAddress={false}`), their own subtitle, and a link
/// to Build & Download ([onOpenBuilds]).
///
/// The record is read live from `panel.session`, so a publish or an address
/// save shows while the dialog stays open.
Future<void> showBuilderPublishDialog(
  BuildContext context, {
  required BuilderPanelContext panel,
  required bool Function() publishing,
  required Future<void> Function(bool publish) onChangePublished,
  VoidCallback? onOpenBuilds,
}) =>
    showWoxeloDialog<void>(
      context,
      barrierColor: const Color(0x80000000),
      builder: (_) => BuilderPublishDialog(
        panel: panel,
        publishing: publishing,
        onChangePublished: onChangePublished,
        onOpenBuilds: onOpenBuilds,
      ),
    );

class BuilderPublishDialog extends StatefulWidget {
  const BuilderPublishDialog({
    super.key,
    required this.panel,
    required this.publishing,
    required this.onChangePublished,
    this.onOpenBuilds,
  });

  final BuilderPanelContext panel;
  final bool Function() publishing;
  final Future<void> Function(bool publish) onChangePublished;
  final VoidCallback? onOpenBuilds;

  @override
  State<BuilderPublishDialog> createState() => _BuilderPublishDialogState();
}

class _BuilderPublishDialogState extends State<BuilderPublishDialog> {
  /// The builder's `publishing` flag lives in its own state, which does not
  /// rebuild this route; this covers the call made from here.
  bool _changing = false;
  late ReactSite _lastSite = widget.panel.site;

  BuilderPanelContext get _panel => widget.panel;
  bool get _isApp => _panel.product == ReactProduct.app;

  Future<void> _change(bool publish) async {
    setState(() => _changing = true);
    try {
      await widget.onChangePublished(publish);
    } finally {
      if (mounted) setState(() => _changing = false);
    }
  }

  void _close() => unawaited(Navigator.of(context).maybePop());

  /// The web's single `panel` state: opening Build & Download closes this.
  void _openBuilds() {
    Navigator.of(context).pop();
    widget.onOpenBuilds!();
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height - 32;
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
      child: Focus(
        autofocus: true,
        child: ListenableBuilder(
          listenable: _panel.session,
          builder: (context, _) {
            _lastSite = _panel.session.site ?? _lastSite;
            return ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 576, maxHeight: maxHeight < 200 ? 200 : maxHeight),
              child: _body(context, _lastSite),
            );
          },
        ),
      ),
    );
  }

  Widget _body(BuildContext context, ReactSite site) {
    final dark = context.isDark;
    final noun = _panel.noun;
    final product = _panel.product;
    final publishing = widget.publishing() || _changing;
    final subtitle = _isApp ? 'Publishing puts it live for the native app to load.'.tr : 'Choose where it lives and put it online.'.tr;
    final appUrl = '${site.raw['app_url'] ?? ''}';
    final liveUrl = site.liveUrl.isNotEmpty
        ? site.liveUrl
        : appUrl.isNotEmpty
        ? appUrl
        : (site.published && site.address.isNotEmpty ? 'https://${site.address}' : '');
    final address = site.address.isNotEmpty ? site.address : liveUrl.replaceFirst(RegExp(r'^https?://'), '');
    final hasChanges = !site.published || site.unpublishedChanges;
    final publishLabel = site.published ? 'Publish changes'.tr : 'Publish'.tr;
    // A build in progress doesn't block publishing: the backend decides, and its refusal is shown.
    final hint = !site.published
        ? product.pick(
            site: 'The website isn’t live until you publish it.'.tr,
            app: 'The app isn’t live until you publish it.'.tr,
            funnel: 'The funnel isn’t live until you publish it.'.tr,
          )
        : hasChanges
        ? 'You have changes that aren’t live yet.'.tr
        : product.pick(
            site: 'The live website matches the latest version.'.tr,
            app: 'The live app matches the latest version.'.tr,
            funnel: 'The live funnel matches the latest version.'.tr,
          );
    final title = product.pick(site: 'Publish your website'.tr, app: 'Publish your app'.tr, funnel: 'Publish your funnel'.tr);
    final (toneBorder, toneBg, dot) = !site.published
        ? (dark ? AppColors.darkBorder : Tw.gray200, dark ? Tw.gray800.withValues(alpha: .4) : Tw.gray50, Tw.gray400)
        : hasChanges
        ? (dark ? Tw.amber900.withValues(alpha: .5) : Tw.amber200, dark ? Tw.amber900.withValues(alpha: .1) : Tw.amber50, Tw.amber500)
        : (dark ? Tw.emerald900.withValues(alpha: .5) : const Color(0xFFA7F3D0), dark ? Tw.emerald900.withValues(alpha: .1) : Tw.emerald50, Tw.emerald500);
    final border = dark ? AppColors.darkBorder : Tw.gray200;

    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: title,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: dark ? AppColors.darkCard : Tw.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border),
          boxShadow: Tw.shadow2xl,
        ),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: twText(18, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
                ]),
              ),
              const SizedBox(width: 16),
              Semantics(
                button: true,
                label: 'Close'.tr,
                excludeSemantics: true,
                child: Hoverable(
                  tooltip: 'Close'.tr,
                  onTap: _close,
                  builder: (h) => Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: h ? (dark ? Tw.gray800 : Tw.gray100) : null,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(LucideIcons.x, size: 20, color: dark ? Tw.gray400 : Tw.gray500),
                  ),
                ),
              ),
            ]),
          ),

          // Body
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: toneBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: toneBorder),
                  ),
                  child: Row(children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: dark ? Tw.gray800 : Tw.white,
                        shape: BoxShape.circle,
                        boxShadow: Tw.shadowSm,
                      ),
                      child: Icon(LucideIcons.globe, size: 20, color: dark ? Tw.gray300 : Tw.gray500),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(site.published ? 'Live'.tr : 'Not published'.tr,
                                style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
                          ),
                        ]),
                        Tooltip(
                          message: address,
                          child: Text(address,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: twText(14, color: dark ? Tw.gray300 : Tw.gray600)),
                        ),
                      ]),
                    ),
                    if (liveUrl.isNotEmpty) ...[
                      const SizedBox(width: 12),
                      PublishCopyButton(text: liveUrl, label: 'Copy the live address'.tr),
                      const SizedBox(width: 8),
                      PublishOutlineButton(
                        icon: LucideIcons.externalLink,
                        label: 'Visit'.tr,
                        tooltip: product.pick(site: 'Open the live website'.tr, app: 'Open the live app'.tr, funnel: 'Open the live funnel'.tr),
                        onTap: () => unawaited(AppLinks.openExternal(liveUrl)),
                      ),
                    ],
                  ]),
                ),
                if (widget.onOpenBuilds != null) ...[
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Publishing makes this version the one your Android and iOS apps load. After the first build, every update reaches installed apps right away — no store review needed.'.tr,
                      style: twText(13, color: dark ? AppColors.primary200 : Tw.primary700, lineHeight: 19.5),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Semantics(
                      button: true,
                      label: 'Go to Build & Download →'.tr,
                      excludeSemantics: true,
                      child: Hoverable(
                        onTap: _openBuilds,
                        builder: (h) => Container(
                          height: 32,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: h ? (dark ? Tw.gray700 : Tw.gray50) : (dark ? Tw.gray800 : Tw.white),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: dark ? Tw.gray600 : Tw.gray300),
                            boxShadow: Tw.shadowSm,
                          ),
                          child: Text('Go to Build & Download →'.tr,
                              style: twText(13, weight: FontWeight.w700, color: dark ? Tw.gray200 : Tw.gray800)),
                        ),
                      ),
                    ),
                  ),
                ],
                if (!_isApp) ...[
                  const SizedBox(height: 24),
                  _AddressForm(panel: _panel, site: site),
                  const SizedBox(height: 24),
                  PublishDomainsSection(api: _panel.api, noun: noun, slug: _panel.slug, notify: _panel.notify),
                ],
              ]),
            ),
          ),

          // Footer
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            decoration: BoxDecoration(
              color: dark ? Tw.gray800.withValues(alpha: .3) : Tw.gray50,
              border: Border(top: BorderSide(color: border)),
            ),
            child: Row(children: [
              Expanded(child: Text(hint, style: publishHelp(context))),
              const SizedBox(width: 12),
              if (site.published) ...[
                _UnpublishButton(onTap: publishing ? null : () => unawaited(_change(false))),
                const SizedBox(width: 8),
              ],
              // Always open, even when it looks up to date: the backend decides, and its answer is toasted.
              PublishPrimaryButton(
                label: publishLabel,
                icon: LucideIcons.cloudUpload,
                spinning: publishing,
                onTap: publishing ? null : () => unawaited(_change(true)),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// The red outline Unpublish button.
class _UnpublishButton extends StatelessWidget {
  const _UnpublishButton({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: 'Unpublish'.tr,
      excludeSemantics: true,
      child: Opacity(
        opacity: enabled ? 1 : .6,
        child: Hoverable(
          onTap: onTap,
          builder: (h) => AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: enabled && h ? (dark ? Tw.red900.withValues(alpha: .2) : Tw.red50) : (dark ? null : Tw.white),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: dark ? Tw.red800 : Tw.red300),
              boxShadow: Tw.shadowSm,
            ),
            child: Text('Unpublish'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.red400 : Tw.red600)),
          ),
        ),
      ),
    );
  }
}

/// AddressForm: the free subdomain on Woxelo's own domain.
class _AddressForm extends StatefulWidget {
  const _AddressForm({required this.panel, required this.site});

  final BuilderPanelContext panel;
  final ReactSite site;

  @override
  State<_AddressForm> createState() => _AddressFormState();
}

class _AddressFormState extends State<_AddressForm> {
  late final _subdomain = TextEditingController(text: _current);
  final _focus = FocusNode();
  bool _saving = false;

  List<String> get _parts => widget.site.address.split('.');
  String get _current => _parts.first;
  String get _rest => _parts.skip(1).join('.');
  String get _next => _subdomain.text.trim().toLowerCase();

  @override
  void initState() {
    super.initState();
    _subdomain.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _subdomain.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool get _canSave => !_saving && _next.isNotEmpty && _next != _current;

  Future<void> _save() async {
    if (!_canSave) return;
    setState(() => _saving = true);
    try {
      final reply = await widget.panel.api.saveAddress(widget.panel.slug, _next);
      widget.panel.onSaved(reply.site);
      if (mounted) showToast(context, reply.message ?? 'Address updated.'.tr);
    } catch (error) {
      widget.panel.notify(publishErrorMessage(error, 'Could not change the address.'.tr));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final heading = widget.panel.product.pick(site: 'Website address'.tr, app: 'App address'.tr, funnel: 'Funnel address'.tr);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(heading, style: publishHeading(context)),
      const SizedBox(height: 2),
      Text('Free address on Woxelo. Use 3–42 letters, numbers or single dashes, starting with a letter.'.tr,
          style: publishHelp(context)),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(
          child: PublishFieldFrame(
            focusNode: _focus,
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: Center(
                  child: PublishInput(
                    controller: _subdomain,
                    focusNode: _focus,
                    semanticLabel: heading,
                    onSubmitted: () => unawaited(_save()),
                  ),
                ),
              ),
              Container(
                constraints: const BoxConstraints(maxWidth: 260),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: dark ? Tw.gray800 : Tw.gray100,
                  border: Border(left: BorderSide(color: dark ? Tw.gray600 : Tw.gray300)),
                ),
                child: Text('.$_rest',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray600)),
              ),
            ]),
          ),
        ),
        const SizedBox(width: 8),
        PublishPrimaryButton(
          label: 'Save'.tr,
          spinning: _saving,
          onTap: _canSave ? () => unawaited(_save()) : null,
        ),
      ]),
    ]);
  }
}
