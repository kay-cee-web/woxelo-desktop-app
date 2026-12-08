import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, twText;
import '../../shell/page_frame.dart';
import 'email_api.dart';
import 'email_data_table.dart';
import 'email_widgets.dart';
import 'mail_account_dialog.dart';

/// (EmailMarketing)/mail-accounts/page.jsx — "Mailing Accounts Management".
class MailAccountsScreen extends ConsumerStatefulWidget {
  const MailAccountsScreen({super.key});

  @override
  ConsumerState<MailAccountsScreen> createState() => _MailAccountsScreenState();
}

class _MailAccountsScreenState extends ConsumerState<MailAccountsScreen> {
  Future<void> _openModal([EmailRow? editing]) async {
    final saved = await showMailAccountDialog(context, editing: editing);
    // handleSaved: reload to reflect server state.
    if (saved && mounted) ref.read(mailAccountsProvider.notifier).reload();
  }

  /// handleDelete — straight away, no confirmation (as on the web).
  Future<void> _delete(EmailRow row) async {
    try {
      final message = await ref.read(emailApiProvider).deleteMailAccount(row['id']);
      ref.read(mailAccountsProvider.notifier).removed(row['id']);
      if (mounted) showToast(context, message);
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message.isNotEmpty ? e.message : 'Failed to delete mail account.'.tr, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(mailAccountsProvider, (_, next) {
      if (next is AsyncError && !next.isLoading) {
        final e = next.error;
        showToast(context, e is ApiException && e.message.isNotEmpty ? e.message : 'Failed to load mail accounts.'.tr,
            error: true);
      }
    });
    final dark = context.isDark;
    final async = ref.watch(mailAccountsProvider);
    final accounts = async.value ?? const <EmailRow>[];
    final loading = async.isLoading;

    final stats = [
      (
        'Total Accounts'.tr,
        accounts.length,
        LucideIcons.server,
        dark ? tw(Tw.primary900, .2) : Tw.primary50,
        Tw.primary600,
      ),
      (
        'Active'.tr,
        accounts.where((a) => a['status'] == 'active').length,
        LucideIcons.checkCircle,
        dark ? tw(Tw.emerald900, .2) : Tw.emerald50,
        Tw.emerald600,
      ),
      (
        'Inactive'.tr,
        accounts.where((a) => a['status'] == 'inactive').length,
        LucideIcons.circleX,
        dark ? tw(Tw.red900, .2) : Tw.red50,
        Tw.red600,
      ),
    ];

    return PageFrame(children: [
      EmailPageHeader(
        crumb: 'Mail Accounts'.tr,
        title: 'Mailing Accounts Management'.tr,
        subtitle: 'Efficiently Organize and Oversee Your Email Accounts and Campaigns'.tr,
        actions: [EmailPillButton(label: 'Add Mailing Account'.tr, onTap: () => _openModal())],
      ),
      EmailStatsGrid(columns: 3, children: [
        for (final (label, value, icon, bg, fg) in stats)
          EmailStatCard(label: label, value: '$value', icon: icon, iconBg: bg, iconFg: fg, loading: loading),
      ]),
      if (loading)
        const SkeletonRows(widths: [120, 160, 80, 50, 90, 70, 90])
      else if (accounts.isEmpty)
        BouncingEmptyState(
          icon: LucideIcons.mail,
          title: 'No mail accounts yet'.tr,
          description: 'Add your first SMTP account to start sending emails from your campaigns.'.tr,
          circle: Tw.primary50,
          circleDark: tw(Tw.primary900, .2),
          iconColor: Tw.primary400,
          iconDarkColor: Tw.primary500,
          dot: Tw.primary300,
        )
      else
        EmailDataTable(
          data: accounts,
          shouldHaveHeader: false,
          columns: _columns(dark),
          rowActions: [
            EmailRowAction('Edit'.tr, _openModal),
            EmailRowAction('Delete'.tr, _delete),
          ],
        ),
      const SizedBox(height: 24),
    ]);
  }

  List<EmailColumn> _columns(bool dark) => [
        EmailColumn(key: 'host', label: 'Host'.tr, sortable: true),
        EmailColumn(key: 'username', label: 'Username'.tr, sortable: true),
        EmailColumn(
          key: 'password',
          label: 'Password'.tr,
          render: (_) => Text('••••••••',
              style: twText(14, color: Tw.gray400).copyWith(fontFamily: 'monospace', letterSpacing: 1.4)),
        ),
        EmailColumn(key: 'port', label: 'Port'.tr, sortable: true),
        EmailColumn(key: 'encryption_type', label: 'Encryption'.tr, sortable: true),
        EmailColumn(
          key: 'sendername',
          label: 'Sender Name'.tr,
          sortable: true,
          render: (row) => Text(jsTruthy(row['sendername']) ? jsText(row['sendername']) : '—'),
        ),
        EmailColumn(
          key: 'senderemail',
          label: 'Sender Email'.tr,
          sortable: true,
          render: (row) => Text(jsTruthy(row['senderemail']) ? jsText(row['senderemail']) : '—'),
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

  /// getStatusBadge: active / inactive / anything else → Pending.
  static Widget _statusBadge(Object? status, bool dark) {
    final (label, icon, bg, fg) = switch (status) {
      'active' => ('Active'.tr, LucideIcons.checkCircle, dark ? tw(Tw.emerald900, .3) : Ec.emerald100,
          dark ? Tw.emerald400 : Tw.emerald700),
      'inactive' => ('Inactive'.tr, LucideIcons.circleX, dark ? tw(Tw.red900, .3) : Ec.red100, dark ? Tw.red400 : Tw.red700),
      _ => ('Pending'.tr, LucideIcons.clock, dark ? tw(Ec.yellow900, .3) : Ec.yellow100, dark ? Ec.yellow400 : Ec.yellow700),
    };
    return EmailPill(label: label, icon: icon, bg: bg, fg: fg);
  }
}
