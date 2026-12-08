import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/navigation/app_links.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, twText, showConfirmDialog;
import '../react_builder_api.dart';
import 'publish_widgets.dart';

/// The custom-domain half of ReactSitePublishModal.jsx
/// (weviy/src/app/(components)/react-site/ReactSitePublishModal.jsx):
/// DomainsSection and DomainSetup.
///
/// A domain connects through a CNAME record. Root domains (example.com) are
/// refused by the backend for now, because they need nameservers, which aren't
/// built yet. A connected domain hasn't been seen, so its status word is matched
/// loosely.

/// isDomainConnected.
bool isDomainConnected(Map? entry) => RegExp('connected|active', caseSensitive: false).hasMatch('${entry?['status'] ?? ''}');

/// toHostname: "https://Shop.Example.com/x" → "shop.example.com".
String toHostname(String input) =>
    input.trim().toLowerCase().replaceFirst(RegExp(r'^https?://'), '').replaceFirst(RegExp(r'[/?#].*$'), '');

/// recordNameOf: the CNAME's name at a DNS host, "shop" for shop.example.com or
/// shop.example.co.uk.
String recordNameOf(String domain) {
  final labels = domain.split('.');
  final secondLevelSuffix = labels.length > 2 &&
      labels.last.length == 2 &&
      RegExp(r'^(co|com|org|net|ac|gov|edu)$').hasMatch(labels[labels.length - 2]);
  final keep = labels.length - (secondLevelSuffix ? 3 : 2);
  final name = keep > 0 ? labels.sublist(0, keep).join('.') : '';
  return name.isEmpty ? domain : name;
}

/// DomainsSection: the list with its allocation, the add form and, before the
/// first domain, where its CNAME will point.
class PublishDomainsSection extends StatefulWidget {
  const PublishDomainsSection({super.key, required this.api, required this.noun, required this.slug, required this.notify});

  final ReactBuilderApi api;
  final String noun;
  final String slug;
  final void Function(String message) notify;

  @override
  State<PublishDomainsSection> createState() => _PublishDomainsSectionState();
}

class _PublishDomainsSectionState extends State<PublishDomainsSection> {
  Map<String, dynamic>? _state;
  final _input = TextEditingController();
  final _focus = FocusNode();
  String _busy = '';

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
    unawaited(_load());
  }

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final next = await widget.api.domains(widget.slug);
      if (mounted) setState(() => _state = next);
    } catch (error) {
      if (!mounted) return;
      setState(() => _state ??= {'domains': <Object>[]});
      widget.notify(publishErrorMessage(error, 'Could not load the domains.'.tr));
    }
  }

  /// Runs a change; a reply with `domains` replaces the list, else it reloads.
  Future<bool> _run(
    String key,
    Future<Map<String, dynamic>> Function() action,
    String fallback, [
    void Function(Map<String, dynamic> result)? showMessage,
  ]) async {
    setState(() => _busy = key);
    try {
      final result = await action();
      if (!mounted) return true;
      if (result['domains'] is List) {
        setState(() => _state = result);
      } else {
        await _load();
      }
      if (mounted && result['message'] != null && '${result['message']}'.isNotEmpty) {
        (showMessage ?? (r) => showToast(context, '${r['message']}'))(result);
      }
      return true;
    } catch (error) {
      if (mounted) widget.notify(publishErrorMessage(error, fallback));
      return false;
    } finally {
      if (mounted) setState(() => _busy = '');
    }
  }

  Future<void> _add() async {
    if (_busy.isNotEmpty || _full || _input.text.trim().isEmpty) return;
    final added = await _run('add', () => widget.api.addDomain(widget.slug, toHostname(_input.text)), 'Could not add the domain.'.tr);
    if (added && mounted) _input.clear();
  }

  /// A check that finds the domain not ready yet still answers `status: true`;
  /// its message is shown either way (the web's success or info toast).
  Future<void> _verify(Map entry) => _run(
    'verify:${entry['id']}',
    () => widget.api.verifyDomain(widget.slug, entry['id'] as Object),
    'Could not check the domain.'.tr,
  );

  Future<void> _remove(Map entry) async {
    final id = entry['id'] as Object;
    await showConfirmDialog(
      context,
      title: 'Remove this domain?'.tr,
      message: widget.api.product
          .pick(
            site: 'The website stops answering on {domain}.'.tr,
            app: 'The app stops answering on {domain}.'.tr,
            funnel: 'The funnel stops answering on {domain}.'.tr,
          )
          .replaceAll('{domain}', '${entry['domain']}'),
      confirmLabel: 'Remove'.tr,
      onConfirm: () async {
        await _run('remove:$id', () => widget.api.removeDomain(widget.slug, id), 'Could not remove the domain.'.tr);
      },
    );
  }

  List<Map> get _domains =>
      _state?['domains'] is List ? (_state!['domains'] as List).whereType<Map>().toList() : const [];
  num? get _allocation => _state?['allocation'] as num?;
  num get _used => (_state?['used'] as num?) ?? _domains.length;
  bool get _full => _allocation != null && _used >= _allocation!;
  String get _target => '${_state?['cname_target'] ?? ''}';

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final domains = _domains;
    final busy = _busy.isNotEmpty;
    return Container(
      padding: const EdgeInsets.only(top: 24),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray200))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text('Custom domains'.tr, style: publishHeading(context))),
          if (_allocation != null) ...[
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              decoration: BoxDecoration(color: dark ? Tw.gray800 : Tw.gray100, borderRadius: BorderRadius.circular(999)),
              child: Text('{used} of {allocation} used'.trf({'used': _used, 'allocation': _allocation}),
                  style: twText(12, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray600)),
            ),
          ],
        ]),
        const SizedBox(height: 2),
        Text('Use a subdomain of a domain you own, like www or shop. Root domains are coming soon.'.tr, style: publishHelp(context)),
        const SizedBox(height: 8),
        if (domains.isNotEmpty) ...[
          for (final entry in domains) ...[
            _DomainRow(
              entry: entry,
              target: _target,
              busy: _busy,
              onVerify: busy ? null : () => unawaited(_verify(entry)),
              onRemove: busy ? null : () => unawaited(_remove(entry)),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 4),
        ],
        Row(children: [
          Expanded(
            child: PublishFieldFrame(
              focusNode: _focus,
              disabled: _full,
              child: PublishInput(
                controller: _input,
                focusNode: _focus,
                enabled: !_full,
                hint: 'www.yourdomain.com or shop.yourdomain.com'.tr,
                semanticLabel: 'Custom domain'.tr,
                onSubmitted: () => unawaited(_add()),
              ),
            ),
          ),
          const SizedBox(width: 8),
          PublishPrimaryButton(
            label: 'Add'.tr,
            icon: LucideIcons.plus,
            spinning: _busy == 'add',
            onTap: busy || _full ? null : () => unawaited(_add()),
          ),
        ]),
        if (_target.isNotEmpty && domains.isEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: dark ? Tw.gray800.withValues(alpha: .6) : Tw.gray50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
            ),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text("Your domain's CNAME record will point to".tr, style: publishHelp(context)),
                  SelectableText(_target, style: publishMono(context, 14)),
                ]),
              ),
              const SizedBox(width: 12),
              PublishCopyButton(text: _target, label: 'Copy the record target'.tr),
            ]),
          ),
        ],
      ]),
    );
  }
}

