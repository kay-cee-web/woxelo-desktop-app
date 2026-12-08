import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart';
import '../../content/blog/blog_html.dart' show stripHtml;
import '../../projects/widgets/react_project_card.dart' show Tw, twText;
import '../../shell/page_frame.dart';
import 'contact_dialog.dart';
import 'email_api.dart';
import 'email_data_table.dart';
import 'email_pages_api.dart';
import 'email_widgets.dart';
import 'import_contacts_dialog.dart';

/// (EmailMarketing)/contacts/[listId]/page.jsx — one subscriber list's
/// contacts: the list's name, description, contact count and status in the
/// header, "Import contact" (CSV) and "Add contact", then the DataTable with a
/// status filter and Edit / Delete row actions.
///
/// Serves `/contacts/:listId` (Contact Lists → "View Contacts").
class ContactListContactsScreen extends ConsumerStatefulWidget {
  const ContactListContactsScreen({super.key, required this.listId});

  final String listId;

  @override
  ConsumerState<ContactListContactsScreen> createState() => _ContactListContactsScreenState();
}

class _ContactListContactsScreenState extends ConsumerState<ContactListContactsScreen> {
  List<EmailRow> _contacts = const [];
  EmailRow? _listMeta;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ContactListContactsScreen old) {
    super.didUpdateWidget(old);
    if (old.listId != widget.listId) _load();
  }

  /// loadContacts(): page 1 of the list (15 contacts, as the web asks for).
  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final result = await ref.read(emailPagesApiProvider).fetchContacts(listId: widget.listId);
      if (!mounted) return;
      setState(() {
        _contacts = result.contacts;
        if (result.list != null) _listMeta = result.list;
      });
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message.isNotEmpty ? e.message : 'Failed to load contacts.'.tr, error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openAdd([EmailRow? editing]) async {
    final saved = await showContactDialog(context, listId: widget.listId, editing: editing);
    if (saved && mounted) _load();
  }

  Future<void> _openImport() async {
    final imported = await showImportContactsDialog(context, listId: widget.listId);
    if (imported && mounted) _load();
  }

  /// handleDelete: straight away, no confirmation (as on the web).
  Future<void> _delete(EmailRow row) async {
    try {
      final message = await ref.read(emailPagesApiProvider).deleteContact(row['id']);
      if (!mounted) return;
      setState(() => _contacts = _contacts.where((c) => !sameId(c['id'], row['id'])).toList());
      showToast(context, message);
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message.isNotEmpty ? e.message : 'Failed to delete contact.'.tr, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final meta = _listMeta;
    final listActive = meta != null && (meta['status'] == 1 || meta['status'] == 'active');
    final description = meta == null ? '' : stripHtml(jsText(meta['description']), 100000);

    return PageFrame(children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 32),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(meta != null ? jsText(meta['name']) : 'Contacts Management'.tr,
                  style: twText(36, lineHeight: 40, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
              const SizedBox(height: 4),
              if (meta != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    if (description.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Text(description, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
                      ),
                    _MetaPill(
                      icon: LucideIcons.users,
                      label: '{count} contacts'.trf({'count': jsText(meta['contacts_count'] ?? _contacts.length)}),
                      bg: dark ? tw(Tw.primary900, .3) : Tw.primary100,
                      fg: dark ? Tw.primary400 : Tw.primary700,
                    ),
                    _MetaPill(
                      icon: LucideIcons.checkCircle,
                      label: listActive ? 'Active'.tr : 'Draft'.tr,
                      bg: listActive ? (dark ? tw(Tw.emerald900, .3) : Ec.emerald100) : (dark ? Tw.gray700 : Tw.gray100),
                      fg: listActive ? (dark ? Tw.emerald400 : Tw.emerald700) : (dark ? Tw.gray300 : Tw.gray600),
                    ),
                  ]),
                )
              else
                Text('Manage and Organize Your Contact Information Efficiently'.tr,
                    style: twText(16, color: dark ? Tw.gray400 : Tw.gray600)),
            ]),
          ),
          const SizedBox(width: 12),
          _OutlinePillButton(label: 'Import contact'.tr, icon: LucideIcons.upload, onTap: _openImport),
          const SizedBox(width: 12),
          EmailPillButton(label: 'Add contact'.tr, iconSize: 16, onTap: () => _openAdd()),
        ]),
      ),
      if (_loading)
        const SkeletonRows(widths: [100, 100, 160, 110, 70, 90], count: 6)
      else if (_contacts.isEmpty)
        BouncingEmptyState(
          icon: LucideIcons.users,
          title: 'No contacts yet'.tr,
          description: 'Add your first contact manually or import a CSV file to get started.'.tr,
          circle: Tw.primary50,
          circleDark: tw(Tw.primary900, .2),
          iconColor: Tw.primary400,
          iconDarkColor: Tw.primary500,
          dot: Tw.primary300,
        )
      else
        EmailDataTable(
          title: 'Contact List'.tr,
          data: _contacts,
          columns: _columns(dark),
          filters: [
            EmailTableFilter(
                key: 'status',
                label: 'Contact status'.tr,
                options: [('Active'.tr, 'active'), ('Inactive'.tr, 'inactive')]),
          ],
          rowActions: [
            EmailRowAction('Edit'.tr, (row) => _openAdd(row)),
            EmailRowAction('Delete'.tr, _delete),
          ],
        ),
      const SizedBox(height: 24),
    ]);
  }

  List<EmailColumn> _columns(bool dark) => [
        EmailColumn(
          key: 'first_name',
          label: 'First Name'.tr,
          sortable: true,
          render: (row) => Text(jsTruthy(row['first_name']) ? jsText(row['first_name']) : '—',
              style: twText(14, weight: FontWeight.w500, color: dark ? Tw.white : Tw.gray900)),
        ),
        EmailColumn(key: 'last_name', label: 'Last Name'.tr, sortable: true),
        EmailColumn(key: 'email', label: 'Email'.tr, sortable: true),
        EmailColumn(
          key: 'phone',
          label: 'Phone'.tr,
          sortable: true,
          render: (row) => Text(jsTruthy(row['phone']) ? jsText(row['phone']) : '—',
              style: twText(14, color: dark ? Tw.gray300 : Tw.gray700)),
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

  static Widget _statusBadge(Object? status, bool dark) {
    final active = status == 'active' || status == 1;
    return EmailPill(
      label: active ? 'Active'.tr : 'Inactive'.tr,
      icon: active ? LucideIcons.checkCircle : LucideIcons.circleX,
      bg: active ? (dark ? tw(Tw.emerald900, .3) : Ec.emerald100) : (dark ? tw(Tw.red900, .3) : Ec.red100),
      fg: active ? (dark ? Tw.emerald400 : Tw.emerald700) : (dark ? Tw.red400 : Tw.red700),
    );
  }
}

/// `inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full text-xs font-semibold`.
class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.icon, required this.label, required this.bg, required this.fg});

  final IconData icon;
  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 4),
          Text(label, style: twText(12, weight: FontWeight.w600, color: fg)),
        ]),
      );
}

/// `px-5 py-2 border-2 border-primary-600 text-primary-600 hover:bg-primary-50 rounded-full font-semibold`.
class _OutlinePillButton extends StatelessWidget {
  const _OutlinePillButton({required this.label, required this.icon, required this.onTap});

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: onTap,
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        decoration: BoxDecoration(
          color: hover ? (dark ? tw(Tw.primary900, .2) : Tw.primary50) : null,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Tw.primary600, width: 2),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: Tw.primary600),
          const SizedBox(width: 8),
          Text(label, style: twText(16, weight: FontWeight.w600, color: Tw.primary600)),
        ]),
      ),
    );
  }
}
