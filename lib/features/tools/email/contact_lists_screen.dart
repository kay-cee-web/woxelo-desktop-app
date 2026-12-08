import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/navigation/app_links.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, twText;
import '../../shell/page_frame.dart';
import 'contact_list_dialog.dart';
import 'email_api.dart';
import 'email_data_table.dart';
import 'email_widgets.dart';

/// (EmailMarketing)/contact-lists/page.jsx — "List Management".
class ContactListsScreen extends ConsumerStatefulWidget {
  const ContactListsScreen({super.key});

  @override
  ConsumerState<ContactListsScreen> createState() => _ContactListsScreenState();
}

class _ContactListsScreenState extends ConsumerState<ContactListsScreen> {
  Future<void> _openModal([EmailRow? editing]) async {
    final saved = await showContactListDialog(context, editing: editing);
    if (saved && mounted) ref.read(contactListsProvider.notifier).reload();
  }

  /// handleDelete — straight away, no confirmation (as on the web).
  Future<void> _delete(EmailRow row) async {
    try {
      final message = await ref.read(emailApiProvider).deleteContactList(row['id']);
      ref.read(contactListsProvider.notifier).removed(row['id']);
      if (mounted) showToast(context, message);
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message.isNotEmpty ? e.message : 'Failed to delete list.'.tr, error: true);
    }
  }

  static int _contacts(EmailRow l) => jsNum(l['contacts'] ?? l['contacts_count'] ?? 0).toInt();

  @override
  Widget build(BuildContext context) {
    ref.listen(contactListsProvider, (_, next) {
      if (next is AsyncError && !next.isLoading) {
        final e = next.error;
        showToast(context, e is ApiException && e.message.isNotEmpty ? e.message : 'Failed to load contact lists.'.tr,
            error: true);
      }
    });
    final dark = context.isDark;
    final async = ref.watch(contactListsProvider);
    final lists = async.value ?? const <EmailRow>[];
    final loading = async.isLoading;

    final total = lists.fold<num>(0, (s, l) => s + jsNum(l['contacts'] ?? l['contacts_count'] ?? 0));
    final stats = [
      ('Total Lists'.tr, '${lists.length}', Tw.primary600),
      ('Total Subscribers'.tr, jsText(total), Ec.blue600),
      ('Active Lists'.tr, '${lists.where((l) => l['status'] == 1).length}', Tw.emerald600),
    ];

    return PageFrame(children: [
      EmailPageHeader(
        crumb: 'Contact Lists'.tr,
        title: 'List Management'.tr,
        subtitle: 'Organize and Manage Your Subscriber Lists for Targeted Campaigns'.tr,
        actions: [EmailPillButton(label: 'Create List'.tr, onTap: () => _openModal())],
      ),
      EmailStatsGrid(columns: 3, children: [
        for (final (label, value, color) in stats)
          EmailStatCard(
            label: label,
            value: value,
            valueColor: color,
            loading: loading,
            skeletonHeight: 28,
            skeletonWidth: 40,
          ),
      ]),
      if (loading)
        const SkeletonRows(widths: [60, 180, 80, 70, 90])
      else if (lists.isEmpty)
        BouncingEmptyState(
          icon: LucideIcons.users,
          title: 'No lists yet'.tr,
          description: 'Create your first subscriber list to start organizing your contacts for campaigns.'.tr,
          circle: Tw.blue50,
          circleDark: tw(Tw.blue900, .2),
          iconColor: Ec.blue400,
          iconDarkColor: Tw.blue500,
          dot: Tw.blue300,
        )
      else
        EmailDataTable(
          data: lists,
          shouldHaveHeader: false,
          columns: _columns(dark),
          rowActions: [
            // ContactListContactsScreen; in-app once /contacts/:listId is routed.
            EmailRowAction('View Contacts'.tr, (row) => AppLinks.open(context, '/contacts/${jsText(row['id'])}')),
            EmailRowAction('Edit'.tr, _openModal),
            EmailRowAction('Delete'.tr, _delete),
          ],
        ),
      const SizedBox(height: 24),
    ]);
  }

  List<EmailColumn> _columns(bool dark) => [
        EmailColumn(key: 'id', label: 'List ID'.tr, sortable: true),
        EmailColumn(key: 'name', label: 'Name'.tr, sortable: true),
        EmailColumn(
          key: 'contacts',
          label: 'Contacts'.tr,
          sortable: true,
          render: (row) => Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(LucideIcons.users, size: 16, color: Tw.gray400),
            const SizedBox(width: 6),
            Text('${_contacts(row)}',
                style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
          ]),
        ),
        EmailColumn(
          key: 'status',
          label: 'Status'.tr,
          sortable: true,
          render: (row) {
            final active = row['status'] == 'active' || row['status'] == 1;
            return active
                ? EmailPill(
                    label: 'Active'.tr,
                    icon: LucideIcons.checkCircle,
                    bg: dark ? tw(Tw.emerald900, .3) : Ec.emerald100,
                    fg: dark ? Tw.emerald400 : Tw.emerald700)
                : EmailPill(
                    label: 'Draft'.tr,
                    icon: LucideIcons.clock,
                    bg: dark ? Tw.gray700 : Tw.gray100,
                    fg: dark ? Tw.gray300 : Tw.gray600);
          },
        ),
        EmailColumn(
          key: 'description',
          label: 'Description'.tr,
          render: (row) => Text(jsTruthy(row['description']) ? jsText(row['description']) : '—',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
        ),
        EmailColumn(
          key: 'created_at',
          label: 'Date Created'.tr,
          sortable: true,
          render: (row) => Text(jsTruthy(row['created_at']) ? localeDate(row['created_at']) : '—',
              style: twText(14, color: dark ? Tw.gray400 : Tw.gray600)),
        ),
      ];
}
