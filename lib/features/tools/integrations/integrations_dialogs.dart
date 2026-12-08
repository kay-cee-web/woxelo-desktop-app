import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/navigation/app_links.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, twText;
import 'integrations_api.dart';
import 'integrations_catalog.dart';
import 'integrations_widgets.dart';

/// What a dialog hands back for the page to toast once it has closed.
typedef DialogOutcome = ({String message, bool error});

String _errorMessage(Object e, String fallback) =>
    e is ApiException && e.message.trim().isNotEmpty ? e.message : fallback;

// ── Connect / Configure Modal ────────────────────────────────────────────────

/// Resolves to the success toast, or null when dismissed. Failures are
/// toasted inside the dialog, which stays open (as on the web).
Future<DialogOutcome?> showConnectIntegrationDialog(BuildContext context, IntegrationService svc) =>
    showIntegrationDialog<DialogOutcome>(context, builder: (_) => ConnectIntegrationDialog(svc: svc));

class ConnectIntegrationDialog extends ConsumerStatefulWidget {
  const ConnectIntegrationDialog({super.key, required this.svc});

  final IntegrationService svc;

  @override
  ConsumerState<ConnectIntegrationDialog> createState() => _ConnectIntegrationDialogState();
}

class _ConnectIntegrationDialogState extends ConsumerState<ConnectIntegrationDialog> {
  /// formData: only the fields the user has touched, as on the web.
  final _form = <String, String>{};
  Map<String, String> _errors = {};
  bool _submitting = false;

  IntegrationService get _svc => widget.svc;

  void _set(String name, String value) => setState(() {
        _form[name] = value;
        _errors = {..._errors, name: ''};
      });

  void _close() {
    if (!_submitting) Navigator.of(context).maybePop();
  }

  bool _validate() {
    final errs = <String, String>{};
    for (final f in _svc.fields) {
      if (f.required && (_form[f.name]?.trim() ?? '').isEmpty) errs[f.name] = '{field} is required'.trf({'field': f.label.tr});
    }
    setState(() => _errors = errs);
    return errs.isEmpty;
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!_validate()) return;
    setState(() => _submitting = true);
    setIntegrationDialogBusy(context, true);
    try {
      await ref.read(integrationsProvider.notifier).connect(_svc, Map.of(_form));
      if (!mounted) return;
      setIntegrationDialogBusy(context, false);
      Navigator.of(context).pop((message: '{name} connected.'.trf({'name': _svc.title.tr}), error: false));
      return;
    } catch (e) {
      if (mounted) showToast(context, _errorMessage(e, 'Could not connect {name}.'.trf({'name': _svc.title.tr})), error: true);
    }
    if (!mounted) return;
    setIntegrationDialogBusy(context, false);
    setState(() => _submitting = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = IntTone(context);
    final maxHeight = MediaQuery.sizeOf(context).height * .9;
    return Container(
      width: 512,
      constraints: BoxConstraints(maxHeight: maxHeight),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.border),
        boxShadow: Tw.shadow2xl,
      ),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.border))),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Configure {name}'.trf({'name': _svc.title.tr}), style: twText(16, weight: FontWeight.w700, color: t.bold)),
                  const SizedBox(height: 2),
                  Text('/{id} · integration setup'.trf({'id': _svc.id}), style: arbText(11, color: t.text, mono: true)),
                ]),
              ),
              const SizedBox(width: 12),
              ModalCloseButton(onTap: _close, disabled: _submitting),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (_svc.notice != null) _Notice(notice: _svc.notice!),
              Container(
                margin: const EdgeInsets.only(bottom: 20),
                padding: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.border))),
                child: Text('This connection is shared by every project in this workspace.'.tr,
                    style: twText(12, color: t.text)),
              ),
              for (final (i, f) in _svc.fields.indexed) _fieldBlock(f, t, autofocus: i == 0),
              Row(children: [
                Expanded(child: ModalButton(label: 'Cancel'.tr, onTap: _close, disabled: _submitting)),
                const SizedBox(width: 12),
                Expanded(
                  child: ModalButton(
                    label: 'Save Integration'.tr,
                    busyLabel: 'Saving…'.tr,
                    busy: _submitting,
                    disabled: _submitting,
                    disabledOpacity: .6,
                    primary: Tw.primary600,
                    primaryHover: Tw.primary700,
                    onTap: _submit,
                  ),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _fieldBlock(IntegrationField f, IntTone t, {required bool autofocus}) {
    final error = _errors[f.name] ?? '';
    final hasError = error.isNotEmpty;
    final value = _form[f.name] ?? '';
    final Widget control = switch (f.kind) {
      FieldKind.select => IntegrationSelect(
          field: f,
          value: value,
          error: hasError,
          enabled: !_submitting,
          onChanged: (v) => _set(f.name, v),
        ),
      FieldKind.date => IntegrationDateInput(
          value: value,
          error: hasError,
          enabled: !_submitting,
          onChanged: (v) => _set(f.name, v),
        ),
      _ => IntegrationInput(
          field: f,
          value: value,
          error: hasError,
          enabled: !_submitting,
          autofocus: autofocus,
          onChanged: (v) => _set(f.name, v),
          onSubmitted: _submit,
        ),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text.rich(TextSpan(
            style: twText(12, weight: FontWeight.w600, color: t.text).copyWith(letterSpacing: .6),
            children: [
              TextSpan(text: '${f.label.tr.toUpperCase()} '),
              if (f.required) const TextSpan(text: '*', style: TextStyle(color: Tw.red500)),
            ],
          )),
        ),
        control,
        if (f.hint != null && !hasError)
          Padding(padding: const EdgeInsets.only(top: 4), child: Text(f.hint!.tr, style: arbText(11, color: t.text))),
        if (hasError)
          Padding(padding: const EdgeInsets.only(top: 4), child: Text(error, style: twText(12, color: Tw.red500))),
      ]),
    );
  }
}

