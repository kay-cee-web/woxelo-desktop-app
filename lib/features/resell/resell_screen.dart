import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/form_widgets.dart' show showToast;
import '../../core/widgets/hoverable.dart';
import '../../core/widgets/tw_breakpoints.dart';
import '../projects/widgets/react_project_card.dart' show Tw, showConfirmDialog, twText;
import '../shell/page_frame.dart';
import '../tools/email/email_data_table.dart';
import '../tools/email/email_widgets.dart' show localeDate;
import 'resell_api.dart';

/// (SidebarPages)/resell/page.jsx.
class ResellScreen extends ConsumerStatefulWidget {
  const ResellScreen({super.key});

  @override
  ConsumerState<ResellScreen> createState() => _ResellScreenState();
}

/// Seats on the invite card's progress bar. Hard-coded on the web too.
const _seats = 5;

class _ResellScreenState extends ConsumerState<ResellScreen> {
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
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _members = const []);
        showToast(context, e.message.isNotEmpty ? e.message : 'Failed to load resell accounts.'.tr, error: true);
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

  /// The web removes the row and reports success whatever the server said;
  /// here a failed delete keeps the row and shows the server's reason.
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
      _StatCard(icon: LucideIcons.users, label: 'Total Members'.tr, value: _members.length, variant: _Variant.primary),
      _StatCard(icon: LucideIcons.shieldCheck, label: 'Active'.tr, value: active, variant: _Variant.emerald),
      _StatCard(icon: LucideIcons.userPlus, label: 'Pending'.tr, value: pending, variant: _Variant.amber),
    ];

    return PageFrame(children: [
      Text('Resell Accounts'.tr,
          style: twText(24, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900, lineHeight: 32)
              .copyWith(letterSpacing: -.6)),
      const SizedBox(height: 4),
      Text('Manage and expand your network of resell partners.'.tr,
          style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
      const SizedBox(height: 32),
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
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 128),
          child: Center(
            child: SizedBox(width: 36, height: 36, child: CircularProgressIndicator(strokeWidth: 3, color: Tw.primary600)),
          ),
        )
      else
        EmailDataTable(
          title: 'Resell Members'.tr,
          data: _members,
          listByDefault: true,
          columns: _columns(dark),
        ),
      const SizedBox(height: 24),
    ]);
  }

  Widget _inviteCard(bool dark, int active) {
    final canSend = !_submitting && _email.text.trim().isNotEmpty;
    final wide = MediaQuery.sizeOf(context).width >= 640;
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
        fillColor: dark ? Tw.gray700 : Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6), borderSide: BorderSide(color: dark ? Tw.gray600 : Tw.gray200)),
        disabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6), borderSide: BorderSide(color: dark ? Tw.gray600 : Tw.gray200)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Tw.primary500, width: 2)),
      ),
    );
    final button = Hoverable(
      onTap: canSend ? _invite : null,
      builder: (hover) => Container(
        constraints: const BoxConstraints(minWidth: 130),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 11),
        decoration: BoxDecoration(
          color: canSend ? (hover ? Tw.primary700 : Tw.primary600) : (dark ? Tw.gray600 : Tw.gray300),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
          if (_submitting)
            const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
          else
            const Icon(LucideIcons.send, size: 15, color: Colors.white),
          const SizedBox(width: 8),
          Text('Send Invite'.tr, style: twText(14, weight: FontWeight.w600, color: Colors.white)),
        ]),
      ),
    );

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: dark ? Tw.gray800 : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dark ? Tw.gray700 : Tw.gray100),
        boxShadow: Tw.shadowSm,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text('Invite a Resell Member'.tr,
                style: twText(16, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
          ),
          Text('{active}/{seats} seats used'.trf({'active': active, 'seats': _seats}),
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
            _Avatar(email: '${row['email'] ?? ''}'),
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
        EmailColumn(key: 'status', label: 'Status'.tr, sortable: true, render: (row) => _StatusBadge(status: row['status'])),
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

enum _Variant { primary, emerald, amber }

class _StatCard extends StatelessWidget {
  const _StatCard({required this.icon, required this.label, required this.value, required this.variant});

  final IconData icon;
  final String label;
  final int value;
  final _Variant variant;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final (bg, fg) = switch (variant) {
      _Variant.primary => (dark ? Tw.primary900 : Tw.primary50, dark ? Tw.primary400 : Tw.primary600),
      _Variant.emerald => (dark ? Tw.emerald900 : Tw.emerald50, dark ? Tw.emerald400 : Tw.emerald600),
      _Variant.amber => (dark ? Tw.amber900 : Tw.amber50, dark ? Tw.amber400 : Tw.amber600),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: BoxDecoration(
        color: dark ? Tw.gray800 : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? Tw.gray700 : Tw.gray100),
        boxShadow: Tw.shadowSm,
      ),
      child: Row(children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, size: 20, color: fg),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label.toUpperCase(),
                style: twText(12, weight: FontWeight.w500, color: dark ? Tw.gray400 : Tw.gray500)
                    .copyWith(letterSpacing: .3)),
            Text('$value', style: twText(24, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900, lineHeight: 30)),
          ]),
        ),
      ]),
    );
  }
}

/// Avatar: the first letter on one of five tints picked by its char code.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.email});

  final String email;

  static const _palettes = [
    // (light bg, light fg, dark bg, dark fg)
    (Color(0xFFDBEAFE), Tw.blue700, Tw.blue900, Tw.blue300), // blue
    (Color(0xFFD1FAE5), Tw.emerald700, Tw.emerald900, Tw.emerald300), // emerald
    (Color(0xFFFEF3C7), Tw.amber700, Tw.amber900, Tw.amber300), // amber
    (Color(0xFFFCE7F3), Color(0xFFBE185D), Color(0xFF831843), Color(0xFFF9A8D4)), // pink
    (Tw.violet100, Color(0xFF6D28D9), Color(0xFF4C1D95), Color(0xFFC4B5FD)), // violet
  ];

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final letter = (email.isEmpty ? '?' : email[0]).toUpperCase();
    final p = _palettes[letter.codeUnitAt(0) % _palettes.length];
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: dark ? p.$3 : p.$1, borderRadius: BorderRadius.circular(12)),
      child: Text(letter, style: twText(14, weight: FontWeight.w700, color: dark ? p.$4 : p.$2)),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final Object? status;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final (label, bg, fg, border) = resellIsActive(status)
        ? ('Active'.tr, dark ? Tw.emerald900 : Tw.emerald50, dark ? Tw.emerald300 : Tw.emerald700,
            dark ? Tw.emerald700 : const Color(0xFFA7F3D0))
        : resellIsInactive(status)
            ? ('Inactive'.tr, dark ? Tw.red900 : Tw.red50, dark ? Tw.red400 : Tw.red600, dark ? Tw.red700 : Tw.red200)
            : ('Pending'.tr, dark ? Tw.amber900 : Tw.amber50, dark ? Tw.amber300 : Tw.amber700,
                dark ? Tw.amber700 : Tw.amber200);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Text(label, style: twText(12, weight: FontWeight.w600, color: fg)),
    );
  }
}
