import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/tw_breakpoints.dart';
import '../../content/widgets/content_collection.dart' show Pulse;
import '../../projects/widgets/react_project_card.dart' show Tw, twText;
import '../../shell/page_frame.dart';
import 'integrations_api.dart';
import 'integrations_catalog.dart';
import 'integrations_dialogs.dart';
import 'integrations_widgets.dart';

/// (OtherFeatures)/integrations/page.jsx — route `/integrations`.
class IntegrationsScreen extends ConsumerWidget {
  const IntegrationsScreen({super.key});

  Future<void> _connect(BuildContext context, IntegrationService svc) async {
    final outcome = await showConnectIntegrationDialog(context, svc);
    if (outcome != null && context.mounted) showToast(context, outcome.message, error: outcome.error);
  }

  Future<void> _disconnect(BuildContext context, IntegrationService svc) async {
    final outcome = await showDisconnectIntegrationDialog(context, svc);
    if (outcome != null && context.mounted) showToast(context, outcome.message, error: outcome.error);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = IntTone(context);
    final async = ref.watch(integrationsProvider);
    final connected = async.value ?? const <ConnectedIntegration>[];
    final loading = async.isLoading && !async.hasValue;
    final columns = twColumns(context, md: 2, lg: 3);
    // p-6 sm:p-8
    final pad = MediaQuery.sizeOf(context).width >= 640 ? 32.0 : 24.0;

    final cards = [
      for (final svc in integrationCatalog)
        loading
            ? const _SkeletonCard()
            : _IntegrationCard(
                svc: svc,
                connected: connected.any((c) => c.service == svc.id),
                onConnect: () => _connect(context, svc),
                onDisconnect: () => _disconnect(context, svc),
              ),
    ];

    return PageFrame(children: [
      // min-h-screen bg-light-bg dark:bg-dark-bg
      Container(
        constraints: BoxConstraints(minHeight: MediaQuery.sizeOf(context).height),
        color: t.bg,
        padding: EdgeInsets.all(pad),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 32),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Integrations'.tr, style: twText(24, lineHeight: 32, weight: FontWeight.w700, color: t.bold)),
              const SizedBox(height: 4),
              Text('Connect with popular services to enhance your business capabilities'.tr,
                  style: twText(14, color: t.text)),
            ]),
          ),
          _Grid(columns: columns, children: cards),
        ]),
      ),
    ]);
  }
}

/// `grid gap-5`: rows stretch to their tallest card.
class _Grid extends StatelessWidget {
  const _Grid({required this.columns, required this.children});

  final int columns;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += columns) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 20));
      rows.add(IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var c = 0; c < columns; c++) ...[
            if (c > 0) const SizedBox(width: 20),
            Expanded(child: i + c < children.length ? children[i + c] : const SizedBox.shrink()),
          ],
        ]),
      ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }
}

BoxDecoration _cardDecoration(IntTone t) => BoxDecoration(
      color: t.card,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: t.border),
    );

class _IntegrationCard extends StatelessWidget {
  const _IntegrationCard({
    required this.svc,
    required this.connected,
    required this.onConnect,
    required this.onDisconnect,
  });

  final IntegrationService svc;
  final bool connected;
  final VoidCallback onConnect;
  final VoidCallback onDisconnect;

  @override
  Widget build(BuildContext context) {
    final t = IntTone(context);
    final dark = t.dark;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _cardDecoration(t),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Card top
        Row(children: [
          IntegrationLogo(svc: svc),
          const SizedBox(width: 12),
          Flexible(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(child: Text(svc.title.tr, style: twText(14, weight: FontWeight.w600, color: t.bold))),
                if (connected) ...[const SizedBox(width: 8), const ActiveBadge()],
              ]),
              const SizedBox(height: 2),
              Text('/${svc.id}', style: arbText(11, color: t.text, mono: true)),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        // Description
        Expanded(
          child: Text(svc.description.tr, style: twText(14, lineHeight: 22.75, color: t.text)),
        ),
        const SizedBox(height: 16),
        // Footer
        Container(
          padding: const EdgeInsets.only(top: 12),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: t.border))),
          child: connected
              ? Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(LucideIcons.check, size: 13, color: kAccentGreen),
                    const SizedBox(width: 4),
                    Text('Integrated'.tr, style: twText(12, weight: FontWeight.w500, color: kAccentGreen)),
                  ]),
                  Hoverable(
                    onTap: onDisconnect,
                    builder: (hover) => AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: dark
                            ? Tw.red900.withValues(alpha: hover ? .3 : .2)
                            : (hover ? kRed100 : Tw.red50),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: dark ? Tw.red800 : Tw.red200),
                      ),
                      child: Text('Disconnect'.tr, style: twText(12, weight: FontWeight.w600, color: Tw.red500)),
                    ),
                  ),
                ])
              : Hoverable(
                  onTap: onConnect,
                  builder: (hover) => AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: hover ? Tw.primary700 : Tw.primary600,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      const Icon(LucideIcons.squarePen, size: 13, color: Tw.white),
                      const SizedBox(width: 8),
                      Text('Connect'.tr, style: twText(12, weight: FontWeight.w600, color: Tw.white)),
                    ]),
                  ),
                ),
        ),
      ]),
    );
  }
}

/// The loading skeleton: one pulsing placeholder per service.
class _SkeletonCard extends StatelessWidget {
  const _SkeletonCard();

  @override
  Widget build(BuildContext context) {
    final t = IntTone(context);
    Widget bar(double height, {double? width, double? fraction, double radius = 4}) {
      final box = Container(
        height: height,
        width: width,
        decoration: BoxDecoration(color: t.border, borderRadius: BorderRadius.circular(radius)),
      );
      return fraction == null
          ? Align(alignment: Alignment.centerLeft, child: box)
          : FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: fraction, child: box);
    }

    return Pulse(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: _cardDecoration(t),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: t.border, borderRadius: BorderRadius.circular(12)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                bar(12, width: 96),
                const SizedBox(height: 8),
                bar(10, width: 64),
              ]),
            ),
          ]),
          const SizedBox(height: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              bar(10, fraction: 1),
              const SizedBox(height: 8),
              bar(10, fraction: 5 / 6),
              const SizedBox(height: 8),
              bar(10, fraction: 4 / 6),
            ]),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.only(top: 12),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: t.border))),
            child: bar(32, fraction: 1, radius: 8),
          ),
        ]),
      ),
    );
  }
}
