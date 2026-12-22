import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../projects/widgets/react_project_card.dart' show SpinIcon, Tw, showWoxeloDialog, twText;

/// (components)/settings/shared.jsx: presentational primitives shared by the
/// Settings tab panels. UI only — no data fetching here.

// ── Password strength ────────────────────────────────────────────────────────

class PasswordStrength {
  const PasswordStrength(this.level, this.label, this.color, this.fraction);

  /// weak | fair | good | strong
  final String level;
  final String label;
  final Color color;
  final double fraction;

  bool get isWeak => level == 'weak' || level == 'fair';
}

/// getPasswordStrength: null for an empty password.
PasswordStrength? passwordStrength(String password) {
  if (password.isEmpty) return null;
  var score = 0;
  if (password.length >= 8) score++;
  if (password.length >= 12) score++;
  if (RegExp('[A-Z]').hasMatch(password)) score++;
  if (RegExp('[a-z]').hasMatch(password)) score++;
  if (RegExp('[0-9]').hasMatch(password)) score++;
  if (RegExp('[^A-Za-z0-9]').hasMatch(password)) score++;
  if (score <= 2) return const PasswordStrength('weak', 'Weak', Color(0xFFEF4444), .25);
  if (score <= 3) return const PasswordStrength('fair', 'Fair', Color(0xFFF59E0B), .5);
  if (score <= 4) return const PasswordStrength('good', 'Good', Color(0xFF3B82F6), .75);
  return const PasswordStrength('strong', 'Strong', Color(0xFF22C55E), 1);
}

class PasswordStrengthBar extends StatelessWidget {
  const PasswordStrengthBar({super.key, required this.password});

  final String password;

  @override
  Widget build(BuildContext context) {
    final s = passwordStrength(password);
    if (s == null) return const SizedBox.shrink();
    final dark = context.isDark;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: SizedBox(
            height: 6,
            child: Stack(children: [
              Container(color: dark ? Tw.gray700 : Tw.gray100),
              AnimatedFractionallySizedBox(
                duration: const Duration(milliseconds: 500),
                widthFactor: s.fraction,
                child: Container(color: s.color),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 4),
        Row(children: [
          Icon(s.isWeak ? LucideIcons.shieldX : LucideIcons.shieldCheck, size: 11, color: s.color),
          const SizedBox(width: 6),
          Text(switch (s.level) {
            'weak' => 'Weak password'.tr,
            'fair' => 'Fair password'.tr,
            'good' => 'Good password'.tr,
            _ => 'Strong password'.tr,
          },
               style: twText(11, weight: FontWeight.w500, color: s.color, lineHeight: 16)),
        ]),
      ]),
    );
  }
}

// ── Cards and rows ───────────────────────────────────────────────────────────

/// The panels' card: bg-white dark:bg-gray-800 rounded-2xl border shadow-sm.
BoxDecoration settingsCardDecoration(BuildContext context, {double radius = 16}) {
  final dark = context.isDark;
  return BoxDecoration(
    color: dark ? Tw.gray800 : Tw.white,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: dark ? Tw.gray700 : Tw.gray100),
    boxShadow: Tw.shadowSm,
  );
}

/// SectionCard: an icon + title header over the section's body.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
    this.iconColor = Tw.primary500,
    this.trailing,
  });

  final String title;
  final IconData icon;
  final Color iconColor;
  final Widget child;

  /// Extra header content on the right (not on the web's SectionCard; for
  /// panels that put actions there).
  final Widget? trailing;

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
            Icon(icon, size: 16, color: iconColor),
            const SizedBox(width: 12),
            Expanded(
              child: Text(title, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray800)),
            ),
            ?trailing,
          ]),
        ),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20), child: child),
      ]),
    );
  }
}

/// FieldRow: a 144px label column beside the control (stacked below `sm`).
class FieldRow extends StatelessWidget {
  const FieldRow({super.key, required this.label, required this.icon, required this.child});

