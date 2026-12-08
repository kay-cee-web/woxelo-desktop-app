import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart' show showToast;
import '../../projects/widgets/react_project_card.dart' show Tw, TwSelect, showConfirmDialog, twText;
import '../builder_chrome.dart';
import 'panel_shared.dart';

/// One payment provider the owner can connect (ReactPaymentsPanel.jsx PROVIDERS).
class PaymentProvider {
  const PaymentProvider({
    required this.id,
    required this.label,
    required this.detail,
    required this.tone,
    required this.keys,
    required this.help,
    this.modes,
  });

  final String id;
  final String label;
  final String detail;
  final Color tone;

  /// (key, label) of each secret it needs.
  final List<(String, String)> keys;

  /// (value, label), when it has a live/sandbox switch.
  final List<(String, String)>? modes;
  final String help;
}

const paymentProviders = [
  PaymentProvider(
    id: 'stripe',
    label: 'Stripe',
    detail: /*tr*/ 'Cards, Apple Pay, Google Pay',
    tone: Color(0xFF4F46E5), // bg-indigo-600
    keys: [('secret_key', /*tr*/ 'Secret key')],
    help: /*tr*/ 'Stripe Dashboard → Developers → API keys → Secret key.',
  ),
  PaymentProvider(
    id: 'paypal',
    label: 'PayPal',
    detail: /*tr*/ 'PayPal balance and cards',
    tone: Color(0xFF1E40AF), // bg-blue-800
    keys: [('client_id', /*tr*/ 'Client ID'), ('secret', /*tr*/ 'Secret')],
    modes: [('live', /*tr*/ 'Live'), ('sandbox', /*tr*/ 'Sandbox (testing)')],
    help: /*tr*/ 'developer.paypal.com → Apps & Credentials → your app.',
  ),
  PaymentProvider(
    id: 'paystack',
    label: 'Paystack',
    detail: /*tr*/ 'Cards, bank, USSD, mobile money',
    tone: Color(0xFF0284C7), // bg-sky-600
    keys: [('secret_key', /*tr*/ 'Secret key')],
    help: /*tr*/ 'Paystack Dashboard → Settings → API Keys & Webhooks.',
  ),
];

/// react-site/ReactPaymentsPanel.jsx: the owner connects their own Stripe,
/// PayPal or Paystack, so customers pay straight into their account.
///
/// Each provider saves on its own. `PUT /payments` only changes what it's
/// sent, and the backend never sends a saved key back, only a `key_hint`. An
/// empty key isn't sent, so the saved one stays.
class ReactPaymentsPanel extends StatefulWidget {
  const ReactPaymentsPanel({super.key, required this.panel});

  final BuilderPanelContext panel;

  @override
  State<ReactPaymentsPanel> createState() => _ReactPaymentsPanelState();
}

