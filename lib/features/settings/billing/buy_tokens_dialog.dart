import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';


import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, WoxeloDialogBusy, showWoxeloDialog, twText;
import '../../shell/data/shell_data.dart' show tokenBalanceProvider;
import 'plans_api.dart' show openExternalUrlProvider;
import 'plans_config.dart' show jsNumber;
import 'token_purchase_api.dart';
import 'token_tones.dart';

/// (components)/billing/BuyTokensModal.jsx: the top-up sheet.
///
/// Payment runs through Lemon Squeezy (see token_purchase_api.dart):
///
///   Pay → POST /tokens/checkout → checkout opens
///       → the backend's webhook credits the workspace
///       → this sheet polls /tokens/purchases/{reference} until it reads `paid`
///
/// The web opens Lemon Squeezy's checkout as an overlay over the sheet. The
/// desktop app has no embedded browser, so the checkout URL opens in the
/// system browser (AppLinks.openExternal, via [openExternalUrlProvider]) and the sheet waits for the payment
/// by polling, exactly as the web does when the overlay's success event is
/// missed. "Reopen checkout".tr opens the same URL in the browser again.
///
/// Resolves when the sheet closes. [onPurchased] runs once the tokens land.
Future<void> showBuyTokensDialog(
  BuildContext context, {
  void Function(Map<String, dynamic>? balance, Map<String, dynamic> purchase)? onPurchased,
  String tone = 'amber',
}) =>
    showWoxeloDialog<void>(
      context,
      barrierColor: const Color(0x99000000),
      builder: (_) => BuyTokensSheet(onPurchased: onPurchased, tone: tone),
    );

/// Used until /tokens/catalog answers, and kept if it never does. Mirrors the
/// backend's LemonSqueezyService: $50+ 10%, $250+ 20%, $1,000+ 30%.
class TokenCatalog {
  const TokenCatalog({required this.presets, required this.tiers, required this.minAmount, required this.maxAmount});

  final List<({num amount, num discount})> presets;
  final List<({num min, num discount})> tiers;
  final num minAmount;
  final num maxAmount;

  static const fallback = TokenCatalog(
    presets: [(amount: 50, discount: 10), (amount: 250, discount: 20), (amount: 1000, discount: 30)],
    tiers: [(min: 50, discount: 10), (min: 250, discount: 20), (min: 1000, discount: 30)],
    minAmount: 5,
    maxAmount: 10000,
  );

  /// mergeCatalog: keep only the fields the sheet can use, so a partial answer
  /// doesn't blank the tiles.
  factory TokenCatalog.merge(Map<String, dynamic>? data) {
    num n(Object? v) => num.tryParse('$v') ?? 0;
    final rawPresets = data?['presets'];
    final rawTiers = data?['discount_tiers'];
    final presets = rawPresets is List
        ? [
            for (final p in rawPresets)
              if (p is Map) (amount: n(p['amount']), discount: n(p['discount_percent'])),
          ]
        : <({num amount, num discount})>[];
    return TokenCatalog(
      presets: presets.isNotEmpty ? presets : fallback.presets,
      tiers: rawTiers is List
          ? [
              for (final t in rawTiers)
                if (t is Map) (min: n(t['min_amount']), discount: n(t['discount_percent'])),
            ]
          : fallback.tiers,
      minAmount: n(data?['min_amount']) == 0 ? fallback.minAmount : n(data?['min_amount']),
      maxAmount: n(data?['max_amount']) == 0 ? fallback.maxAmount : n(data?['max_amount']),
    );
  }
}

String _money(num v) => NumberFormat.currency(locale: 'en_US', symbol: r'$', decimalDigits: 2).format(v);
String _wholeMoney(num v) => _money(v).replaceFirst(RegExp(r'\.00$'), '');
String _count(Object? v) => NumberFormat('#,##0.###', 'en_US').format(num.tryParse('$v') ?? 0);

enum _Phase { idle, creating, awaiting, confirming, success, error }

const _pollEvery = Duration(seconds: 3);
const _pollLimit = Duration(minutes: 10);