  final String label;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final labelRow = Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(children: [
        Icon(icon, size: 13, color: Tw.gray400),
        const SizedBox(width: 8),
        Flexible(
          child: Text(label, style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray400 : Tw.gray600)),
        ),
      ]),
    );
    if (MediaQuery.sizeOf(context).width < 640) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [labelRow, const SizedBox(height: 8), child]);
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 144, child: labelRow),
      const SizedBox(width: 16),
      Expanded(child: child),
    ]);
  }
}

// ── Inputs ───────────────────────────────────────────────────────────────────

/// The panels' input decoration: rounded-lg border gray-200/600, bg
/// white/gray-700, focus ring primary-500, px-3.5 py-2 text-sm.
InputDecoration settingsInputDecoration(BuildContext context, {String? hint, Widget? suffix, bool enabled = true}) {
  final dark = context.isDark;
  OutlineInputBorder outline(Color c, [double w = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: c, width: w));
  final border = dark ? Tw.gray600 : Tw.gray200;
  return InputDecoration(
    hintText: hint,
    hintStyle: twText(14, color: Tw.gray400),
    isDense: true,
    filled: true,
    fillColor: enabled ? (dark ? Tw.gray700 : Tw.white) : (dark ? Tw.gray800 : Tw.gray50),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
    suffixIcon: suffix,
    suffixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 20),
    border: outline(border),
    enabledBorder: outline(border),
    disabledBorder: outline(border),
    focusedBorder: outline(Tw.primary500, 2),
  );
}

/// TextInput.
class SettingsTextInput extends StatelessWidget {
  const SettingsTextInput({
    super.key,
    required this.controller,
    this.hint,
    this.enabled = true,
    this.onChanged,
    this.onSubmitted,
    this.keyboardType,
  });

  final TextEditingController controller;
  final String? hint;
  final bool enabled;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onSubmitted;
  final TextInputType? keyboardType;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Opacity(
      opacity: enabled ? 1 : .5,
      child: TextField(
        controller: controller,
        enabled: enabled,
        keyboardType: keyboardType,
        onChanged: onChanged,
        onSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
        style: twText(14, color: dark ? Tw.white : Tw.gray900),
        decoration: settingsInputDecoration(context, hint: hint, enabled: enabled),
      ),
    );
  }
}

/// PwInput: a password field with show/hide and, optionally, the strength bar.
class SettingsPasswordInput extends StatefulWidget {
  const SettingsPasswordInput({
    super.key,
    required this.controller,
    this.hint,
    this.showStrength = false,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String? hint;
  final bool showStrength;
  final VoidCallback? onSubmitted;

  @override
  State<SettingsPasswordInput> createState() => _SettingsPasswordInputState();
}

class _SettingsPasswordInputState extends State<SettingsPasswordInput> {
  bool _show = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
        controller: widget.controller,
        obscureText: !_show,
        onSubmitted: widget.onSubmitted == null ? null : (_) => widget.onSubmitted!(),
        style: twText(14, color: dark ? Tw.white : Tw.gray900),
        decoration: settingsInputDecoration(
          context,
          hint: widget.hint,
          suffix: Hoverable(
            tooltip: _show ? 'Hide password'.tr : 'Show password'.tr,
            onTap: () => setState(() => _show = !_show),
            builder: (hover) => Icon(_show ? LucideIcons.eyeOff : LucideIcons.eye,
                size: 15, color: hover ? (dark ? Tw.gray300 : Tw.gray600) : Tw.gray400),
          ),
        ),
      ),
      if (widget.showStrength) PasswordStrengthBar(password: widget.controller.text),
    ]);
  }
}

// ── Buttons ──────────────────────────────────────────────────────────────────

