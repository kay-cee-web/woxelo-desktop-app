import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/navigation/app_links.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, TwButton, twText;
import '../../shell/page_frame.dart';
import 'create_campaign_dialog.dart';
import 'email_api.dart';
import 'email_data_table.dart';
import 'email_widgets.dart';

/// (EmailMarketing)/email-campaigns/page.jsx — "Email Campaign Management".
class EmailCampaignsScreen extends ConsumerStatefulWidget {
  const EmailCampaignsScreen({super.key});

  @override
  ConsumerState<EmailCampaignsScreen> createState() => _EmailCampaignsScreenState();
}

/// `(row.subject || '').replace(/^"|"$/g, '')`.
String cleanSubject(Object? subject) => (jsTruthy(subject) ? jsText(subject) : '').replaceAll(RegExp(r'^"|"$'), '');

class _EmailCampaignsScreenState extends ConsumerState<EmailCampaignsScreen> {
  Object? _deletingId;
  List<Object> _selectedIds = const [];
  bool _bulkDeleting = false;

  Future<void> _confirmDelete(EmailRow row) async {
    final subject = cleanSubject(row['subject']);
    final ok = await _showDeleteConfirm(
      context,
      title: 'Delete Campaign'.tr,
      question: 'Are you sure you want to delete {target}?'.tr,
      bold: '“${subject.isEmpty ? 'this campaign'.tr : subject}”',
      confirmLabel: 'Delete'.tr,
    );
    if (!ok || !mounted) return;
    setState(() => _deletingId = row['id']);
    try {
      final message = await ref.read(emailApiProvider).deleteEmailCampaign(row['id']);
      ref.read(emailCampaignsProvider.notifier).removed([row['id']]);
      if (mounted) showToast(context, message);
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message.isNotEmpty ? e.message : 'Failed to delete campaign'.tr, error: true);
    } finally {
      if (mounted) setState(() => _deletingId = null);
    }
  }

  Future<void> _confirmBulkDelete() async {
    final n = _selectedIds.length;
    final ok = await _showDeleteConfirm(
      context,
      title: 'Delete {n} Campaigns'.trf({'n': n}),
      question: 'Are you sure you want to delete {target}?'.tr,
      bold: n > 1 ? '{n} selected campaigns'.trf({'n': n}) : '{n} selected campaign'.trf({'n': n}),
      confirmLabel: 'Delete All'.tr,
    );
    if (!ok || !mounted || _selectedIds.isEmpty) return;
    final ids = _selectedIds;
    setState(() => _bulkDeleting = true);
    try {
      final message = await ref.read(emailApiProvider).deleteEmailCampaignsBulk(ids);
      ref.read(emailCampaignsProvider.notifier).removed(ids);
      if (mounted) {
        showToast(context, message);
        setState(() => _selectedIds = const []);
      }
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message.isNotEmpty ? e.message : 'Failed to delete campaigns'.tr, error: true);
    } finally {
      if (mounted) setState(() => _bulkDeleting = false);
    }
  }

  void _edit(EmailRow row) {
    final slug = row['slug'];
    if (!jsTruthy(slug)) {
      showToast(context, 'This campaign does not have an editor link'.tr, error: true);
      return;
    }
    AppLinks.open(context, '/email-editor/${jsText(slug)}');
  }

  Future<void> _openCreate() => showCreateCampaignDialog(context);

  @override
  Widget build(BuildContext context) {
    ref.listen(emailCampaignsProvider, (_, next) {
      if (next is AsyncError && !next.isLoading) {
        final e = next.error;
        showToast(context, e is ApiException && e.message.isNotEmpty ? e.message : 'Failed to load email campaigns'.tr,
            error: true);
      }
    });
    final dark = context.isDark;
    final async = ref.watch(emailCampaignsProvider);
    final pageData = async.value;
    final campaigns = pageData?.campaigns ?? const <EmailRow>[];
    final pagination = pageData?.pagination ?? const EmailPagination();

    final totalDelivered =
        campaigns.fold<num>(0, (s, c) => s + jsNum(_or3(c['recipients'], c['delivered'], 0)));
    final avgOpenRate = campaigns.isEmpty
        ? 0
        : (campaigns.fold<num>(0, (s, c) => s + jsNum(jsTruthy(c['open_rate']) ? c['open_rate'] : 0)) / campaigns.length)
            .round();

    final stats = [
      ('Total Campaigns'.tr, jsText(pagination.total != 0 ? pagination.total : campaigns.length), LucideIcons.send,
          Tw.primary50, Tw.primary600),
      ('Emails Delivered'.tr, jsText(totalDelivered), LucideIcons.barChart2, Tw.blue50, Ec.blue600),
      ('Avg. Open Rate'.tr, '$avgOpenRate%', LucideIcons.trendingUp, Tw.emerald50, Tw.emerald600),
      ('Active Campaigns'.tr, '${campaigns.where((c) => c['status'] == 'active' || c['status'] == 1).length}',
          LucideIcons.users, Ec.orange50, Ec.orange600),
    ];

    return PageFrame(children: [
      EmailPageHeader(
        crumb: 'Email Campaigns'.tr,
        title: 'Email Campaign Management'.tr,
        subtitle: 'Strategize, Create, and Monitor Your Marketing Campaigns Effectively'.tr,
        actions: [
          if (_selectedIds.isNotEmpty)
            EmailPillButton(
              label: 'Delete Selected ({count})'.trf({'count': _selectedIds.length}),
              icon: LucideIcons.trash2,
              iconSize: 16,
              color: Tw.red600,
              hoverColor: Tw.red700,
              busy: _bulkDeleting,
              onTap: _bulkDeleting ? null : _confirmBulkDelete,
            ),
          EmailPillButton(label: 'Create Email Campaign'.tr, onTap: _openCreate),
        ],
      ),
      EmailStatsGrid(columns: 4, children: [
        for (final (label, value, icon, bg, fg) in stats)
          // The icon tiles keep their light tint in dark mode, as on the web.
          EmailStatCard(
            label: label,
            value: value,
            icon: icon,
            iconBg: bg,
            iconFg: fg,
            valueDarkColor: Tw.gray200,
            labelDarkColor: Tw.gray400,
          ),
      ]),
      EmailDataTable(
        title: 'Email Campaigns'.tr,
        data: campaigns,
        columns: _columns(dark),
        filters: [
          EmailTableFilter(key: 'status', label: 'Campaign status'.tr, options: [
            ('Draft'.tr, 'draft'),
            ('Pending'.tr, 'pending'),
            ('Active'.tr, 'active'),
            ('Sent'.tr, 'sent'),
            ('Paused'.tr, 'paused'),
            ('Archived'.tr, 'archived'),
          ]),
        ],
        onSelectionChange: (ids) {
          if (mounted) setState(() => _selectedIds = ids);
        },
      ),
      const SizedBox(height: 24),
    ]);
  }

  /// `a || b || c`.
  static Object? _or3(Object? a, Object? b, Object c) => jsTruthy(a) ? a : (jsTruthy(b) ? b : c);

  List<EmailColumn> _columns(bool dark) => [
        EmailColumn(
          key: 'subject',
          label: 'Subject'.tr,
          sortable: true,
          render: (row) => ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Text(cleanSubject(row['subject']),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray100 : Tw.gray900)),
          ),
        ),
        EmailColumn(
          key: 'delivered',
          label: 'Delivered'.tr,
          sortable: true,
          render: (row) => Text(jsText(row['recipients'] ?? row['delivered'] ?? 0),
              style: twText(14, weight: FontWeight.w600, color: dark ? Tw.gray200 : Tw.gray900)),
        ),
        EmailColumn(
            key: 'open_rate', label: 'Open Rate'.tr, render: (row) => RateBar(value: row['open_rate'], fill: Tw.primary500)),
        EmailColumn(
            key: 'click_rate', label: 'Click Rate'.tr, render: (row) => RateBar(value: row['click_rate'], fill: Tw.blue500)),
        EmailColumn(
          key: 'unsubscribers',
          label: 'Unsubscribers'.tr,
          render: (row) =>
              Text(jsText(row['unsubscribers'] ?? 0), style: twText(14, color: dark ? Tw.gray400 : Tw.gray600)),
        ),
        EmailColumn(key: 'status', label: 'Status'.tr, sortable: true, render: (row) => _statusBadge(row['status'], dark)),
        EmailColumn(
          key: 'updated_at',
          label: 'Last Updated'.tr,
          sortable: true,
          render: (row) => Text(jsTruthy(row['updated_at']) ? localeDateTime(row['updated_at']) : '—',
              style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
        ),
        EmailColumn(key: 'actions', label: 'Actions'.tr, render: (row) => _actions(row, dark)),
      ];

  static Widget _statusBadge(Object? status, bool dark) {
    final normalized = status is num
        ? (status == 1 ? 'sent' : 'draft')
        : (jsTruthy(status) ? jsToString(status) : 'draft').trim().toLowerCase();
    final (bg, fg) = statusPillColors(normalized, dark);
    final label = switch (normalized) {
      'draft' => 'Draft'.tr,
      'pending' => 'Pending'.tr,
      'active' => 'Active'.tr,
      'sent' => 'Sent'.tr,
      'paused' => 'Paused'.tr,
      'archived' => 'Archived'.tr,
      '' => '',
      // An unknown server status shows as the server sent it, capitalised.
      _ => normalized[0].toUpperCase() + normalized.substring(1),
    };
    return EmailPill(label: label, bg: bg, fg: fg);
  }

  Widget _actions(EmailRow row, bool dark) {
    final hasSlug = jsTruthy(row['slug']);
    final deleting = _deletingId != null && sameId(_deletingId, row['id']);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Opacity(
        opacity: hasSlug ? 1 : .4,
        child: TwButton(
          tooltip: hasSlug ? 'Open in email editor'.tr : 'No editor link available'.tr,
          onTap: hasSlug ? () => _edit(row) : null,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          color: dark ? tw(Tw.blue900, .3) : Tw.blue50,
          hoverColor: dark ? tw(Tw.blue900, .5) : Ec.blue100,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(LucideIcons.pencil, size: 14, color: dark ? Tw.blue300 : Tw.blue700),
            const SizedBox(width: 6),
            Text('Edit'.tr, style: twText(12, weight: FontWeight.w500, color: dark ? Tw.blue300 : Tw.blue700)),
          ]),
        ),
      ),
      const SizedBox(width: 8),
      Opacity(
        opacity: deleting ? .5 : 1,
        child: TwButton(
          tooltip: 'Delete campaign'.tr,
          onTap: deleting ? null : () => _confirmDelete(row),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          color: dark ? tw(Tw.red900, .3) : null,
          hoverColor: dark ? tw(Tw.red900, .5) : Tw.red50,
          child: deleting
              ? SpinIcon(size: 14, color: dark ? Tw.red300 : Tw.red700)
              : Icon(LucideIcons.trash2, size: 14, color: dark ? Tw.red300 : Tw.red700),
        ),
      ),
    ]);
  }
}

