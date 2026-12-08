import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart';
import '../../auth/auth_controller.dart';
import '../../auth/data/app_user.dart';
import '../../gallery/gallery_api.dart' show isImageFile;
import '../../projects/widgets/react_project_card.dart' show Tw, twText;
import '../profile/profile_api.dart';
import '../settings_shared.dart';

/// (components)/settings/UserDetailsPanel.jsx: the "User Details" tab. The
/// profile card with avatar upload, identity badges, editable profile fields
/// and read-only account meta. Owns its own form state and API calls.
class UserDetailsPanel extends ConsumerStatefulWidget {
  const UserDetailsPanel({super.key});

  @override
  ConsumerState<UserDetailsPanel> createState() => _UserDetailsPanelState();
}

/// PROFILE_BANNER_IMAGE: the soft blue abstract behind the banner.
const _profileBannerImage =
    'https://images.pexels.com/photos/1103970/pexels-photo-1103970.jpeg?auto=compress&cs=tinysrgb&w=1600';

/// The JS `||` test: null, false, 0 and '' are empty.
bool _truthy(Object? v) => v != null && v != false && v != 0 && v != '';

String _field(AppUser? user, String key) {
  if (user == null) return '';
  final v = key == 'name' ? user.name : user.raw[key];
  // The server stores an empty phone or city as 00000.
  if ((key == 'phone' || key == 'city') && '$v' == '00000') return '';
  return _truthy(v) ? '$v' : '';
}

class _UserDetailsPanelState extends ConsumerState<UserDetailsPanel> {
  final _controllers = {for (final k in ProfileApi.fields) k: TextEditingController()};

  bool _editing = false;
  bool _profileLoading = false;
  bool _avatarUploading = false;

  @override
  void initState() {
    super.initState();
    // Sync user → form on mount / user change.
    ref.listenManual(authControllerProvider, (_, next) {
      final user = next.value;
      if (user != null) _formFromUser(user);
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// formFromUser.
  void _formFromUser(AppUser? user) {
    for (final e in _controllers.entries) {
      e.value.text = _field(user, e.key);
    }
  }

  Map<String, String> get _form => {for (final e in _controllers.entries) e.key: e.value.text};

  void _showSuccess(String msg) => showToast(context, msg);
  void _showError(String? msg) =>
      showToast(context, msg == null || msg.isEmpty ? 'Something went wrong.'.tr : msg, error: true);

  void _handleCancelEdit() {
    final user = ref.read(authControllerProvider).value;
    if (user != null) _formFromUser(user);
    setState(() => _editing = false);
  }

  /// ProfileAvatar.handleFileChange + handleAvatarUpload.
  Future<void> _pickAvatar() async {
    final file = await ref.read(profilePhotoPickerProvider)();
    if (file == null || !mounted) return;
    // Basic validation, silent like the web's: images only, 5 MB cap.
    if (!isImageFile(file.name)) return;
    if (file.size > 5 * 1024 * 1024) return;
    setState(() => _avatarUploading = true);
    try {
      // Current form values go with the image so nothing gets wiped.
      await ref.read(profileApiProvider).updateProfile(ref.read(authControllerProvider).value, _form, image: file);
      if (!mounted) return;
      _showSuccess('Profile photo updated.'.tr);
      await ref.read(authControllerProvider.notifier).refreshUser();
    } on ApiException catch (e) {
      if (mounted) _showError(e.message.isEmpty ? 'Failed to update photo.'.tr : e.message);
    } catch (_) {
      if (mounted) _showError('Could not update profile'.tr);
    } finally {
      if (mounted) setState(() => _avatarUploading = false);
    }
  }

  Future<void> _handleSaveProfile() async {
    if (_controllers['name']!.text.trim().isEmpty) return _showError('Full name is required.'.tr);
    setState(() => _profileLoading = true);
    try {
      final message = await ref.read(profileApiProvider).updateProfile(ref.read(authControllerProvider).value, _form);
      if (!mounted) return;
      _showSuccess(message);
      setState(() => _editing = false);
      await ref.read(authControllerProvider.notifier).refreshUser();
    } on ApiException catch (e) {
      if (mounted) _showError(e.message);
    } catch (_) {
      if (mounted) _showError('Could not update profile'.tr);
    } finally {
      if (mounted) setState(() => _profileLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authControllerProvider).value;
    final dark = context.isDark;
    final narrow = MediaQuery.sizeOf(context).width < 640;

    Widget input(String key, String label, IconData icon, String hint) => FieldRow(
          label: label,
          icon: icon,
          child: SettingsTextInput(controller: _controllers[key]!, hint: hint, enabled: _editing),
        );

    final about = _controllers['about_me']!;
    return _FlushSectionCard(
      title: 'Profile'.tr,
      icon: LucideIcons.user,
      banner: _ProfileBanner(user: user, uploading: _avatarUploading, onPick: _pickAvatar),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Editable fields.
        input('name', 'Full name'.tr, LucideIcons.user, 'Your full name'.tr),
        const SizedBox(height: 16),
        input('username', 'Username'.tr, LucideIcons.user, 'username'.tr),
        const SizedBox(height: 16),
        FieldRow(
          label: 'Email'.tr,
          icon: LucideIcons.mail,
          child: _ReadOnlyEmail(email: user?.email ?? ''),
        ),
        const SizedBox(height: 16),
        input('phone', 'Phone'.tr, LucideIcons.phone, 'Phone number'.tr),
        const SizedBox(height: 16),
        input('city', 'City'.tr, LucideIcons.mapPin, 'Your city'.tr),
        const SizedBox(height: 16),
        input('country', 'Country'.tr, LucideIcons.globe, 'Your country'.tr),
        const SizedBox(height: 16),
        input('sendername', 'Sender name'.tr, LucideIcons.mail, 'Name shown in emails'.tr),
        const SizedBox(height: 16),
        FieldRow(
          label: 'About me'.tr,
          icon: LucideIcons.fileText,
          child: _editing
              ? TextField(
                  controller: about,
                  minLines: 3,
                  maxLines: 3,
                  style: twText(14, color: dark ? Tw.white : Tw.gray900),
                  decoration: settingsInputDecoration(context, hint: 'Brief bio...'.tr),
                )
              : Container(
                  constraints: const BoxConstraints(minHeight: 40),
                  padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
                  child: about.text.isNotEmpty
                      ? Text(about.text, style: twText(14, color: dark ? Tw.gray400 : Tw.gray600))
                      : Text('No bio added'.tr,
                          style: twText(14, color: dark ? Tw.gray600 : Tw.gray300).copyWith(fontStyle: FontStyle.italic)),
                ),
        ),
        const SizedBox(height: 16),
        input('skills', 'Skills'.tr, LucideIcons.chartColumn, 'e.g. React, Marketing, Design'.tr),

        // Edit / Save / Cancel buttons — bottom of the form.
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.only(top: 20),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: dark ? Tw.gray700 : Tw.gray100))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            // Read-only meta, left side (hidden below sm).
            Expanded(
              child: narrow
                  ? const SizedBox()
                  : Align(alignment: Alignment.centerLeft, child: _AccountMeta(user: user, withDuration: true)),
            ),
            const SizedBox(width: 8),
            ..._actions(dark),
          ]),
        ),
        // Mobile meta, below the buttons on small windows.
        if (narrow) Padding(padding: const EdgeInsets.only(top: 12), child: _AccountMeta(user: user, withDuration: false)),
      ]),
    );
  }

  List<Widget> _actions(bool dark) {
    if (!_editing) {
      return [
        _OutlineButton(
          label: 'Edit Profile'.tr,
          icon: LucideIcons.penLine,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          color: dark ? Tw.gray300 : Tw.gray700,
          onTap: () => setState(() => _editing = true),
        ),
      ];
    }
    return [
      _OutlineButton(
        label: 'Cancel'.tr,
        icon: LucideIcons.x,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        color: dark ? Tw.gray300 : Tw.gray600,
        onTap: _profileLoading ? null : _handleCancelEdit,
      ),
      const SizedBox(width: 8),
      ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 110),
        child: SettingsButton(
          label: 'Save changes'.tr,
          icon: LucideIcons.save,
          busy: _profileLoading,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          onTap: _profileLoading ? null : _handleSaveProfile,
        ),
      ),
    ];
  }
}

