import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, twText;
import '../../shell/page_frame.dart';
import '../../../core/widgets/tw_breakpoints.dart';
import 'create_automation_dialog.dart';
import 'email_api.dart';
import 'email_data_table.dart';
import 'email_widgets.dart';

/// (EmailMarketing)/email-automation/page.jsx. There is no API behind it on
/// the web: automations live in page state and are gone when you leave.
class EmailAutomationScreen extends StatefulWidget {
  const EmailAutomationScreen({super.key});

  @override
  State<EmailAutomationScreen> createState() => _EmailAutomationScreenState();
}

/// TRIGGER_ICONS — keyed by labels the modal never produces, so every row
/// falls back to Bell (kept from the web).
const _triggerIcons = {
  /*tr*/ 'New Subscriber': LucideIcons.userPlus,
  /*tr*/ 'Link Clicked': LucideIcons.mousePointerClick,
  /*tr*/ 'Purchase': LucideIcons.shoppingCart,
  /*tr*/ 'Form Submitted': LucideIcons.mail,
  /*tr*/ 'Tag Added': LucideIcons.bell,
};

/// `new Date().toISOString()`: UTC with milliseconds, e.g. 2026-11-26T09:15:02.123Z.
String _jsIsoString(DateTime d) {
  final iso = d.toUtc().toIso8601String(); // may carry microseconds
  final dot = iso.indexOf('.');
  return dot < 0 ? iso.replaceFirst('Z', '.000Z') : '${iso.substring(0, dot + 4)}Z';
}

class _EmailAutomationScreenState extends State<EmailAutomationScreen> {
  List<EmailRow> _automations = const [];

  Future<void> _openCreate() async {
    final data = await showCreateAutomationDialog(context);
    if (data == null || !mounted) return;
    setState(() => _automations = [
          ..._automations,
          {
            ...data,
            'id': DateTime.now().millisecondsSinceEpoch,
            'sent': 0,
            'opened': 0,
            'clicked': 0,
            'open_rate': 0,
            'click_rate': 0,
            'status': 'draft',
            'created_at': _jsIsoString(DateTime.now()),
          },
        ]);
  }

  void _updateStatus(Object? id, String status) => setState(() => _automations = [
        for (final a in _automations) a['id'] == id ? {...a, 'status': status} : a,
      ]);

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final count = _automations.length;
    final stats = [
      ('Total Automations'.tr, '$count', Tw.primary600),
      ('Active'.tr, '${_automations.where((a) => a['status'] == 'active').length}', Tw.emerald600),
      ('Total Emails Sent'.tr, jsText(_automations.fold<num>(0, (s, a) => s + jsNum(jsTruthy(a['sent']) ? a['sent'] : 0))),
          Ec.blue600),
      (
        'Avg. Open Rate'.tr,
        count == 0
            ? '0%'
            : '${(_automations.fold<num>(0, (s, a) => s + jsNum(jsTruthy(a['open_rate']) ? a['open_rate'] : 0)) / count).round()}%',
        Ec.orange600,
      ),
    ];