/// The panels' primary button: bg-primary-600 rounded-lg text-sm font-semibold
/// text-white, a spinner while [busy]. Disabled when [onTap] is null.
class SettingsButton extends StatelessWidget {
  const SettingsButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.busy = false,
    this.color = Tw.primary600,
    this.hoverColor = Tw.primary700,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool busy;
  final Color color;
  final Color hoverColor;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final disabled = onTap == null;
    return Opacity(
      opacity: disabled ? .6 : 1,
      child: Hoverable(
        onTap: onTap,
        builder: (hover) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: padding,
          decoration: BoxDecoration(
            color: hover && !disabled ? hoverColor : color,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (busy)
              const Padding(padding: EdgeInsets.only(right: 8), child: SpinIcon(size: 14, color: Tw.white))
            else if (icon != null)
              Padding(padding: const EdgeInsets.only(right: 8), child: Icon(icon, size: 14, color: Tw.white)),
            Flexible(
              child: Text(label,
                  overflow: TextOverflow.ellipsis, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
            ),
          ]),
        ),
      ),
    );
  }
}

// ── Avatars ──────────────────────────────────────────────────────────────────

/// ProfileAvatar's initials: the first letters of up to two words.
String profileInitials(String? name) {
  if (name == null || name.isEmpty) return '?';
  final s = name.split(' ').where((w) => w.isNotEmpty).map((w) => w[0]).join().toUpperCase();
  return s.length > 2 ? s.substring(0, 2) : (s.isEmpty ? '?' : s);
}

/// ProfileAvatar: 80px circle, photo or initials, a camera overlay on hover
/// that calls [onPick] (the panel opens the file picker and uploads).
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({super.key, required this.name, this.src, this.onPick, this.uploading = false});

  final String? name;
  final String? src;
  final VoidCallback? onPick;
  final bool uploading;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final initials = Text(profileInitials(name), style: twText(24, weight: FontWeight.w700, color: Tw.white));
    return Hoverable(
      tooltip: 'Change photo'.tr,
      onTap: uploading ? null : onPick,
      builder: (hover) => SizedBox(
        width: 80,
        height: 80,
        child: Stack(fit: StackFit.expand, children: [
          Container(
            clipBehavior: Clip.antiAlias,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Tw.primary400, Tw.primary700],
              ),
              border: Border.all(color: dark ? Tw.gray800 : Tw.white, width: 4),
              boxShadow: Tw.shadowLg,
            ),
            child: src == null || src!.isEmpty
                ? initials
                : CachedNetworkImage(
                    imageUrl: src!,
                    width: 80,
                    height: 80,
                    fit: BoxFit.cover,
                    errorWidget: (_, _, _) => Center(child: initials),
                  ),
          ),
          AnimatedOpacity(
            opacity: hover || uploading || kTouchUi ? 1 : 0,
            duration: const Duration(milliseconds: 150),
            child: Container(
              decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x66000000)),
              alignment: Alignment.center,
              child: uploading
                  ? const SpinIcon(size: 18, color: Tw.white)
                  : const Icon(LucideIcons.camera, size: 18, color: Tw.white),
            ),
          ),
        ]),
      ),
    );
  }
}

/// MemberAvatar: the first letter on one of five tints picked by its char code.
class MemberAvatar extends StatelessWidget {
  const MemberAvatar({super.key, required this.email, this.size = 40});

  final String? email;

  /// 32 (sm), 40 (md) or 48 (lg).
  final double size;

  static const _palettes = [
    // (light bg, light fg, dark bg, dark fg)
    (Color(0xFFDBEAFE), Tw.blue700, Tw.blue900, Tw.blue300),
    (Color(0xFFD1FAE5), Tw.emerald700, Tw.emerald900, Tw.emerald300),
    (Color(0xFFFEF3C7), Tw.amber700, Tw.amber900, Tw.amber300),
    (Color(0xFFFCE7F3), Color(0xFFBE185D), Color(0xFF831843), Color(0xFFF9A8D4)),
    (Tw.violet100, Color(0xFF6D28D9), Color(0xFF4C1D95), Color(0xFFC4B5FD)),
  ];

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final e = email ?? '';
    final letter = (e.isEmpty ? '?' : e[0]).toUpperCase();
    final p = _palettes[letter.codeUnitAt(0) % _palettes.length];
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: dark ? p.$3 : p.$1, borderRadius: BorderRadius.circular(12)),
      child: Text(letter,
          style: twText(size <= 32 ? 12 : (size >= 48 ? 16 : 14), weight: FontWeight.w700, color: dark ? p.$4 : p.$2)),
    );
  }
}