// ── Delete confirm ───────────────────────────────────────────────────────────

/// The page's own `bg-black/40 backdrop-blur-sm` confirm with a red Trash2
/// badge, Cancel and a red confirm button. Resolves true on confirm; it
/// closes before the request runs, as on the web.
Future<bool> _showDeleteConfirm(
  BuildContext context, {
  required String title,
  required String question,
  required String bold,
  required String confirmLabel,
}) async {
  final ok = await showEmailDialog<bool>(
    context,
    barrierColor: const Color(0x66000000),
    padding: const EdgeInsets.symmetric(horizontal: 16),
    builder: (context) {
      final dark = context.isDark;
      // [question] is one translated sentence with {target} where [bold] goes.
      final parts = question.split('{target}');
      Widget button(String label, {required bool danger, required VoidCallback onTap, bool autofocus = false}) =>
          Expanded(
            child: TwButton(
              autofocus: autofocus,
              onTap: onTap,
              radius: 12,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              alignment: Alignment.center,
              color: danger ? Tw.red600 : (dark ? Tw.gray800 : Tw.gray100),
              hoverColor: danger ? Tw.red700 : (dark ? Tw.gray700 : Tw.gray200),
              child: Text(label,
                  style: twText(14,
                      weight: FontWeight.w500, color: danger ? Tw.white : (dark ? Tw.gray300 : Tw.gray700))),
            ),
          );
      return EmailModalCard(
        width: 384,
        darkColor: Tw.gray900,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(shape: BoxShape.circle, color: dark ? tw(Tw.red900, .3) : Ec.red100),
                child: Icon(LucideIcons.trash2, size: 20, color: dark ? Tw.red400 : Tw.red600),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.gray100 : Tw.gray900)),
                  const SizedBox(height: 2),
                  Text('This action cannot be undone.'.tr, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
                ]),
              ),
            ]),
            const SizedBox(height: 16),
            Text.rich(
              TextSpan(
                style: twText(14, lineHeight: 14 * 1.625, color: dark ? Tw.gray300 : Tw.gray600),
                children: [
                  TextSpan(text: parts.first),
                  TextSpan(
                      text: bold,
                      style: TextStyle(fontWeight: FontWeight.w600, color: dark ? Tw.gray100 : Tw.gray900)),
                  TextSpan(text: parts.length > 1 ? parts.sublist(1).join() : ''),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Row(children: [
              button('Cancel'.tr, danger: false, autofocus: true, onTap: () => Navigator.of(context).pop(false)),
              const SizedBox(width: 12),
              button(confirmLabel, danger: true, onTap: () => Navigator.of(context).pop(true)),
            ]),
          ]),
        ),
      );
    },
  );
  return ok ?? false;
}