/// "Where the key comes from": `mb-5 flex items-start gap-2 rounded-lg border
/// bg-light-bg px-3 py-2.5` with an Info icon and the console link.
class _Notice extends StatelessWidget {
  const _Notice({required this.notice});

  final IntegrationNotice notice;

  @override
  Widget build(BuildContext context) {
    final t = IntTone(context);
    final style = twText(12, color: t.text);
    // The translated sentence, split where the link goes.
    final parts = notice.text.tr.split('{link}');
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: t.bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: t.border),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 2), child: Icon(LucideIcons.info, size: 14, color: t.text)),
        const SizedBox(width: 8),
        Expanded(
          child: Text.rich(TextSpan(style: style, children: [
            TextSpan(text: parts.first),
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: Hoverable(
                tooltip: notice.href,
                onTap: () => AppLinks.openExternal(notice.href),
                builder: (hover) => Text(notice.linkLabel,
                    style: twText(12,
                        weight: FontWeight.w500,
                        color: Tw.primary600,
                        decoration: hover ? TextDecoration.none : TextDecoration.underline)),
              ),
            ),
            if (parts.length > 1) TextSpan(text: parts.sublist(1).join()),
          ])),
        ),
      ]),
    );
  }
}

// ── Disconnect Confirmation Modal ────────────────────────────────────────────

/// Resolves to the toast to show (success or failure), or null when
/// dismissed or there was nothing to delete.
Future<DialogOutcome?> showDisconnectIntegrationDialog(BuildContext context, IntegrationService svc) =>
    showIntegrationDialog<DialogOutcome>(context, builder: (_) => DisconnectIntegrationDialog(svc: svc));

class DisconnectIntegrationDialog extends ConsumerStatefulWidget {
  const DisconnectIntegrationDialog({super.key, required this.svc});

  final IntegrationService svc;

  @override
  ConsumerState<DisconnectIntegrationDialog> createState() => _DisconnectIntegrationDialogState();
}

class _DisconnectIntegrationDialogState extends ConsumerState<DisconnectIntegrationDialog> {
  bool _disconnecting = false;

  void _close() {
    if (!_disconnecting) Navigator.of(context).maybePop();
  }

  Future<void> _confirm() async {
    if (_disconnecting) return;
    final svc = widget.svc;
    setState(() => _disconnecting = true);
    setIntegrationDialogBusy(context, true);
    DialogOutcome? outcome;
    try {
      final deleted = await ref.read(integrationsProvider.notifier).disconnect(svc);
      if (deleted) outcome = (message: '{name} disconnected.'.trf({'name': svc.title.tr}), error: false);
    } catch (e) {
      outcome = (message: _errorMessage(e, 'Could not disconnect {name}.'.trf({'name': svc.title.tr})), error: true);
    }
    if (!mounted) return;
    setIntegrationDialogBusy(context, false);
    Navigator.of(context).pop(outcome);
  }

  @override
  Widget build(BuildContext context) {
    final t = IntTone(context);
    final svc = widget.svc;
    final dark = t.dark;
    // One sentence for translators; the bold service name goes where {name} is.
    final warning = 'This will remove the {name} integration and revoke all associated credentials. '
            'Any active workflows using this connection may stop working.'
        .tr
        .split('{name}');
    return Container(
      width: 384,
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.border),
        boxShadow: Tw.shadow2xl,
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Header
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
          child: Row(children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: dark ? Tw.red900.withValues(alpha: .2) : Tw.red50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: dark ? Tw.red800 : kRed100),
              ),
              child: const Icon(LucideIcons.triangleAlert, size: 17, color: Tw.red500),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text('Disconnect Integration'.tr, style: twText(14, weight: FontWeight.w700, color: t.bold))),
            ModalCloseButton(onTap: _close, iconSize: 15, disabled: _disconnecting, dimWhenDisabled: true),
          ]),
        ),
        Container(height: 1, color: t.border),
        // Body
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: t.bg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: t.border),
              ),
              child: Row(children: [
                IntegrationLogo(svc: svc, size: 36, radius: 8, iconSize: 17),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(svc.title.tr, style: twText(14, lineHeight: 14, weight: FontWeight.w600, color: t.bold)),
                    const SizedBox(height: 2),
                    Text('/${svc.id}', style: arbText(11, color: t.text, mono: true)),
                  ]),
                ),
                const SizedBox(width: 12),
                const ActiveBadge(),
              ]),
            ),
            Text.rich(TextSpan(
              style: twText(14, lineHeight: 22.75, color: t.text),
              children: [
                TextSpan(text: warning.first),
                TextSpan(text: svc.title.tr, style: TextStyle(fontWeight: FontWeight.w600, color: t.bold)),
                if (warning.length > 1) TextSpan(text: warning.sublist(1).join()),
              ],
            )),
          ]),
        ),
        // Actions
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Row(children: [
            Expanded(
              child: ModalButton(label: 'Cancel'.tr, onTap: _close, disabled: _disconnecting, disabledOpacity: .5),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ModalButton(
                label: 'Yes, Disconnect'.tr,
                busyLabel: 'Disconnecting…'.tr,
                busy: _disconnecting,
                disabled: _disconnecting,
                disabledOpacity: .6,
                primary: Tw.red500,
                primaryHover: Tw.red600,
                onTap: _confirm,
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}