/// The Email row: always disabled, showing the account email.
class _ReadOnlyEmail extends StatefulWidget {
  const _ReadOnlyEmail({required this.email});

  final String email;

  @override
  State<_ReadOnlyEmail> createState() => _ReadOnlyEmailState();
}

class _ReadOnlyEmailState extends State<_ReadOnlyEmail> {
  late final _controller = TextEditingController(text: widget.email);

  @override
  void didUpdateWidget(_ReadOnlyEmail old) {
    super.didUpdateWidget(old);
    if (old.email != widget.email) _controller.text = widget.email;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SettingsTextInput(controller: _controller, hint: 'Email'.tr, enabled: false);
}

/// SectionCard whose banner runs the full width of the card, flush under the
/// header rule. The web gets this with `-mx-6 -mt-5` on the banner inside
/// SectionCard's padded body; Flutter has no negative margins, so the card is
/// restated here with the banner outside the padding.
class _FlushSectionCard extends StatelessWidget {
  const _FlushSectionCard({required this.title, required this.icon, required this.banner, required this.child});

  final String title;
  final IconData icon;
  final Widget banner;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: settingsCardDecoration(context),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: dark ? Tw.gray700 : Tw.gray100))),
          child: Row(children: [
            Icon(icon, size: 16, color: Tw.primary500),
            const SizedBox(width: 12),
            Expanded(
              child: Text(title, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray800)),
            ),
          ]),
        ),
        banner,
        Padding(padding: const EdgeInsets.fromLTRB(24, 24, 24, 20), child: child),
      ]),
    );
  }
}

/// Avatar + name row on the photo banner. Text is fixed white in both themes:
/// the banner is dark either way.
class _ProfileBanner extends StatelessWidget {
  const _ProfileBanner({required this.user, required this.uploading, required this.onPick});

