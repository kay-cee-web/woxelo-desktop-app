import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart' show showToast;
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/tw_breakpoints.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, showConfirmDialog, twText;
import '../../resell/resell_api.dart';
import '../../tools/email/email_data_table.dart';
import '../../tools/email/email_widgets.dart' show localeDate;
import '../account/account_widgets.dart';
import '../settings_shared.dart';

/// Seats on the invite card's progress bar. Hard-coded on the web too.
const _seats = 5;

/// (components)/settings/ResellPanel.jsx: "Resell" tab. The standalone resell
/// page without its page layout: counts, invite by email and the members
/// DataTable (fetchResells / createResell / deleteResell via [ResellApi]).
class ResellPanel extends ConsumerStatefulWidget {
  const ResellPanel({super.key});

  @override
  ConsumerState<ResellPanel> createState() => _ResellPanelState();
}

class _ResellPanelState extends ConsumerState<ResellPanel> {
  final _email = TextEditingController();
  List<ResellRow> _members = const [];
  bool _loading = true;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _email.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rows = await ref.read(resellApiProvider).fetchAll();
      if (mounted) setState(() => _members = rows);
    } on ApiException {
      if (mounted) {
        setState(() => _members = const []);
        showToast(context, 'Failed to load resell accounts.'.tr, error: true);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _invite() async {
    final email = _email.text.trim();
    if (email.isEmpty) {
      showToast(context, 'Please enter a valid email address.'.tr, error: true);
      return;
    }
    setState(() => _submitting = true);
    try {
      final message = await ref.read(resellApiProvider).invite(email);
      if (!mounted) return;
      showToast(context, message.isNotEmpty ? message : '{email} has been invited to resell.'.trf({'email': email}));
      final rows = await ref.read(resellApiProvider).fetchAll().catchError((_) => <ResellRow>[]);
      if (!mounted) return;
      setState(() => _members = rows);
      _email.clear();
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message.isNotEmpty ? e.message : 'Could not send invitation.'.tr, error: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  /// The web removes the row and reports success whatever the server said
  /// (deleteResell never throws); here a failed delete keeps the row and
  /// shows the server's reason, as the resell page port does.
  Future<void> _delete(ResellRow member) async {
    await showConfirmDialog(
      context,
      title: 'Remove resell member'.tr,
      message: 'Remove {email} from resell accounts?'.trf({'email': member['email']}),
      confirmLabel: 'Remove'.tr,
      onConfirm: () async {
        try {
          await ref.read(resellApiProvider).delete(member['id'] as Object);
          if (!mounted) return;
          setState(() => _members = _members.where((m) => m['id'] != member['id']).toList());
          showToast(context, 'Resell account removed.'.tr);
        } on ApiException catch (e) {
          if (mounted) {
            showToast(context, e.message.isNotEmpty ? e.message : 'Failed to remove resell account.'.tr, error: true);
          }
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final active = _members.where((m) => resellIsActive(m['status'])).length;
    final pending = _members.where((m) => !resellIsActive(m['status']) && !resellIsInactive(m['status'])).length;
    final cols = twColumns(context, base: 1, sm: 3);

    final stats = [
      SettingsStatCard(icon: LucideIcons.users, label: 'Total Members'.tr, value: '${_members.length}'),
      SettingsStatCard(
          icon: LucideIcons.shieldCheck, label: 'Active'.tr, value: '$active', variant: StatVariant.emerald),
      SettingsStatCard(icon: LucideIcons.userPlus, label: 'Pending'.tr, value: '$pending', variant: StatVariant.amber),
    ];

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (cols == 1)
        for (final (i, s) in stats.indexed) ...[if (i > 0) const SizedBox(height: 16), s]
      else
        Row(children: [
          for (final (i, s) in stats.indexed) ...[if (i > 0) const SizedBox(width: 16), Expanded(child: s)],
        ]),
      const SizedBox(height: 32),
      _inviteCard(dark, active),
      const SizedBox(height: 32),
      if (_loading)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 128),
          child: Center(
            child: SizedBox(
              width: 36,
              height: 36,
              child: CircularProgressIndicator(
                strokeWidth: 3,
                color: Tw.primary600,
                backgroundColor: dark ? Tw.gray700 : Tw.gray100,
              ),
            ),
          ),
        )
      else
        EmailDataTable(
          title: 'Resell Members'.tr,
          data: _members,
          listByDefault: true,
          columns: _columns(dark),
        ),
    ]);
  }

  Widget _inviteCard(bool dark, int active) {
    final canSend = !_submitting && _email.text.trim().isNotEmpty;
    final wide = MediaQuery.sizeOf(context).width >= 640;
    OutlineInputBorder outline(Color c, [double w = 1]) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide(color: c, width: w));
    final border = dark ? Tw.gray600 : Tw.gray200;
    final input = TextField(
      controller: _email,
      enabled: !_submitting,
      keyboardType: TextInputType.emailAddress,
      onSubmitted: (_) => _invite(),
      style: twText(14, color: dark ? Tw.white : Tw.gray900),
      decoration: InputDecoration(
        hintText: 'partner@example.com',
        hintStyle: twText(14, color: dark ? Tw.gray500 : Tw.gray400),
        isDense: true,
        filled: true,
        fillColor: dark ? Tw.gray700 : Tw.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        border: outline(border),
        enabledBorder: outline(border),
        disabledBorder: outline(border),
        focusedBorder: outline(Tw.primary500, 2),
      ),
    );
    final button = AccountButton(
      label: 'Send Invite'.tr,
      icon: LucideIcons.send,
      iconSize: 15,
      busy: _submitting,
      radius: 6,
      minWidth: 130,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 11),
      disabledColor: dark ? Tw.gray600 : Tw.gray300,
      onTap: canSend ? _invite : null,
    );

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: settingsCardDecoration(context),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text('Invite a Resell Member'.tr,
                style: twText(16, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
          ),
          Text('{used}/{total} seats used'.trf({'used': active, 'total': _seats}),
              style: twText(12, weight: FontWeight.w500, color: dark ? Tw.gray500 : Tw.gray400)),
        ]),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: SizedBox(
            height: 6,
            child: Stack(children: [
              Container(color: dark ? Tw.gray700 : Tw.gray100),
              AnimatedFractionallySizedBox(
                duration: const Duration(milliseconds: 500),
                widthFactor: (active / _seats).clamp(0.0, 1.0),
                child: Container(
                  decoration: BoxDecoration(color: Tw.primary600, borderRadius: BorderRadius.circular(999)),
                ),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 20),
        Text('Email Address'.tr, style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700)),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 672),
          child: wide
              ? Row(children: [Expanded(child: input), const SizedBox(width: 12), button])
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [input, const SizedBox(height: 12), button]),
        ),
      ]),
    );
  }

  List<EmailColumn> _columns(bool dark) => [
        EmailColumn(
          key: 'email',
          label: 'Member'.tr,
          sortable: true,
          render: (row) => Row(mainAxisSize: MainAxisSize.min, children: [
            MemberAvatar(email: '${row['email'] ?? ''}'),
            const SizedBox(width: 12),
            Flexible(
              child: Text('${row['email'] ?? ''}',
                  overflow: TextOverflow.ellipsis, style: twText(12, color: dark ? Tw.gray500 : Tw.gray400)),
            ),
          ]),
        ),
        EmailColumn(
          key: 'license_code',
          label: 'License Code'.tr,
          render: (row) {
            final code = row['license_code'];
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(color: dark ? Tw.gray700 : Tw.gray100, borderRadius: BorderRadius.circular(4)),
              child: Text(code == null || '$code'.isEmpty ? '—' : '$code',
                  style: twText(12, color: dark ? Tw.gray300 : Tw.gray700).copyWith(fontFamily: 'monospace')),
            );
          },
        ),
        EmailColumn(
            key: 'status', label: 'Status'.tr, sortable: true, render: (row) => SettingsStatusBadge(status: row['status'])),
        EmailColumn(
          key: 'created_at',
          label: 'Joined'.tr,
          sortable: true,
          render: (row) => Text(row['created_at'] == null ? 'N/A'.tr : localeDate(row['created_at']),
              style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
        ),
        EmailColumn(
          key: 'actions',
          label: 'Action'.tr,
          render: (row) => Hoverable(
            tooltip: 'Remove'.tr,
            onTap: () => _delete(row),
            builder: (hover) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: hover ? (dark ? Tw.red900 : Tw.red50) : null,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(LucideIcons.trash2,
                  size: 14, color: hover ? (dark ? Tw.red300 : Tw.red700) : (dark ? Tw.red400 : Tw.red500)),
            ),
          ),
        ),
      ];
}