// ── Stat card and status badge ───────────────────────────────────────────────

enum StatVariant { primary, emerald, amber }

class SettingsStatCard extends StatelessWidget {
  const SettingsStatCard({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.variant = StatVariant.primary,
  });

  final IconData icon;
  final String label;
  final String value;
  final StatVariant variant;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final (bg, fg) = switch (variant) {
      StatVariant.primary => (dark ? Tw.primary900 : Tw.primary50, dark ? Tw.primary400 : Tw.primary600),
      StatVariant.emerald => (dark ? Tw.emerald900 : Tw.emerald50, dark ? Tw.emerald400 : Tw.emerald600),
      StatVariant.amber => (dark ? Tw.amber900 : Tw.amber50, dark ? Tw.amber400 : Tw.amber600),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: settingsCardDecoration(context, radius: 12),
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
            Text(value, style: twText(24, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900, lineHeight: 30)),
          ]),
        ),
      ]),
    );
  }
}

/// StatusBadge: 1 / "1" / "active" → Active, 0 / "0" / "inactive" →
/// Inactive, anything else → Pending.
class SettingsStatusBadge extends StatelessWidget {
  const SettingsStatusBadge({super.key, required this.status});

  final Object? status;

  static bool isActive(Object? s) => s == 1 || s == '1' || s == 'active';
  static bool isInactive(Object? s) => s == 0 || s == '0' || s == 'inactive';

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final (label, bg, fg, border) = isActive(status)
        ? ('Active'.tr, dark ? Tw.emerald900 : Tw.emerald50, dark ? Tw.emerald300 : Tw.emerald700,
            dark ? Tw.emerald700 : const Color(0xFFA7F3D0))
        : isInactive(status)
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

// ── Delete account modal ─────────────────────────────────────────────────────

/// DeleteModal: the person types their email to have a code sent, then enters
/// the code. True once [onConfirm] has deleted the account; a failure keeps the
/// dialog open with the message, so a wrong code can be retyped.
Future<bool> showDeleteAccountDialog(
  BuildContext context, {
  required String email,
  required Future<void> Function() onRequestCode,
  required Future<void> Function(String code) onConfirm,
}) async =>
    await showWoxeloDialog<bool>(
      context,
      barrierColor: const Color(0x80000000),
      builder: (_) => _DeleteAccountDialog(email: email, onRequestCode: onRequestCode, onConfirm: onConfirm),
    ) ??
    false;

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog({required this.email, required this.onRequestCode, required this.onConfirm});

  final String email;
  final Future<void> Function() onRequestCode;
  final Future<void> Function(String code) onConfirm;

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _typed = TextEditingController();
  final _code = TextEditingController();
  bool _codeStep = false;
  bool _loading = false;
  bool _resent = false;
  String _error = '';

  @override
  void dispose() {
    _typed.dispose();
    _code.dispose();
    super.dispose();
  }

  bool get _ready => _codeStep
      ? _code.text.trim().isNotEmpty
      : widget.email.isNotEmpty && _typed.text.trim().toLowerCase() == widget.email.trim().toLowerCase();

