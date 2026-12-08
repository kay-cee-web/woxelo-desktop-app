import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/i18n/i18n.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, twText;
import '../../builder_chrome.dart';
import 'funnel_shared.dart';

/// Saves a file through the native Save dialog; null when cancelled.
typedef FunnelFileSaver = Future<Object?> Function(String fileName, Uint8List bytes);

Future<Object?> _saveCsv(String fileName, Uint8List bytes) => FilePicker.saveFile(
  fileName: fileName,
  bytes: bytes,
  mimeType: 'text/csv',
  dialogTitle: 'Export customers'.tr,
  type: FileType.custom,
  allowedExtensions: const ['csv'],
);

/// react-site/ReactFunnelPanels.jsx → ReactFunnelCustomersPanel ("Customers"):
/// everyone who filled in a form or bought, a page at a time, and a CSV export.
class ReactFunnelCustomersPanel extends StatefulWidget {
  const ReactFunnelCustomersPanel({super.key, required this.panel, this.saveFile});

  final BuilderPanelContext panel;

  /// Where the CSV goes; the native Save dialog unless a test swaps it.
  final FunnelFileSaver? saveFile;

  @override
  State<ReactFunnelCustomersPanel> createState() => _ReactFunnelCustomersPanelState();
}

class _ReactFunnelCustomersPanelState extends State<ReactFunnelCustomersPanel> {
  var _exporting = false;

  BuilderPanelContext get _panel => widget.panel;

  Future<void> _export() async {
    setState(() => _exporting = true);
    try {
      final csv = await _panel.api.exportCustomers(_panel.slug);
      await (widget.saveFile ?? _saveCsv)('${_panel.slug}-customers.csv', Uint8List.fromList(utf8.encode(csv)));
    } catch (error) {
      _panel.notify(funnelErrorMessage(error, 'Could not export the customers.'.tr));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currency = _panel.session.site?.raw['currency'];
    final dark = context.isDark;
    return PanelBody(
      child: FunnelPagedRows(
        load: (page) => _panel.api.customers(_panel.slug, page: page),
        emptyText: "People who fill in the funnel's forms or buy appear here.".tr,
        errorText: 'Could not load the customers.'.tr,
        onNotify: _panel.notify,
        header: Align(
          alignment: Alignment.centerLeft,
          child: FunnelOutlineButton(
            label: 'Export CSV'.tr,
            onTap: _exporting ? null : _export,
            leading: _exporting
                ? SpinIcon(size: 14, color: dark ? Tw.gray200 : Tw.gray700)
                : Icon(LucideIcons.download, size: 14, color: dark ? Tw.gray200 : Tw.gray700),
          ),
        ),
        rowBuilder: (context, customer) => _CustomerRow(customer: customer, currency: currency),
      ),
    );
  }
}

class _CustomerRow extends StatelessWidget {
  const _CustomerRow({required this.customer, required this.currency});

  final Map<String, dynamic> customer;
  final Object? currency;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final money = moneyIn(currency);
    final data = customer['data'] is Map ? Map<String, dynamic>.from(customer['data'] as Map) : const <String, dynamic>{};
    final extra = {
      for (final e in data.entries)
        if (hasValue(e.value) && !const ['name', 'email', 'phone'].contains(e.key)) e.key: e.value,
    };
    final lastStep = customer['last_step'] is Map ? customer['last_step'] as Map : null;
    final stepName = [lastStep?['name'], lastStep?['title']].firstWhere(hasValue, orElse: () => null);
    final name = '${customer['name'] ?? ''}';
    final email = '${customer['email'] ?? ''}';
    final phone = '${customer['phone'] ?? ''}';
    final orders = customer['orders_count'];
    final sub = twText(12, color: dark ? Tw.gray300 : Tw.gray600);
    final summary = [
      orders == 1 ? '1 order'.tr : '{n} orders'.trf({'n': orders == null ? 0 : plainValue(orders)}),
      money(customer['total_spent']),
      if (stepName != null) 'Reached {step}'.trf({'step': stepName}),
    ].join(' · ');

    return FunnelCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name.isNotEmpty ? name : email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
              if (name.isNotEmpty) Text(email, maxLines: 1, overflow: TextOverflow.ellipsis, style: sub),
              if (phone.isNotEmpty) Text(phone, style: sub),
            ]),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(formatFunnelDate(customer['created_at']),
                textAlign: TextAlign.right, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
          ),
        ]),
        const SizedBox(height: 8),
        Text(
          summary,
          style: twText(12, color: dark ? Tw.gray400 : Tw.gray500),
        ),
        if (extra.isNotEmpty) ...[
          const SizedBox(height: 8),
          FunnelFields(row: extra),
        ],
      ]),
    );
  }
}

/// react-site/ReactFunnelPanels.jsx → ReactFunnelOrdersPanel ("Orders"): the
/// purchases, a page at a time. An order's fields haven't been seen with data
/// yet, so each row shows whatever fields the backend sends.
class ReactFunnelOrdersPanel extends StatelessWidget {
  const ReactFunnelOrdersPanel({super.key, required this.panel});

  final BuilderPanelContext panel;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return PanelBody(
      child: FunnelPagedRows(
        load: (page) => panel.api.orders(panel.slug, page: page),
        emptyText: 'Purchases made through the funnel appear here.'.tr,
        errorText: 'Could not load the orders.'.tr,
        onNotify: panel.notify,
        rowBuilder: (context, order) => FunnelCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                child: Text('Order #{id}'.trf({'id': plainValue(order['id'])}),
                    style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Text(formatFunnelDate(order['created_at']),
                    textAlign: TextAlign.right, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
              ),
            ]),
            const SizedBox(height: 8),
            FunnelFields(row: order, skip: const ['id', 'created_at', 'updated_at', 'react_funnel_id']),
          ]),
        ),
      ),
    );
  }
}