    return PageFrame(children: [
      EmailPageHeader(
        crumb: 'Email Automation'.tr,
        title: 'Email Automation'.tr,
        subtitle: 'Build trigger-based email workflows that engage contacts automatically'.tr,
        actions: [EmailPillButton(label: 'Create Automation'.tr, vertical: 10, onTap: _openCreate)],
      ),
      EmailStatsGrid(columns: twColumns(context, base: 2, lg: 4), children: [
        for (final (label, value, color) in stats)
          EmailStatCard(label: label, value: value, valueColor: color, darkBg: Tw.gray800, labelDarkColor: Tw.gray400),
      ]),
      EmailDataTable(
        data: _automations,
        columns: _columns(dark),
        filters: [
          EmailTableFilter(key: 'status', label: 'Status'.tr, options: [
            ('Active'.tr, 'active'),
            ('Paused'.tr, 'paused'),
            ('Draft'.tr, 'draft'),
            ('Complete'.tr, 'complete'),
          ]),
          EmailTableFilter(key: 'trigger', label: 'Trigger'.tr, options: [for (final t in _triggerIcons.keys) (t.tr, t)]),
        ],
        rowActions: [
          EmailRowAction('Activate'.tr, (row) => _updateStatus(row['id'], 'active')),
          EmailRowAction('Pause'.tr, (row) => _updateStatus(row['id'], 'paused')),
          // console.log('edit', row) on the web — nothing visible happens.
          EmailRowAction('Edit'.tr, (row) => debugPrint('edit $row')),
          EmailRowAction(
              'Delete'.tr, (row) => setState(() => _automations = _automations.where((a) => a['id'] != row['id']).toList())),
        ],
      ),
      const SizedBox(height: 24),
    ]);
  }

  List<EmailColumn> _columns(bool dark) => [
        EmailColumn(
          key: 'name',
          label: 'Automation Name'.tr,
          sortable: true,
          render: (row) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(jsText(row['name']), style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
            if (jsTruthy(row['description']))
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: Text(jsText(row['description']),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
                ),
              ),
          ]),
        ),
        EmailColumn(
          key: 'trigger',
          label: 'Trigger'.tr,
          sortable: true,
          render: (row) => Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(_triggerIcons[row['trigger']] ?? LucideIcons.bell, size: 16, color: Tw.primary500),
            const SizedBox(width: 6),
            Text(jsTruthy(row['trigger']) ? jsText(row['trigger']) : '—',
                style: twText(14, color: dark ? Tw.gray300 : Tw.gray700)),
          ]),
        ),
        EmailColumn(
          key: 'emails',
          label: 'Emails'.tr,
          render: (row) {
            final n = jsNum(jsTruthy(row['emails']) ? row['emails'] : 0);
            final dots = n.isNaN ? 0 : n.clamp(0, 6).toInt();
            return Row(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < dots; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                Container(width: 8, height: 8, decoration: const BoxDecoration(shape: BoxShape.circle, color: Tw.primary400)),
              ],
              // gap-2 after the (possibly empty) dot group.
              const SizedBox(width: 8),
              Text(jsText(row['emails'] ?? 0),
                  style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700)),
            ]);
          },
        ),
        EmailColumn(
          key: 'sent',
          label: 'Sent'.tr,
          render: (row) => Text(jsText(row['sent'] ?? 0),
              style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
        ),
        EmailColumn(
          key: 'open_rate',
          label: 'Open Rate'.tr,
          render: (row) =>
              RateBar(value: row['open_rate'], fill: Tw.primary500, track: dark ? Tw.gray700 : Tw.gray200, medium: false),
        ),
        EmailColumn(
          key: 'click_rate',
          label: 'Click Rate'.tr,
          render: (row) =>
              RateBar(value: row['click_rate'], fill: Tw.emerald500, track: dark ? Tw.gray700 : Tw.gray200, medium: false),
        ),
        EmailColumn(key: 'status', label: 'Status'.tr, sortable: true, render: (row) => _statusBadge(row['status'], dark)),
        EmailColumn(
          key: 'created_at',
          label: 'Date Created'.tr,
          sortable: true,
          render: (row) => Text(jsTruthy(row['created_at']) ? localeDate(row['created_at']) : '—',
              style: twText(14, color: dark ? Tw.gray400 : Tw.gray600)),
        ),
      ];

  /// STATUS_MAP; unknown statuses read as Draft.
  static Widget _statusBadge(Object? status, bool dark) {
    final (label, icon, bg, fg) = switch (status) {
      'active' => ('Active'.tr, LucideIcons.play, dark ? tw(Tw.emerald900, .3) : Ec.emerald100,
          dark ? Tw.emerald400 : Tw.emerald700),
      'paused' => ('Paused'.tr, LucideIcons.pause, dark ? tw(Ec.yellow900, .3) : Ec.yellow100, dark ? Ec.yellow400 : Ec.yellow700),
      'complete' => ('Complete'.tr, LucideIcons.checkCircle, dark ? tw(Tw.blue900, .3) : Ec.blue100,
          dark ? Ec.blue400 : Tw.blue700),
      _ => ('Draft'.tr, LucideIcons.clock, dark ? Tw.gray800 : Tw.gray100, dark ? Tw.gray400 : Tw.gray600),
    };
    return EmailPill(label: label, icon: icon, bg: bg, fg: fg);
  }
}