class _DomainRow extends StatelessWidget {
  const _DomainRow({required this.entry, required this.target, required this.busy, required this.onVerify, required this.onRemove});

  final Map entry;
  final String target;
  final String busy;
  final VoidCallback? onVerify;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final connected = isDomainConnected(entry);
    final domain = '${entry['domain'] ?? ''}';
    final url = '${entry['url'] ?? ''}'.isNotEmpty ? '${entry['url']}' : 'https://$domain';
    final status = '${entry['status'] ?? ''}';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Hoverable(
                onTap: () => unawaited(AppLinks.openExternal(url)),
                builder: (h) => Text(
                  domain,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: twText(14,
                      weight: FontWeight.w500,
                      color: dark ? Tw.white : Tw.gray900,
                      decoration: h ? TextDecoration.underline : null),
                ),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: connected
                      ? (dark ? Tw.emerald900.withValues(alpha: .4) : const Color(0xFFD1FAE5))
                      : (dark ? Tw.amber900.withValues(alpha: .4) : const Color(0xFFFEF3C7)),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  status.isEmpty ? 'Unknown'.tr : '${status[0].toUpperCase()}${status.substring(1)}',
                  style: twText(12,
                      weight: FontWeight.w500,
                      color: connected ? (dark ? Tw.emerald300 : Tw.emerald700) : (dark ? Tw.amber300 : Tw.amber700)),
                ),
              ),
            ]),
          ),
          if (!connected) ...[
            const SizedBox(width: 8),
            PublishOutlineButton(
              label: 'Check'.tr,
              icon: LucideIcons.refreshCw,
              spinning: busy == 'verify:${entry['id']}',
              onTap: onVerify,
            ),
          ],
          const SizedBox(width: 8),
          PublishOutlineButton(
            icon: LucideIcons.trash2,
            iconSize: 16,
            danger: true,
            semanticLabel: 'Remove {domain}'.trf({'domain': domain}),
            onTap: onRemove,
          ),
        ]),
        if (!connected && target.isNotEmpty) _DomainSetup(entry: entry, target: target),
      ]),
    );
  }
}

/// DomainSetup: what to add at the DNS host, and what the last check found.
class _DomainSetup extends StatelessWidget {
  const _DomainSetup({required this.entry, required this.target});

  final Map entry;
  final String target;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final details = entry['details'];
    final errors = details is Map && details['errors'] is List ? [for (final e in details['errors'] as List) '$e'] : const <String>[];
    final name = recordNameOf('${entry['domain'] ?? ''}');
    final term = twText(12, color: dark ? Tw.gray400 : Tw.gray500);
    final value = publishMono(context, 12);
    TableRow row(String label, Widget data, [Widget? copy]) => TableRow(children: [
      Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Text(label, style: term)),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3), child: data),
      copy ?? const SizedBox.shrink(),
    ]);
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray200))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('At the company you bought the domain from, add this DNS record:'.tr, style: publishHelp(context)),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: dark ? Tw.gray800.withValues(alpha: .6) : Tw.gray50,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Table(
            columnWidths: const {0: IntrinsicColumnWidth(), 1: FlexColumnWidth(), 2: IntrinsicColumnWidth()},
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: [
              row('Type'.tr, Text('CNAME', style: value)),
              row('Name'.tr, SelectableText(name, style: value), PublishCopyButton(text: name, label: 'Copy the record name'.tr)),
              row('Value'.tr, SelectableText(target, style: value), PublishCopyButton(text: target, label: 'Copy the record value'.tr)),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text('If your domain is on Cloudflare, set this record to DNS only (grey cloud).'.tr, style: publishHelp(context)),
        for (final error in errors) ...[
          const SizedBox(height: 8),
          Text(error, style: twText(12, color: dark ? Tw.amber400 : Tw.amber700)),
        ],
      ]),
    );
  }
}