class _ReactPaymentsPanelState extends State<ReactPaymentsPanel> {
  Map<String, dynamic>? _state;
  String _loadError = '';
  Map<String, List<String>> _errors = {};
  bool _saving = false;
  final _currency = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _currency.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final panel = widget.panel;
    setState(() {
      _loadError = '';
      _state = null;
    });
    try {
      final next = await panel.api.payments(panel.slug);
      if (!mounted) return;
      setState(() {
        _state = next;
        _currency.text = next['currency'] == null ? '' : '${next['currency']}';
      });
    } catch (e) {
      final message = panelErrorMessage(e, 'Could not load the payment settings.'.tr);
      if (!mounted) return;
      setState(() => _loadError = message);
      panel.notify(message);
    }
  }

  /// Whether it saved.
  Future<bool> _save(Map<String, dynamic> body, String fallback) async {
    final panel = widget.panel;
    setState(() {
      _saving = true;
      _errors = {};
    });
    try {
      final next = await panel.api.savePayments(panel.slug, body);
      if (!mounted) return true;
      setState(() {
        _state = next;
        if ((next['currency'] ?? '') != '') _currency.text = '${next['currency']}';
      });
      final message = next['message'];
      showToast(context, message is String && message.isNotEmpty ? message : fallback);
      return true;
    } catch (e) {
      if (mounted) setState(() => _errors = panelFieldErrors(e));
      panel.notify(panelErrorMessage(e, 'Could not save the payment settings.'.tr));
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _disconnect(PaymentProvider provider) async {
    await showConfirmDialog(
      context,
      title: 'Disconnect {provider}?'.trf({'provider': provider.label}),
      message: "Customers won't see {provider} at checkout.".trf({'provider': provider.label}),
      confirmLabel: 'Disconnect'.tr,
      onConfirm: () async {
        await _save({provider.id: {'remove': true}}, '{provider} disconnected.'.trf({'provider': provider.label}));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final muted = dark ? Tw.gray400 : Tw.gray500;

    if (_loadError.isNotEmpty) {
      return PanelBody(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text("Payments couldn't load".tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            constraints: const BoxConstraints(maxHeight: 320),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: dark ? Tw.gray800 : Tw.gray100, borderRadius: BorderRadius.circular(8)),
            child: SingleChildScrollView(
              child: SelectableText(_loadError,
                  style: twText(12, color: dark ? Tw.gray200 : Tw.gray700).copyWith(fontFamily: 'monospace')),
            ),
          ),
          const SizedBox(height: 12),
          PanelSubmitButton(label: 'Try again'.tr, icon: LucideIcons.refreshCw, onTap: _load),
        ]),
      );
    }

    final state = _state;
    if (state == null) return const PanelBody(child: PanelSpinner());

    final providers = state['providers'] is Map ? state['providers'] as Map : const {};
    Map saved(String id) => providers[id] is Map ? providers[id] as Map : const {};
    final paystackCurrencies = state['paystack_currencies'] is List ? state['paystack_currencies'] as List : const [];
    final anyActive = paymentProviders.any((p) => _truthy(saved(p.id)['connected']) && _truthy(saved(p.id)['enabled']));

    return PanelBody(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Customers pay straight into your own account. Keys are encrypted and never shown again.'.tr,
            style: twText(12, color: muted)),
        if (!anyActive) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text('Connect at least one to take payments online.'.tr,
                style: twText(12, color: dark ? Tw.primary100 : Tw.primary700)),
          ),
        ],
        if (state.containsKey('currency')) ...[
          const SizedBox(height: 16),
          Text('Currency'.tr, style: twText(12, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700)),
          const SizedBox(height: 4),
          Row(children: [
            Expanded(
              child: TextField(
                key: const ValueKey('payments-currency'),
                controller: _currency,
                maxLength: 3,
                autocorrect: false,
                enableSuggestions: false,
                textCapitalization: TextCapitalization.characters,
                inputFormatters: [_UpperCase()],
                style: panelFieldText(context),
                decoration: panelFieldDecoration(context, error: _errors['currency'] != null),
                onSubmitted: (_) => _saveCurrency(),
              ),
            ),
            const SizedBox(width: 8),
            PanelOutlineButton(
              label: 'Save'.tr,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              onTap: _saving ? null : _saveCurrency,
            ),
          ]),
          if (paystackCurrencies.isNotEmpty) PanelHint('Paystack takes {currencies}.'.trf({'currencies': paystackCurrencies.join(', ')})),
          PanelFieldError(_errors['currency']),
        ],
        for (final provider in paymentProviders) ...[
          const SizedBox(height: 16),
          _ProviderCard(
            key: ValueKey('payments-${provider.id}'),
            provider: provider,
            saved: saved(provider.id),
            errors: _errors,
            busy: _saving,
            onSave: _save,
            onDisconnect: () => _disconnect(provider),
          ),
        ],
      ]),
    );
  }

  void _saveCurrency() {
    if (_saving) return;
    _save({'currency': _currency.text.trim().toUpperCase()}, 'Currency saved.'.tr);
  }
}

bool _truthy(Object? v) => v != null && v != false && v != 0 && v != '';

/// The `uppercase` class on the currency box.
class _UpperCase extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) =>
      newValue.copyWith(text: newValue.text.toUpperCase());
}

/// ProviderCard: one provider's status, keys, mode and buttons.
class _ProviderCard extends StatefulWidget {
  const _ProviderCard({
    super.key,
    required this.provider,
    required this.saved,
    required this.errors,
    required this.busy,
    required this.onSave,
    required this.onDisconnect,
  });

  final PaymentProvider provider;
  final Map saved;
  final Map<String, List<String>> errors;
  final bool busy;
  final Future<bool> Function(Map<String, dynamic> body, String fallback) onSave;
  final VoidCallback onDisconnect;

  @override
  State<_ProviderCard> createState() => _ProviderCardState();
}

class _ProviderCardState extends State<_ProviderCard> {
  late final Map<String, TextEditingController> _values = {
    for (final (key, _) in widget.provider.keys) key: TextEditingController(),
  };
  late String _mode = (widget.saved['mode'] ?? '') == '' ? 'live' : '${widget.saved['mode']}';
  final _missing = <String>{};