class BuyTokensSheet extends ConsumerStatefulWidget {
  const BuyTokensSheet({super.key, this.onPurchased, this.tone = 'amber'});

  final void Function(Map<String, dynamic>? balance, Map<String, dynamic> purchase)? onPurchased;
  final String tone;

  @override
  ConsumerState<BuyTokensSheet> createState() => _BuyTokensSheetState();
}

class _BuyTokensSheetState extends ConsumerState<BuyTokensSheet> {
  TokenCatalog _catalog = TokenCatalog.fallback;
  Map<String, dynamic>? _balance;
  num _selected = 1000;
  bool _isCustom = false;
  final _custom = TextEditingController();

  _Phase _phase = _Phase.idle;
  String _error = '';
  Map<String, dynamic>? _purchase;

  Timer? _pollTimer;
  DateTime _pollStart = DateTime.now();
  String? _reference;

  TokenPurchaseApi get _api => ref.read(tokenPurchaseApiProvider);

  @override
  void initState() {
    super.initState();
    _custom.addListener(() => setState(() {}));
    _api.fetchTokenCatalog().then((data) {
      if (!mounted) return;
      setState(() {
        _catalog = TokenCatalog.merge(data);
        final b = data?['balance'];
        if (b is Map) _balance = Map<String, dynamic>.from(b);
      });
    }).catchError((Object _) {}); // the fallback tiers stay; the failure is logged
  }

  @override
  void dispose() {
    _stopPolling();
    _custom.dispose();
    super.dispose();
  }

  // ── pricing (a mirror — the server is authoritative) ──────────────────────

  int get _amount => _isCustom ? (int.tryParse(_custom.text) ?? 0) : _selected.floor();

  num get _percent {
    final tiers = [..._catalog.tiers]..sort((a, b) => b.min.compareTo(a.min));
    for (final t in tiers) {
      if (_amount >= t.min) return t.discount;
    }
    return 0;
  }

  num get _saved => (_amount * _percent).round() / 100;
  num get _total => ((_amount - _saved) * 100).round() / 100;

  String get _amountError =>
      _isCustom && _custom.text.isNotEmpty && (_amount < _catalog.minAmount || _amount > _catalog.maxAmount)
          ? 'Enter an amount between {min} and {max}.'
              .trf({'min': _wholeMoney(_catalog.minAmount), 'max': _wholeMoney(_catalog.maxAmount)})
          : '';

  ({num min, num discount})? get _nextTier {
    final tiers = [..._catalog.tiers]..sort((a, b) => a.min.compareTo(b.min));
    for (final t in tiers) {
      if (t.min > _amount) return t;
    }
    return null;
  }

  // ── polling ───────────────────────────────────────────────────────────────

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void _startPolling() {
    _stopPolling();
    _pollStart = DateTime.now();
    _pollTimer = Timer(_pollEvery, _poll);
  }

  Future<void> _poll() async {
    final reference = _reference;
    if (reference == null || !mounted) return;
    try {
      final data = await _api.fetchTokenPurchase(reference);
      if (!mounted || _reference != reference) return;
      if (data?['status'] == 'paid') {
        _stopPolling();
        final b = data!['balance'];
        setState(() {
          _purchase = data;
          if (b is Map) _balance = Map<String, dynamic>.from(b);
          _phase = _Phase.success;
        });
        _setBusy();
        // announceTokensChanged: the sidebar balance reads again.
        ref.invalidate(tokenBalanceProvider);
        widget.onPurchased?.call(_balance, data);
        return;
      }
      if (data?['status'] == 'failed') {
        _stopPolling();
        setState(() {
          _error = "The payment couldn't be confirmed. If you were charged, contact support with your receipt.".tr;
          _phase = _Phase.error;
        });
        return;
      }
    } on ApiException {
      // Transient — keep polling.
    }
    if (!mounted) return;
    if (DateTime.now().difference(_pollStart) > _pollLimit) {
      _stopPolling();
      setState(() {
        _error = "We haven't seen a payment yet. If you paid, your tokens will appear shortly.".tr;
        _phase = _Phase.error;
      });
      return;
    }
    _pollTimer = Timer(_pollEvery, _poll);
  }