  final AppUser? user;
  final bool uploading;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final verified = _truthy(user?.raw['is_email_verified']);
    final name = _field(user, 'name');
    return Stack(children: [
      Positioned.fill(
        child: Image.network(
          _profileBannerImage,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const SizedBox(),
        ),
      ),
      // The wash over the photo keeps the white text legible.
      const Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [Color(0xEB171952), Color(0xC72546A8)]),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.all(24),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Ringed so the avatar reads as sitting on the banner.
          DecoratedBox(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Color(0x66FFFFFF), spreadRadius: 2)],
            ),
            child: ProfileAvatar(name: user?.name, src: user?.profilePic, onPick: onPick, uploading: uploading),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name.isEmpty ? '—' : name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: twText(18, weight: FontWeight.w700, color: Tw.white)),
                Text('@${user?.raw['username'] ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: twText(14, color: const Color(0xB3FFFFFF))),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  _BannerBadge(
                    icon: LucideIcons.star,
                    label: '${user?.raw['account_type'] ?? ''}',
                    bg: const Color(0x26FFFFFF),
                    fg: Tw.white,
                    weight: FontWeight.w600,
                  ),
                  _BannerBadge(
                    icon: LucideIcons.circleCheck,
                    label: verified ? 'Email verified'.tr : 'Unverified'.tr,
                    // emerald-400/20 + emerald-100, amber-400/20 + amber-100.
                    bg: verified ? const Color(0x3334D399) : const Color(0x33FBBF24),
                    fg: verified ? const Color(0xFFD1FAE5) : const Color(0xFFFEF3C7),
                    weight: FontWeight.w500,
                  ),
                ]),
              ]),
            ),
          ),
        ]),
      ),
    ]);
  }
}

class _BannerBadge extends StatelessWidget {
  const _BannerBadge({required this.icon, required this.label, required this.bg, required this.fg, required this.weight});

  final IconData icon;
  final String label;
  final Color bg;
  final Color fg;
  final FontWeight weight;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 10, color: fg),
          const SizedBox(width: 6),
          Flexible(child: Text(label, overflow: TextOverflow.ellipsis, style: twText(12, weight: weight, color: fg))),
        ]),
      );
}

/// The read-only account meta grid: Joined, License, Package, IP. The wide
/// layout adds the package duration.
class _AccountMeta extends StatelessWidget {
  const _AccountMeta({required this.user, required this.withDuration});

  final AppUser? user;
  final bool withDuration;

  /// `new Date(created_at).toLocaleDateString()` (en-US: M/D/YYYY).
  static String _joined(Object? raw) {
    if (!_truthy(raw)) return '—';
    final d = DateTime.tryParse('$raw')?.toLocal();
    return d == null ? 'Invalid Date'.tr : '${d.month}/${d.day}/${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final raw = user?.raw ?? const <String, dynamic>{};
    String orDash(String key) => _truthy(raw[key]) ? '${raw[key]}' : '—';
    String plain(String key) => raw[key] == null ? '' : '${raw[key]}';
    final items = [
      ('Joined:'.tr, _joined(raw['created_at'])),
      ('License:'.tr, orDash('license_code')),
      ('Package:'.tr, withDuration ? '#${plain('package_id')} · ${plain('package_duration')}d' : '#${plain('package_id')}'),
      ('IP:'.tr, orDash('ip_address')),
    ];
    Widget cell((String, String) item) => Text.rich(
          TextSpan(children: [
            TextSpan(text: '${item.$1} ', style: TextStyle(fontWeight: FontWeight.w500, color: dark ? Tw.gray400 : Tw.gray500)),
            TextSpan(text: item.$2),
          ]),
          style: twText(12, color: dark ? Tw.gray500 : Tw.gray400),
        );
    final gapX = withDuration ? 24.0 : 16.0;
    final gapY = withDuration ? 6.0 : 4.0;
    return Table(
      defaultColumnWidth: const IntrinsicColumnWidth(),
      columnWidths: withDuration ? null : const {0: FlexColumnWidth(), 1: FlexColumnWidth()},
      children: [
        TableRow(children: [
          Padding(padding: EdgeInsets.only(right: gapX, bottom: gapY), child: cell(items[0])),
          Padding(padding: EdgeInsets.only(bottom: gapY), child: cell(items[1])),
        ]),
        TableRow(children: [
          Padding(padding: EdgeInsets.only(right: gapX), child: cell(items[2])),
          cell(items[3]),
        ]),
      ],
    );
  }
}

/// The bordered white button: Cancel / Edit Profile.
class _OutlineButton extends StatelessWidget {
  const _OutlineButton({required this.label, required this.icon, required this.padding, required this.color, this.onTap});

  final String label;
  final IconData icon;
  final EdgeInsets padding;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Opacity(
      opacity: onTap == null ? .5 : 1,
      child: Hoverable(
        onTap: onTap,
        builder: (hover) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: padding,
          decoration: BoxDecoration(
            color: hover && onTap != null ? (dark ? Tw.gray700 : Tw.gray50) : null,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: dark ? Tw.gray600 : Tw.gray200),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 6),
            Text(label, style: twText(14, weight: FontWeight.w500, color: color)),
          ]),
        ),
      ),
    );
  }
}