  /// Runs one server call behind the spinner. True when it succeeded.
  Future<bool> _run(Future<void> Function() call) async {
    setState(() {
      _loading = true;
      _resent = false;
      _error = '';
    });
    try {
      await call();
      return true;
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message.isNotEmpty ? e.message : 'Something went wrong.'.tr);
      return false;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submit() async {
    if (!_ready || _loading) return;
    if (!_codeStep) {
      if (await _run(widget.onRequestCode) && mounted) setState(() => _codeStep = true);
    } else if (await _run(() => widget.onConfirm(_code.text.trim())) && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _resend() async {
    if (_loading) return;
    if (await _run(widget.onRequestCode) && mounted) setState(() => _resent = true);
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final muted = dark ? Tw.gray400 : Tw.gray500;
    OutlineInputBorder border(Color color) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: color));

    // The system back button must not abandon a request in flight.
    return PopScope(
      canPop: !_loading,
      child: Container(
        width: 384,
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: dark ? Tw.gray800 : Tw.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: dark ? Tw.gray700 : Tw.gray100),
          boxShadow: Tw.shadowXl,
        ),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 56,
              height: 56,
              decoration:
                  BoxDecoration(shape: BoxShape.circle, color: dark ? Tw.red900.withValues(alpha: .3) : Tw.red50),
              child: const Icon(LucideIcons.triangleAlert, size: 26, color: Tw.red500),
            ),
            const SizedBox(height: 16),
            Text(_codeStep ? 'Check your email'.tr : 'Delete Account?'.tr,
                style: twText(18, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
            const SizedBox(height: 4),
            Text(
                _codeStep
                    ? 'Enter the code sent to {email}.'.trf({'email': widget.email})
                    : 'This is permanent and cannot be undone. We will email you a code to confirm.'.tr,
                textAlign: TextAlign.center,
                style: twText(14, color: muted)),
            const SizedBox(height: 16),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                  _codeStep
                      ? 'Verification code'.tr
                      : 'Type your email {email} to confirm'.trf({'email': widget.email}),
                  style: twText(12, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray600)),
            ),
            const SizedBox(height: 6),
            TextField(
              key: ValueKey(_codeStep),
              controller: _codeStep ? _code : _typed,
              autofocus: true,
              readOnly: _loading,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: _codeStep ? TextInputType.text : TextInputType.emailAddress,
              autofillHints: _codeStep ? const [AutofillHints.oneTimeCode] : null,
              style: twText(14, color: dark ? Tw.gray100 : Tw.gray800),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                isDense: true,
                hintText: _codeStep ? 'Enter code'.tr : widget.email,
                filled: true,
                fillColor: dark ? Tw.gray700 : Tw.white,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                enabledBorder: border(dark ? Tw.gray600 : Tw.gray200),
                focusedBorder: border(Tw.red500),
              ),
            ),
            if (_error.isNotEmpty) ...[
              const SizedBox(height: 10),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Semantics(liveRegion: true, child: Text(_error, style: twText(12, color: Tw.red500))),
              ),
            ],
            if (_codeStep) ...[
              const SizedBox(height: 10),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Wrap(spacing: 4, children: [
                  Text(_resent ? 'A new code has been sent.'.tr : "Didn't get it?".tr,
                      style: twText(12, color: muted)),
                  Hoverable(
                    onTap: _loading ? null : _resend,
                    builder: (hover) => Text('Resend code'.tr,
                        style: twText(12, weight: FontWeight.w600, color: Tw.red500)
                            .copyWith(decoration: hover ? TextDecoration.underline : null)),
                  ),
                ]),
              ),
            ],
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: Hoverable(
                  onTap: _loading ? null : () => Navigator.of(context).pop(false),
                  builder: (hover) => Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: hover ? (dark ? Tw.gray700 : Tw.gray50) : null,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: dark ? Tw.gray600 : Tw.gray200),
                    ),
                    child: Text('Cancel'.tr,
                        style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Opacity(
                  opacity: _ready ? 1 : .5,
                  child: SettingsButton(
                    label: _codeStep ? 'Delete account'.tr : 'Send code'.tr,
                    icon: LucideIcons.trash2,
                    busy: _loading,
                    color: Tw.red500,
                    hoverColor: Tw.red600,
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                    onTap: _loading || !_ready ? null : _submit,
                  ),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}