  // ── open / close ──────────────────────────────────────────────────────────

  /// Backdrop clicks and Esc are ignored while the checkout is being created.
  void _setBusy() {
    final busy = WoxeloDialogBusy.of(context);
    if (busy != null) busy.value = _phase == _Phase.creating;
  }

  void _close() {
    if (_phase == _Phase.creating) return;
    Navigator.of(context).maybePop();
  }

  // ── checkout ──────────────────────────────────────────────────────────────

  Future<void> _pay() async {
    final amountError = _amountError;
    if (amountError.isNotEmpty || _amount <= 0) {
      setState(() {
        _error = amountError.isNotEmpty ? amountError : 'Enter an amount to continue.'.tr;
        _phase = _Phase.error;
      });
      return;
    }
    setState(() {
      _error = '';
      _phase = _Phase.creating;
    });
    _setBusy();
    try {
      final data = await _api.createTokenCheckout(_amount);
      final url = data?['checkout_url'];
      final reference = data?['reference'];
      if (url is! String || url.isEmpty || reference == null || '$reference'.isEmpty) {
        throw ApiException('Checkout came back without a payment link. Try again.'.tr);
      }
      _reference = '$reference';
      if (!mounted) return;
      setState(() {
        _purchase = data;
        _phase = _Phase.awaiting;
      });
      _setBusy();
      await ref.read(openExternalUrlProvider)(url);
      _startPolling();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is ApiException ? e.message : 'Could not start checkout. Try again.'.tr;
        _phase = _Phase.error;
      });
      _setBusy();
    }
  }

  void _reopenCheckout() {
    final url = _purchase?['checkout_url'];
    if (url is String && url.isNotEmpty) ref.read(openExternalUrlProvider)(url);
  }

  // ── UI ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final screen = MediaQuery.sizeOf(context);
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: 512, maxHeight: screen.height * .9),
      child: SizedBox(
        width: double.infinity,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: dark ? Tw.darkCard : Tw.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: dark ? Tw.white.withValues(alpha: .1) : Tw.gray200),
            boxShadow: Tw.shadow2xl,
          ),
          child: SingleChildScrollView(child: _phase == _Phase.success ? _success(dark) : _form(dark)),
        ),
      ),
    );
  }

  Color _recessed(bool dark) => dark ? Tw.black.withValues(alpha: .25) : Tw.gray50;
  Color _recessedBorder(bool dark) => dark ? Tw.white.withValues(alpha: .1) : Tw.gray200;

  Widget _primaryButton(bool dark, {required Widget child, required VoidCallback? onTap, EdgeInsets? padding}) =>
      Opacity(
        opacity: onTap == null ? .5 : 1,
        child: Hoverable(
          onTap: onTap,
          builder: (hover) => AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: padding ?? const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: dark
                  ? (hover && onTap != null ? Tw.gray200 : Tw.white)
                  : (hover && onTap != null ? Tw.gray800 : Tw.gray900),
              borderRadius: BorderRadius.circular(8),
            ),
            child: child,
          ),
        ),
      );

  Widget _success(bool dark) {
    final remaining = _balance?['remaining'];
    final strong = dark ? Tw.white : Tw.gray900;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: dark ? Tw.emerald900.withValues(alpha: .3) : const Color(0xFFD1FAE5),
          ),
          child: Icon(LucideIcons.check, size: 28, color: dark ? Tw.emerald400 : Tw.emerald700),
        ),
        const SizedBox(height: 16),
        Text('Tokens added'.tr, style: twText(18, weight: FontWeight.w600, color: strong)),
        const SizedBox(height: 8),
        Text.rich(
          TextSpan(children: [
            TextSpan(text: '{count} tokens are now in your workspace.'.trf({'count': _count(_purchase?['tokens'])})),
            if (remaining != null) ...[
              const TextSpan(text: ' '),
              ..._withValue('New balance: {count}.'.tr, 'count',
                  TextSpan(text: _count(remaining), style: TextStyle(fontWeight: FontWeight.w700, color: strong))),
            ],
          ]),
          textAlign: TextAlign.center,
          style: twText(14, color: dark ? Tw.gray300 : Tw.gray600),
        ),
        const SizedBox(height: 8),
        Text('A receipt from Lemon Squeezy is on its way to your email.'.tr,
            textAlign: TextAlign.center, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
        const SizedBox(height: 24),
        _primaryButton(
          dark,
          onTap: _close,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          child: Text('Done'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.gray900 : Tw.white)),
        ),
      ]),
    );
  }

  Widget _form(bool dark) {
    final t = resolveTone(widget.tone);
    final busy = _phase == _Phase.creating || _phase == _Phase.awaiting || _phase == _Phase.confirming;
    final amountError = _amountError;
    final nextTier = _nextTier;
    final remaining = _balance?['remaining'];
    final strong = dark ? Tw.white : Tw.gray900;
    final muted = dark ? Tw.gray300 : Tw.gray600;
    final sm = MediaQuery.sizeOf(context).width >= 640;

    Widget tile({required bool active, required VoidCallback onTap, required String title, required Widget sub}) =>
        Opacity(
          opacity: busy ? .6 : 1,
          child: Hoverable(
            onTap: busy ? null : onTap,
            builder: (hover) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: _recessed(dark),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: active
                      ? t.tileBorder(dark)
                      : (hover && !busy
                          ? (dark ? Tw.white.withValues(alpha: .2) : Tw.gray300)
                          : _recessedBorder(dark)),
                ),
                // ring-1 in the same colour.
                boxShadow: active ? [BoxShadow(color: t.tileBorder(dark), spreadRadius: 1)] : null,
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: twText(14, weight: FontWeight.w600, color: strong)),
                const SizedBox(height: 8),
                sub,
              ]),
            ),
          ),
        );

    final smallMuted = twText(11, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 16);
    final tiles = <Widget>[
      for (final tier in _catalog.presets)
        Builder(builder: (_) {
          final active = !_isCustom && _selected == tier.amount;
          return tile(
            active: active,
            onTap: () => setState(() {
              _isCustom = false;
              _selected = tier.amount;
            }),
            title: _wholeMoney(tier.amount),
            sub: tier.discount > 0
                ? Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: active
                          ? t.badge
                          : (dark ? Tw.white.withValues(alpha: .1) : Tw.gray200.withValues(alpha: .8)),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text('Save {percent}%'.trf({'percent': jsNumber(tier.discount)}),
                        style: twText(11,
                            weight: FontWeight.w500,
                            lineHeight: 16,
                            color: active ? Tw.white : (dark ? Tw.gray300 : Tw.gray700))),
                  )
                : Text('No discount'.tr, style: smallMuted),
          );
        }),
      tile(
        active: _isCustom,
        onTap: () => setState(() => _isCustom = true),
        title: 'Other'.tr,
        sub: Text('Custom'.tr, style: smallMuted),
      ),
    ];
    final cols = sm ? 4 : 2;
    final gridRows = <Widget>[];
    for (var i = 0; i < tiles.length; i += cols) {
      if (i > 0) gridRows.add(const SizedBox(height: 10));
      gridRows.add(IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var j = 0; j < cols; j++) ...[
            if (j > 0) const SizedBox(width: 10),
            Expanded(child: i + j < tiles.length ? tiles[i + j] : const SizedBox.shrink()),
          ],
        ]),
      ));
    }

    Widget statusNote(String text, {Widget? leading, required bool danger}) => Container(
          margin: const EdgeInsets.fromLTRB(24, 12, 24, 0),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: danger
                ? (dark ? Tw.red900.withValues(alpha: .2) : Tw.red50)
                : (dark ? Tw.blue900.withValues(alpha: .2) : Tw.blue50),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(children: [
            if (leading != null) ...[leading, const SizedBox(width: 8)],
            Expanded(
              child: Text(text,
                  style: twText(12,
                      color: danger
                          ? (dark ? Tw.red300 : Tw.red700)
                          : (dark ? const Color(0xFFBFDBFE) : const Color(0xFF1E40AF)))),
            ),
          ]),
        );

    final discountTitle =
        _catalog.tiers
        .map((tier) => '{amount}+ saves {percent}%'.trf({'amount': _wholeMoney(tier.min), 'percent': jsNumber(tier.discount)}))
        .join(' · ');

    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Need more tokens?'.tr, style: twText(18, weight: FontWeight.w600, color: strong)),
              const SizedBox(height: 4),
              Text('Choose an amount to start. You can always buy more later.'.tr,
                  style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
              if (remaining != null) ...[
                const SizedBox(height: 8),
                Text.rich(
                  TextSpan(
                    children: _withValue('Current balance: {count} tokens'.tr, 'count',
                        TextSpan(text: _count(remaining), style: TextStyle(fontWeight: FontWeight.w600, color: strong))),
                  ),
                  style: twText(12, color: dark ? Tw.gray400 : Tw.gray500),
                ),
              ],
            ]),
          ),
          const SizedBox(width: 16),
          Opacity(
            opacity: _phase == _Phase.creating ? .5 : 1,
            child: Hoverable(
              tooltip: 'Close'.tr,
              onTap: _phase == _Phase.creating ? null : _close,
              builder: (hover) => Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: hover ? (dark ? Tw.white.withValues(alpha: .1) : Tw.gray100) : null,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(LucideIcons.x,
                    size: 16,
                    color: hover ? (dark ? Tw.white : Tw.gray700) : (dark ? Tw.gray400 : Tw.gray500)),
              ),
            ),
          ),
        ]),
      ),

      // Amounts
      Padding(padding: const EdgeInsets.fromLTRB(24, 20, 24, 0), child: Column(children: gridRows)),

      if (_isCustom)
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Amount (USD)'.tr,
                style: twText(12, weight: FontWeight.w500, color: dark ? Tw.gray400 : Tw.gray600)),
            const SizedBox(height: 6),
            TextField(
              controller: _custom,
              autofocus: true,
              enabled: !busy,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
              style: twText(14, color: strong),
              decoration: InputDecoration(
                hintText: '${_wholeMoney(_catalog.minAmount)} – ${_wholeMoney(_catalog.maxAmount)}',
                hintStyle: twText(14, color: dark ? Tw.gray500 : Tw.gray400),
                isDense: true,
                filled: true,
                fillColor: _recessed(dark),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                border: _outline(amountError.isNotEmpty ? Tw.red500 : _recessedBorder(dark)),
                enabledBorder: _outline(amountError.isNotEmpty ? Tw.red500 : _recessedBorder(dark)),
                disabledBorder: _outline(_recessedBorder(dark)),
                focusedBorder: _outline(t.ring, 2),
              ),
            ),
          ]),
        ),

      if (amountError.isNotEmpty || (nextTier != null && _amount > 0))
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
          child: Text(
            amountError.isNotEmpty
                ? amountError
                : 'Add {amount} more to save {percent}%'
                    .trf({'amount': _wholeMoney(nextTier!.min - _amount), 'percent': jsNumber(nextTier.discount)}),
            style: twText(12,
                color: amountError.isNotEmpty
                    ? (dark ? Tw.red400 : Tw.red600)
                    : (dark ? Tw.gray400 : Tw.gray500)),
          ),
        ),

      // Summary. One rule only, above Total due.
      Container(
        margin: const EdgeInsets.fromLTRB(24, 12, 24, 0),
        decoration: BoxDecoration(
          color: _recessed(dark),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _recessedBorder(dark)),
        ),
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Column(children: [
              _summaryRow('Token credits'.tr, _money(_amount), muted, strong),
              const SizedBox(height: 10),
              Row(children: [
                Tooltip(
                  message: discountTitle,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text('Discount'.tr, style: twText(14, color: muted)),
                    const SizedBox(width: 6),
                    Icon(LucideIcons.info, size: 14, color: dark ? Tw.gray500 : Tw.gray400),
                  ]),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(_percent > 0 ? 'Save {percent}% ({amount})'.trf({'percent': jsNumber(_percent), 'amount': _money(_saved)}) : '—',
                      textAlign: TextAlign.right, style: twText(14, color: strong)),
                ),
              ]),
            ]),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: _recessedBorder(dark)))),
            child: Row(children: [
              Expanded(child: Text('Total due'.tr, style: twText(14, weight: FontWeight.w500, color: strong))),
              const SizedBox(width: 12),
              Text(_money(_total), style: twText(14, weight: FontWeight.w600, color: strong)),
            ]),
          ),
        ]),
      ),

      // The card is entered in Lemon Squeezy's checkout — nothing is on file here.
      Container(
        margin: const EdgeInsets.fromLTRB(24, 12, 24, 0),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: _recessed(dark),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _recessedBorder(dark)),
        ),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            Text('Payment'.tr, style: twText(14, color: muted)),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(LucideIcons.lock, size: 16, color: dark ? Tw.gray300 : Tw.gray700),
              const SizedBox(width: 8),
              Flexible(
                child: Text('Secure checkout by Lemon Squeezy'.tr,
                    style: twText(14, color: dark ? Tw.gray300 : Tw.gray700)),
              ),
            ]),
          ],
        ),
      ),

      if (_phase == _Phase.awaiting)
        statusNote('Complete payment in the checkout window. Tokens are added as soon as it goes through.'.tr,
            danger: false),
      if (_phase == _Phase.confirming)
        statusNote('Payment received. Adding tokens to your workspace…'.tr,
            danger: false,
            leading: SpinIcon(size: 14, color: dark ? const Color(0xFFBFDBFE) : const Color(0xFF1E40AF))),
      if (_phase == _Phase.error && _error.isNotEmpty) statusNote(_error, danger: true),

      Padding(
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
        child: Text(
          'Payment is processed by Lemon Squeezy, our reseller. Sales tax or VAT, if it applies, is added at '
          'checkout. Tokens are added to your current workspace.'.tr,
          style: twText(12, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 19.5),
        ),
      ),

      // Raised above the sheet, Pay the brightest element on it.
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: [
          Opacity(
            opacity: _phase == _Phase.creating ? .5 : 1,
            child: Hoverable(
              onTap: _phase == _Phase.creating ? null : _close,
              builder: (hover) => AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: dark
                      ? Tw.white.withValues(alpha: hover ? .15 : .1)
                      : (hover ? Tw.gray200 : Tw.gray100),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _phase == _Phase.awaiting || _phase == _Phase.confirming ? 'Close'.tr : 'Cancel'.tr,
                  style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray100 : Tw.gray700),
                ),
              ),
            ),
          ),
          _primaryButton(
            dark,
            onTap: amountError.isNotEmpty || _amount <= 0 || _phase == _Phase.creating || _phase == _Phase.confirming
                ? null
                : (_phase == _Phase.awaiting ? _reopenCheckout : _pay),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (_phase == _Phase.creating || _phase == _Phase.confirming) ...[
                SpinIcon(size: 16, color: dark ? Tw.gray900 : Tw.white),
                const SizedBox(width: 8),
              ],
              Text(
                switch (_phase) {
                  _Phase.creating => 'Opening checkout…'.tr,
                  _Phase.awaiting => 'Reopen checkout'.tr,
                  _Phase.confirming => 'Confirming…'.tr,
                  _ => 'Pay {amount} now'.trf({'amount': _money(_total)}),
                },
                style: twText(14, weight: FontWeight.w600, color: dark ? Tw.gray900 : Tw.white),
              ),
            ]),
          ),
        ]),
      ),
    ]);
  }

  /// [template] (translated) as spans, with [value] in place of `{name}`.
  static List<InlineSpan> _withValue(String template, String name, InlineSpan value) {
    final i = template.indexOf('{$name}');
    if (i < 0) return [TextSpan(text: template), const TextSpan(text: ' '), value];
    return [
      if (i > 0) TextSpan(text: template.substring(0, i)),
      value,
      if (i + name.length + 2 < template.length) TextSpan(text: template.substring(i + name.length + 2)),
    ];
  }

  OutlineInputBorder _outline(Color c, [double w = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c, width: w));

  Widget _summaryRow(String label, String value, Color muted, Color strong) => Row(children: [
        Expanded(child: Text(label, style: twText(14, color: muted))),
        const SizedBox(width: 12),
        Text(value, style: twText(14, color: strong)),
      ]);
}