  @override
  void dispose() {
    for (final c in _values.values) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _connected => _truthy(widget.saved['connected']);

  Future<void> _submit() async {
    if (widget.busy) return;
    final p = widget.provider;
    // The browser's `required` check while nothing is saved yet.
    final missing = {
      if (!_connected)
        for (final (key, _) in p.keys)
          if (_values[key]!.text.isEmpty) key,
    };
    setState(() => _missing
      ..clear()
      ..addAll(missing));
    if (missing.isNotEmpty) return;

    final entered = <String, dynamic>{
      for (final (key, _) in p.keys)
        if (_values[key]!.text.trim().isNotEmpty) key: _values[key]!.text.trim(),
    };
    final done = await widget.onSave({
      p.id: {...entered, if (p.modes != null) 'mode': _mode},
    }, '{provider} connected.'.trf({'provider': p.label}));
    if (done && mounted) {
      for (final c in _values.values) {
        c.clear();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final p = widget.provider;
    final saved = widget.saved;
    final connected = _connected;
    final enabled = _truthy(saved['enabled']);
    final live = _truthy(saved['live']);
    final keyHint = saved['key_hint'] == null ? '' : '${saved['key_hint']}';
    final labelColor = dark ? Tw.gray300 : Tw.gray700;
    List<String>? fieldError(String key) => widget.errors['${p.id}.$key'];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: connected && enabled
              ? (dark ? const Color(0xFF065F46) : Tw.emerald300)
              : (dark ? AppColors.darkBorder : Tw.gray200),
        ),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: p.tone, borderRadius: BorderRadius.circular(8)),
            child: Text(p.label[0], style: twText(14, weight: FontWeight.w700, color: Tw.white)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.label, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
              Text(p.detail.tr, overflow: TextOverflow.ellipsis, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
            ]),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: connected ? 'Accept {provider}'.trf({'provider': p.label}) : 'Connect {provider} first'.trf({'provider': p.label}),
            child: Opacity(
              opacity: connected ? 1 : .5,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(
                  width: 20,
                  height: 20,
                  child: Checkbox(
                    key: ValueKey('payments-${p.id}-enabled'),
                    value: enabled,
                    activeColor: Tw.primary600,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                    onChanged: !connected || widget.busy
                        ? null
                        : (on) => widget.onSave({p.id: {'enabled': on == true}}, on == true ? '{provider} on.'.trf({'provider': p.label}) : '{provider} off.'.trf({'provider': p.label})),
                  ),
                ),
                const SizedBox(width: 8),
                Text('Accept'.tr, style: twText(12, weight: FontWeight.w500, color: labelColor)),
              ]),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          if (connected) ...[
            _Badge(enabled ? 'Active'.tr : 'Off'.tr, enabled ? _BadgeTone.good : _BadgeTone.neutral),
            _Badge(live ? 'Live'.tr : 'Test mode'.tr, live ? _BadgeTone.neutral : _BadgeTone.warn),
            if (keyHint.isNotEmpty) Text('key {hint}'.trf({'hint': keyHint}), style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
          ] else
            _Badge('Not connected'.tr, _BadgeTone.neutral),
        ]),
        for (final (key, keyLabel) in p.keys) ...[
          const SizedBox(height: 12),
          Text(keyLabel.tr, style: twText(12, weight: FontWeight.w500, color: labelColor)),
          const SizedBox(height: 4),
          TextField(
            key: ValueKey('payments-${p.id}-$key'),
            controller: _values[key],
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            style: panelFieldText(context, mono: true),
            decoration: panelFieldDecoration(
              context,
              hint: connected ? 'Saved. Paste a new one to replace it'.tr : null,
              error: fieldError(key) != null || _missing.contains(key),
            ),
            onSubmitted: (_) => _submit(),
          ),
          if (_missing.contains(key)) PanelFieldError(['Please fill out this field.'.tr]),
          PanelFieldError(fieldError(key)),
        ],
        if (p.modes != null) ...[
          const SizedBox(height: 12),
          Text('Mode'.tr, style: twText(12, weight: FontWeight.w500, color: labelColor)),
          const SizedBox(height: 4),
          TwSelect(
            value: _mode,
            options: [for (final (v, _) in p.modes!) v],
            labelOf: (v) => p.modes!.firstWhere((m) => m.$1 == v, orElse: () => (v, v)).$2.tr,
            onChanged: (v) => setState(() => _mode = v),
          ),
          PanelFieldError(fieldError('mode')),
        ],
        const SizedBox(height: 12),
        Text(p.help.tr, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          PanelSubmitButton(
            label: connected ? 'Update'.tr : 'Connect'.tr,
            small: true,
            saving: widget.busy,
            onTap: widget.busy ? null : _submit,
          ),
          if (connected)
            PanelOutlineButton(label: 'Disconnect'.tr, danger: true, onTap: widget.busy ? null : widget.onDisconnect),
        ]),
      ]),
    );
  }
}

enum _BadgeTone { neutral, good, warn }

/// BADGE_CLASS: NEUTRAL_BADGE, GOOD_BADGE, WARN_BADGE.
class _Badge extends StatelessWidget {
  const _Badge(this.label, this.tone);

  final String label;
  final _BadgeTone tone;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final (bg, fg) = switch (tone) {
      _BadgeTone.neutral => (dark ? Tw.gray800 : Tw.gray100, dark ? Tw.gray300 : Tw.gray700),
      _BadgeTone.good => (dark ? Tw.emerald900.withValues(alpha: .4) : const Color(0xFFD1FAE5), dark ? Tw.emerald300 : Tw.emerald700),
      _BadgeTone.warn => (dark ? Tw.amber900.withValues(alpha: .4) : const Color(0xFFFEF3C7), dark ? Tw.amber300 : Tw.amber700),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(label, style: twText(12, weight: FontWeight.w600, color: fg)),
    );
  }
}
