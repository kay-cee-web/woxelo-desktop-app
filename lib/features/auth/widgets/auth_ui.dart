import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/navigation/app_links.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hoverable.dart';

/// auth/AuthShell.jsx + AuthShell.module.css. The sign-in screens have their
/// own fixed light design (Inter for text, Plus Jakarta Sans for headings),
/// independent of the dashboard theme.
abstract final class AuthColors {
  static const brand = Color(0xFF3669EC);
  static const brandHover = Color(0xFF2A59D6);
  static const brandTint = Color(0xFFDCE5FD);
  static const brandTint2 = Color(0xFFB7C9FB);
  static const navy = Color(0xFF0B1437);
  static const ink = Color(0xFF0E1430);
  static const muted = Color(0xFF5B6478);
  static const muted2 = Color(0xFF6B7488);
  static const line = Color(0xFFDCE1EB);
  static const inputLine = Color(0xFFD5DBE6);
  static const mock = Color(0xFFE6EBF5);
  static const mock2 = Color(0xFFD3DBEA);
  static const danger = Color(0xFFD92D20);
  static const dangerBg = Color(0xFFFEF3F2);
  static const link = Color(0xFF2453D6);
  static const linkHover = Color(0xFF1A3FA8);
}

TextStyle authText({double size = 14, FontWeight weight = FontWeight.w400, Color color = AuthColors.ink, double? height}) {
  final base = TextStyle(fontSize: size, fontWeight: weight, color: color, height: height);
  return AppTheme.useGoogleFonts ? GoogleFonts.inter(textStyle: base) : base;
}

/// A translated sentence with `{name}` placeholders, as spans: each
/// placeholder becomes the matching span of [parts] (a bold email, a link),
/// so the whole sentence stays one translatable string.
List<InlineSpan> placeholderSpans(String text, Map<String, InlineSpan> parts) {
  final out = <InlineSpan>[];
  var rest = text;
  final pattern = RegExp(r'\{(\w+)\}');
  while (true) {
    final m = pattern.firstMatch(rest);
    if (m == null) break;
    final part = parts[m.group(1)];
    if (m.start > 0) out.add(TextSpan(text: rest.substring(0, m.start)));
    out.add(part ?? TextSpan(text: m.group(0)));
    rest = rest.substring(m.end);
  }
  if (rest.isNotEmpty) out.add(TextSpan(text: rest));
  return out;
}

TextStyle authDisplay({double size = 32, FontWeight weight = FontWeight.w800, Color color = AuthColors.ink, double? height, double? spacing}) {
  final base = TextStyle(fontSize: size, fontWeight: weight, color: color, height: height, letterSpacing: spacing);
  return AppTheme.useGoogleFonts ? GoogleFonts.plusJakartaSans(textStyle: base) : base;
}

class AuthShell extends StatelessWidget {
  const AuthShell({super.key, required this.child, this.topHint, this.topLinkLabel, this.topLinkPath, this.legal = false});

  final Widget child;
  final String? topHint;
  final String? topLinkLabel;
  final String? topLinkPath;
  final bool legal;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(
        brightness: Brightness.light,
        textSelectionTheme: const TextSelectionThemeData(cursorColor: AuthColors.ink),
      ),
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: LayoutBuilder(builder: (context, box) {
          final wide = box.maxWidth > 960;
          final compact = box.maxWidth <= 1200;
          // Phones: the hint text gives way so the logo and button fit.
          final phone = box.maxWidth < 480;
          return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (wide) Expanded(flex: 52, child: _BrandSide(compact: compact)),
            Expanded(
              flex: 48,
              child: Padding(
                padding: wide
                    ? const EdgeInsets.fromLTRB(40, 28, 40, 32)
                    : (phone ? const EdgeInsets.fromLTRB(16, 12, 16, 16) : const EdgeInsets.fromLTRB(24, 20, 24, 28)),
                child: Column(children: [
                  // panelTop: hint + outline button on the right (logo left when narrow).
                  SizedBox(
                    height: 40,
                    child: Row(children: [
                      if (!wide)
                        Flexible(
                          child: Image.asset('assets/images/logo-light.png',
                              height: phone ? 30 : 36, fit: BoxFit.contain, alignment: Alignment.centerLeft),
                        ),
                      const Spacer(),
                      if (topHint != null && !phone)
                        Flexible(child: Text(topHint!, overflow: TextOverflow.ellipsis, style: authText(color: AuthColors.muted))),
                      if (topLinkLabel != null) ...[
                        const SizedBox(width: 10),
                        _OutlineButton(label: topLinkLabel!, onTap: () => context.go(topLinkPath!)),
                      ],
                    ]),
                  ),
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(vertical: 40),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 400),
                          child: AutofillGroup(child: child),
                        ),
                      ),
                    ),
                  ),
                  // Hidden while the on-screen keyboard is up, so the form keeps the room.
                  if (legal && MediaQuery.viewInsetsOf(context).bottom == 0) const _Legal(),
                ]),
              ),
            ),
          ]);
          }),
        ),
      ),
    );
  }
}

class _OutlineButton extends StatelessWidget {
  const _OutlineButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Hoverable(
        onTap: onTap,
        builder: (hover) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            color: hover ? const Color(0xFFF5F7FB) : Colors.white,
            border: Border.all(color: AuthColors.line),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(label, style: authText(weight: FontWeight.w600)),
        ),
      );
}

class _Legal extends StatelessWidget {
  const _Legal();

  @override
  Widget build(BuildContext context) {
    final style = authText(size: 12.5, color: AuthColors.muted2, height: 1.6);
    return Text.rich(
      TextSpan(
        style: style,
        children: placeholderSpans('By continuing you agree to Woxelo’s {terms} and {privacy}.'.tr, {
          'terms': WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: AuthLink('Terms of Service'.tr, size: 12.5, weight: FontWeight.w400,
                onTap: () => AppLinks.openExternal('https://www.woxelo.com/terms')),
          ),
          'privacy': WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: AuthLink('Privacy Policy'.tr, size: 12.5, weight: FontWeight.w400,
                onTap: () => AppLinks.openExternal('https://www.woxelo.com/privacy-policy')),
          ),
        }),
      ),
      textAlign: TextAlign.center,
    );
  }
}

/// `.auth a` / `.link`: #2453d6, darker and underlined on hover.
class AuthLink extends StatelessWidget {
  const AuthLink(this.text, {super.key, required this.onTap, this.size = 14, this.weight = FontWeight.w600});

  final String text;
  final VoidCallback? onTap;
  final double size;
  final FontWeight weight;

  @override
  Widget build(BuildContext context) => Hoverable(
        onTap: onTap,
        builder: (hover) => Opacity(
          opacity: onTap == null ? 0.6 : 1,
          child: Text(
            text,
            style: authText(size: size, weight: weight, color: hover ? AuthColors.linkHover : AuthColors.link).copyWith(
              decoration: hover ? TextDecoration.underline : null,
              decorationColor: AuthColors.linkHover,
            ),
          ),
        ),
      );
}

/// The form column: gap 22.
class AuthForm extends StatelessWidget {
  const AuthForm({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, c) in children.where((c) => c is! SizedBox || (c.height ?? 1) > 0).indexed) ...[
            if (i > 0) const SizedBox(height: 22),
            c,
          ],
        ],
      );
}

class FormHead extends StatelessWidget {
  const FormHead({super.key, required this.title, this.subtitle, this.subtitleSpan});

  final String title;
  final String? subtitle;
  final InlineSpan? subtitleSpan;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: authDisplay(size: 32, spacing: -0.96)),
        if (subtitle != null || subtitleSpan != null) ...[
          const SizedBox(height: 8),
          Text.rich(subtitleSpan ?? TextSpan(text: subtitle), style: authText(size: 15, color: AuthColors.muted)),
        ],
      ]);
}

/// `.alert`: danger text on a pale red panel. Renders nothing without a message.
class AuthAlert extends StatelessWidget {
  const AuthAlert(this.message, {super.key});

  final String? message;

  @override
  Widget build(BuildContext context) {
    if (message == null || message!.isEmpty) return const SizedBox(height: 0);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AuthColors.dangerBg,
        border: Border.all(color: const Color(0xFFFECDCA)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(message!, style: authText(color: AuthColors.danger, height: 1.5)),
    );
  }
}

class AuthDivider extends StatelessWidget {
  const AuthDivider(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) => Row(children: [
        const Expanded(child: Divider(color: Color(0xFFE6E9F0), height: 1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Text(label, style: authText(size: 13, color: AuthColors.muted2)),
        ),
        const Expanded(child: Divider(color: Color(0xFFE6E9F0), height: 1)),
      ]);
}

/// `.fieldGroup` + `.input`: 48 px, 12 px radius, 4 px brand ring on focus.
class AuthField extends StatefulWidget {
  const AuthField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.error,
    this.helper,
    this.labelAside,
    this.enabled = true,
    this.password = false,
    this.autofocus = false,
    this.keyboardType,
    this.autofillHints,
    this.onChanged,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final String? error;
  final String? helper;
  final Widget? labelAside;
  final bool enabled;
  final bool password;
  final bool autofocus;
  final TextInputType? keyboardType;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  State<AuthField> createState() => _AuthFieldState();
}

class _AuthFieldState extends State<AuthField> {
  final _focus = FocusNode();
  bool _show = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final invalid = widget.error != null;
    final focused = _focus.hasFocus;
    final borderColor = invalid ? AuthColors.danger : (focused ? AuthColors.brand : AuthColors.inputLine);
    final ring = invalid ? const Color(0x1FD92D20) : const Color(0x263669EC);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: Text(widget.label, style: authText(weight: FontWeight.w600))),
        ?widget.labelAside,
      ]),
      const SizedBox(height: 8),
      AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 48,
        decoration: BoxDecoration(
          color: widget.enabled ? Colors.white : const Color(0xFFF7F8FB),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor),
          boxShadow: focused ? [BoxShadow(color: ring, spreadRadius: 4)] : null,
        ),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: widget.controller,
              focusNode: _focus,
              enabled: widget.enabled,
              autofocus: widget.autofocus,
              obscureText: widget.password && !_show,
              keyboardType: widget.keyboardType,
              autofillHints: widget.autofillHints,
              onChanged: widget.onChanged,
              onSubmitted: widget.onSubmitted,
              style: authText(size: 15),
              decoration: InputDecoration(
                isCollapsed: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                hintText: widget.hint,
                hintStyle: authText(size: 15, color: const Color(0xFF8A93A6)),
              ),
            ),
          ),
          if (widget.password)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Hoverable(
                tooltip: _show ? 'Hide password'.tr : 'Show password'.tr,
                onTap: () => setState(() => _show = !_show),
                builder: (hover) => Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: hover ? const Color(0xFFF5F7FB) : null,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: SvgPicture.string(_show ? _eyeClosed : _eyeOpen, width: 20, height: 20),
                ),
              ),
            ),
        ]),
      ),
      if (widget.helper != null && !invalid) ...[
        const SizedBox(height: 8),
        Text(widget.helper!, style: authText(size: 13, color: AuthColors.muted2)),
      ],
      if (invalid) ...[
        const SizedBox(height: 8),
        Text(widget.error!, style: authText(size: 13, color: AuthColors.danger)),
      ],
    ]);
  }
}

const _eyeOpen =
    '<svg viewBox="0 0 24 24" fill="none" stroke="#5B6478" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg"><path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/></svg>';
const _eyeClosed =
    '<svg viewBox="0 0 24 24" fill="none" stroke="#5B6478" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg"><path d="M17.9 17.9A10.4 10.4 0 0 1 12 19c-6.5 0-10-7-10-7a18.5 18.5 0 0 1 5.1-5.9M9.9 5.2A9.1 9.1 0 0 1 12 5c6.5 0 10 7 10 7a18.6 18.6 0 0 1-2.2 3.2M14.1 14.1a3 3 0 1 1-4.2-4.2M2 2l20 20"/></svg>';

/// `.check`: an 18 px rounded box that fills brand-blue with a white tick.
class AuthCheckbox extends StatelessWidget {
  const AuthCheckbox({super.key, required this.value, required this.onChanged, required this.label, this.enabled = true});

  final bool value;
  final ValueChanged<bool> onChanged;
  final String label;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Hoverable(
        onTap: enabled ? () => onChanged(!value) : null,
        builder: (_) => Row(children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 18,
            height: 18,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: value ? AuthColors.brand : Colors.white,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: value ? AuthColors.brand : const Color(0xFFC3CADA), width: 1.5),
            ),
            child: value ? const Icon(Icons.check_rounded, size: 13, color: Colors.white) : null,
          ),
          const SizedBox(width: 10),
          Text(label, style: authText(color: const Color(0xFF3A4256))),
        ]),
      );
}

/// `.btnPrimary`: 50 px, brand fill, soft blue shadow.
class AuthSubmitButton extends StatelessWidget {
  const AuthSubmitButton({super.key, required this.label, required this.onPressed, this.loading = false, this.loadingLabel, this.disabled = false});

  final String label;
  final String? loadingLabel;
  final VoidCallback onPressed;
  final bool loading;
  final bool disabled;

  @override
  Widget build(BuildContext context) => Hoverable(
        onTap: loading || disabled ? null : onPressed,
        builder: (hover) => Opacity(
          opacity: loading || disabled ? 0.85 : 1,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            height: 50,
            decoration: BoxDecoration(
              color: hover && !loading ? AuthColors.brandHover : AuthColors.brand,
              borderRadius: BorderRadius.circular(12),
              boxShadow: const [BoxShadow(color: Color(0x473669EC), blurRadius: 20, offset: Offset(0, 8))],
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (loading) ...[
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white, backgroundColor: Color(0x66FFFFFF)),
                ),
                const SizedBox(width: 10),
              ],
              Text(loading ? (loadingLabel ?? label) : label,
                  style: authText(size: 16, weight: FontWeight.w600, color: Colors.white)),
            ]),
          ),
        ),
      );
}

/// SocialAuthButtons.jsx: Google and Facebook, side by side.
///
/// The web flow finishes on a callback page of the website itself, which a
/// desktop app cannot receive until the backend accepts a desktop callback, so
/// the buttons explain that rather than leave the person stranded in a browser.
class SocialAuthButtons extends StatelessWidget {
  const SocialAuthButtons({super.key, required this.onError, this.enabled = true});

  final ValueChanged<String> onError;
  final bool enabled;

  static const _google =
      '<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg"><path fill="#4285F4" d="M22.56 12.25c0-.78-.07-1.53-.2-2.25H12v4.26h5.92c-.26 1.37-1.04 2.53-2.21 3.31v2.77h3.57c2.08-1.92 3.28-4.74 3.28-8.09z"/><path fill="#34A853" d="M12 23c2.97 0 5.46-.98 7.28-2.66l-3.57-2.77c-.98.66-2.23 1.06-3.71 1.06-2.86 0-5.29-1.93-6.16-4.53H2.18v2.84C3.99 20.53 7.7 23 12 23z"/><path fill="#FBBC05" d="M5.84 14.09c-.22-.66-.35-1.36-.35-2.09s.13-1.43.35-2.09V7.07H2.18C1.43 8.55 1 10.22 1 12s.43 3.45 1.18 4.93l2.85-2.22.81-.62z"/><path fill="#EA4335" d="M12 5.38c1.62 0 3.06.56 4.21 1.64l3.15-3.15C17.45 2.09 14.97 1 12 1 7.7 1 3.99 3.47 2.18 7.07l3.66 2.84c.87-2.6 3.3-4.53 6.16-4.53z"/></svg>';
  static const _facebook =
      '<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg"><path fill="#1877F2" d="M24 12.07C24 5.4 18.63 0 12 0S0 5.4 0 12.07C0 18.1 4.39 23.09 10.13 24v-8.44H7.08v-3.49h3.05V9.41c0-3.02 1.79-4.69 4.53-4.69 1.31 0 2.68.24 2.68.24v2.97h-1.51c-1.49 0-1.96.93-1.96 1.89v2.25h3.33l-.53 3.49h-2.8V24C19.61 23.09 24 18.1 24 12.07z"/><path fill="#fff" d="M16.67 15.56l.53-3.49h-3.33V9.82c0-.96.47-1.89 1.96-1.89h1.51V4.96s-1.37-.24-2.68-.24c-2.74 0-4.53 1.67-4.53 4.69v2.66H7.08v3.49h3.05V24a12.3 12.3 0 003.74 0v-8.44h2.8z"/></svg>';

  @override
  Widget build(BuildContext context) {
    Widget button(String label, String svg) => Expanded(
          child: Hoverable(
            onTap: enabled
                ? () => onError('{provider} sign-in is not available in the desktop app yet. Use your email and password, '
                        'or sign in with {provider} on the website.'
                    .trf({'provider': label}))
                : null,
            builder: (hover) => Opacity(
              opacity: enabled ? 1 : 0.6,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                height: 48,
                decoration: BoxDecoration(
                  color: hover ? const Color(0xFFF5F7FB) : Colors.white,
                  border: Border.all(color: hover ? const Color(0xFFCBD2E0) : AuthColors.line),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  SvgPicture.string(svg, width: 18, height: 18),
                  const SizedBox(width: 10),
                  Flexible(child: Text(label, overflow: TextOverflow.ellipsis, style: authText(size: 15, weight: FontWeight.w600))),
                ]),
              ),
            ),
          ),
        );
    return Row(children: [button('Google', _google), const SizedBox(width: 12), button('Facebook', _facebook)]);
  }
}

/// `.otp`: six 56×60 boxes, Jakarta 24/700. Pasting a full code fills them all.
class OtpInput extends StatefulWidget {
  const OtpInput({super.key, required this.onChanged, this.enabled = true, this.onCompleted});

  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onCompleted;
  final bool enabled;

  @override
  State<OtpInput> createState() => OtpInputState();
}

class OtpInputState extends State<OtpInput> {
  static const _length = 6;
  final _controllers = List.generate(_length, (_) => TextEditingController());
  final _nodes = List.generate(_length, (_) => FocusNode());

  String get value => _controllers.map((c) => c.text).join();

  void clear() {
    for (final c in _controllers) {
      c.clear();
    }
    _nodes.first.requestFocus();
    widget.onChanged('');
  }

  @override
  void initState() {
    super.initState();
    for (final n in _nodes) {
      n.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    for (final n in _nodes) {
      n.dispose();
    }
    super.dispose();
  }

  void _changed(int i, String text) {
    final digits = text.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 1) {
      for (var k = 0; k < digits.length && i + k < _length; k++) {
        _controllers[i + k].text = digits[k];
      }
      final firstEmpty = _controllers.indexWhere((c) => c.text.isEmpty);
      _nodes[firstEmpty == -1 ? _length - 1 : firstEmpty].requestFocus();
    } else {
      _controllers[i].text = digits;
      if (digits.isNotEmpty && i < _length - 1) _nodes[i + 1].requestFocus();
    }
    widget.onChanged(value);
    if (value.length == _length) widget.onCompleted?.call(value);
  }

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      for (var i = 0; i < _length; i++) ...[
        if (i > 0) const SizedBox(width: 10),
        Expanded(
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: (node, event) {
              if (event is KeyDownEvent &&
                  event.logicalKey == LogicalKeyboardKey.backspace &&
                  _controllers[i].text.isEmpty &&
                  i > 0) {
                _nodes[i - 1].requestFocus();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              height: 60,
              constraints: const BoxConstraints(maxWidth: 56),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _nodes[i].hasFocus ? AuthColors.brand : AuthColors.inputLine),
                boxShadow: _nodes[i].hasFocus ? const [BoxShadow(color: Color(0x263669EC), spreadRadius: 4)] : null,
              ),
              alignment: Alignment.center,
              child: TextField(
                controller: _controllers[i],
                focusNode: _nodes[i],
                enabled: widget.enabled,
                autofocus: i == 0,
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                autofillHints: i == 0 ? const [AutofillHints.oneTimeCode] : null,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: authDisplay(size: 24, weight: FontWeight.w700),
                decoration: const InputDecoration(
                  isCollapsed: true, contentPadding: EdgeInsets.zero,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                ),
                onChanged: (t) => _changed(i, t),
              ),
            ),
          ),
        ),
      ],
    ]);
  }
}

/// `.formFoot`: centred muted line with a trailing link.
class FormFoot extends StatelessWidget {
  const FormFoot({super.key, required this.text, required this.linkLabel, required this.onTap});

  final String text;
  final String linkLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('$text ', style: authText(color: AuthColors.muted)),
          AuthLink(linkLabel, onTap: onTap),
        ],
      );
}

// ── Brand side ───────────────────────────────────────────────────────────────

class _BrandSide extends StatelessWidget {
  const _BrandSide({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: CustomPaint(
        painter: const _GridPainter(),
        child: Container(
          color: Colors.transparent,
          padding: compact ? const EdgeInsets.fromLTRB(40, 36, 40, 40) : const EdgeInsets.fromLTRB(56, 40, 56, 44),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Image.asset('assets/images/logo-dark.png', height: 36),
            const SizedBox(height: 36),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Build your website, mobile app and sales funnel with AI.'.tr,
                    style: authDisplay(
                        size: compact ? 38 : 44, color: Colors.white, height: 1.08, spacing: (compact ? 38 : 44) * -0.035)),
                const SizedBox(height: 18),
                Text(
                  'Describe it in a sentence. Woxelo designs it, builds it in React and puts it live on its own address.'.tr,
                  style: authText(size: 17, color: const Color(0xFFC5CEE8), height: 1.6),
                ),
                const SizedBox(height: 22),
                const Wrap(spacing: 10, runSpacing: 10, children: [
                  _Chip(/*tr*/ 'Websites', _globe),
                  _Chip(/*tr*/ 'Mobile apps', _phoneIcon),
                  _Chip(/*tr*/ 'Sales funnels', _funnelIcon),
                ]),
              ]),
            ),
            const SizedBox(height: 36),
            // `.stage { margin: auto 0 0 }`, scaled down to whatever height the
            // window leaves (the web page scrolls instead; a window shouldn't).
            Expanded(
              child: Align(
                alignment: Alignment.bottomLeft,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.bottomLeft,
                  child: Transform.scale(
                    scale: compact ? 0.9 : 1,
                    alignment: Alignment.bottomLeft,
                    child: const _Stage(),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// The navy background with its 40 px white grid at 6 % opacity.
class _GridPainter extends CustomPainter {
  const _GridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = AuthColors.navy);
    final line = Paint()..color = const Color(0x0FFFFFFF);
    for (var x = 0.0; x < size.width; x += 40) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 1, size.height), line);
    }
    for (var y = 0.0; y < size.height; y += 40) {
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, 1), line);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

const _globe =
    '<svg viewBox="0 0 24 24" fill="none" stroke="#8FB0FF" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg"><circle cx="12" cy="12" r="10"/><path d="M2 12h20M12 2a15 15 0 0 1 0 20M12 2a15 15 0 0 0 0 20"/></svg>';
const _phoneIcon =
    '<svg viewBox="0 0 24 24" fill="none" stroke="#8FB0FF" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg"><rect x="6" y="2" width="12" height="20" rx="2"/><path d="M11 18h2"/></svg>';
const _funnelIcon =
    '<svg viewBox="0 0 24 24" fill="none" stroke="#8FB0FF" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg"><path d="M3 4h18l-7 8v6l-4 2v-8L3 4z"/></svg>';

class _Chip extends StatelessWidget {
  const _Chip(this.label, this.svg);

  final String label;
  final String svg;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0x14FFFFFF),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: const Color(0x24FFFFFF)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          SvgPicture.string(svg, width: 16, height: 16),
          const SizedBox(width: 8),
          Text(label.tr, style: authText(weight: FontWeight.w500, color: Colors.white)),
        ]),
      );
}

// Mockup primitives (`.ln`, `.pill`, `.ico` …).
Widget _ln(double w, {double h = 6, Color c = AuthColors.mock, double? r}) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(r ?? h / 2)),
    );

Widget _fr(double f, {double h = 6, Color c = AuthColors.mock, double? r}) => FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: f,
      child: Container(height: h, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(r ?? h / 2))),
    );

Widget _ink(double w, {double h = 13}) => _ln(w, h: h, c: AuthColors.navy, r: 6);

Widget _pill(double w, {bool ghost = false}) => Container(
      width: w,
      height: 18,
      decoration: BoxDecoration(
        color: ghost ? null : AuthColors.brand,
        border: ghost ? Border.all(color: AuthColors.mock2, width: 1.5) : null,
        borderRadius: BorderRadius.circular(9),
      ),
    );

Widget _ico({double s = 18}) =>
    Container(width: s, height: s, decoration: BoxDecoration(color: AuthColors.brandTint, borderRadius: BorderRadius.circular(5)));

Widget _dots(double d) => Row(mainAxisSize: MainAxisSize.min, children: [
      for (final c in const [Color(0xFFF26B5B), Color(0xFFF5BE4F), Color(0xFF58C25C)]) ...[
        Container(width: d, height: d, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        SizedBox(width: d < 8 ? 5 : 6),
      ],
    ]);

/// `.stage`: website window, funnel window, phone and three tags, 660×470.
class _Stage extends StatelessWidget {
  const _Stage();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 660,
      height: 470,
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth;
        return Stack(clipBehavior: Clip.none, children: [
          Positioned(left: 0, top: 0, width: w * 0.76, child: _siteWindow()),
          Positioned(right: 0, top: 150, width: w * 0.40, child: _funnelWindow()),
          Positioned(left: w * 0.38, bottom: 0, child: _phone()),
          const Positioned(left: 14, top: 292, child: _Tag(/*tr*/ 'Website')),
          const Positioned(right: 12, top: 124, child: _Tag(/*tr*/ 'Sales funnel')),
          Positioned(left: w * 0.38 + 216, bottom: 18, child: const _Tag(/*tr*/ 'Mobile app')),
        ]);
      }),
    );
  }

  static BoxDecoration _win(double r, {double blur = 60, double dy = 30, double a = 0.45}) => BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(r),
        border: Border.all(color: const Color(0x2EFFFFFF)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: a), blurRadius: blur, offset: Offset(0, dy))],
      );

  Widget _siteWindow() => Container(
        clipBehavior: Clip.antiAlias,
        decoration: _win(14),
        child: Column(children: [
          Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: const BoxDecoration(
              color: Color(0xFFEEF1F7),
              border: Border(bottom: BorderSide(color: Color(0xFFDDE2EC))),
            ),
            child: Row(children: [
              _dots(9),
              const SizedBox(width: 4),
              Expanded(
                child: Container(
                  height: 20,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
                  child: Row(children: [
                    const Icon(Icons.lock_outline_rounded, size: 10, color: Color(0xFF12804A)),
                    const SizedBox(width: 6),
                    Text('sunbelt-realty.woxelosites.com', style: authText(size: 10.5, color: const Color(0xFF4A5368))),
                  ]),
                ),
              ),
            ]),
          ),
          SizedBox(
            height: 300,
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: Row(children: [
                  Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(color: AuthColors.brand, borderRadius: BorderRadius.circular(5))),
                  const SizedBox(width: 7),
                  _ln(54, h: 7, c: AuthColors.mock2),
                  const Spacer(),
                  _ln(30), const SizedBox(width: 12), _ln(30), const SizedBox(width: 12), _ln(30),
                  const SizedBox(width: 12),
                  _pill(50),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      _ln(56, h: 8, c: AuthColors.brandTint),
                      const SizedBox(height: 7),
                      _fr(0.92, h: 13, c: AuthColors.navy, r: 6),
                      const SizedBox(height: 7),
                      _fr(0.70, h: 13, c: AuthColors.navy, r: 6),
                      const SizedBox(height: 11),
                      _fr(0.86),
                      const SizedBox(height: 7),
                      _fr(0.66),
                      const SizedBox(height: 15),
                      Row(children: [_pill(66), const SizedBox(width: 7), _pill(56, ghost: true)]),
                    ]),
                  ),
                  const SizedBox(width: 18),
                  Container(
                    width: 210,
                    height: 124,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      gradient: const LinearGradient(colors: [AuthColors.brandTint, AuthColors.brandTint2]),
                    ),
                    child: Stack(children: [
                      Positioned(
                          left: 18,
                          bottom: 16,
                          child: Container(
                              width: 70,
                              height: 70,
                              decoration: const BoxDecoration(color: Color(0x593669EC), shape: BoxShape.circle))),
                      Positioned(
                          right: 16,
                          top: 16,
                          child: Container(
                              width: 66,
                              height: 40,
                              decoration:
                                  BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(7)))),
                      Positioned(right: 16, top: 64, child: _ln(90, h: 9, c: const Color(0xCCFFFFFF))),
                    ]),
                  ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: Row(children: [
                  for (final (i, (a, b)) in const [(0.80, 0.60), (0.70, 0.55), (0.75, 0.50)].indexed) ...[
                    if (i > 0) const SizedBox(width: 12),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AuthColors.mock),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          _ico(),
                          const SizedBox(height: 8),
                          _fr(a, c: AuthColors.mock2),
                          const SizedBox(height: 5),
                          _fr(b, h: 4),
                        ]),
                      ),
                    ),
                  ],
                ]),
              ),
            ]),
          ),
        ]),
      );

  Widget _funnelWindow() => Container(
        clipBehavior: Clip.antiAlias,
        decoration: _win(12, blur: 50, dy: 26, a: 0.5),
        child: Column(children: [
          Container(
            height: 26,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: const BoxDecoration(
              color: Color(0xFFEEF1F7),
              border: Border(bottom: BorderSide(color: Color(0xFFDDE2EC))),
            ),
            child: Row(children: [
              _dots(7),
              const SizedBox(width: 1),
              Expanded(
                child: Text('meal-prep.woxelofunnels.com',
                    overflow: TextOverflow.ellipsis, style: authText(size: 9.5, color: const Color(0xFF4A5368))),
              ),
            ]),
          ),
          Container(
            height: 190,
            padding: const EdgeInsets.all(14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    for (final (i, on) in const [true, true, false].indexed) ...[
                      if (i > 0) const SizedBox(width: 4),
                      Expanded(child: _ln(0, h: 4, c: on ? AuthColors.brand : AuthColors.mock)),
                    ],
                  ]),
                  const SizedBox(height: 11),
                  _ln(40, h: 7, c: AuthColors.brandTint),
                  const SizedBox(height: 7),
                  _fr(0.92, h: 10, c: AuthColors.navy, r: 6),
                  const SizedBox(height: 7),
                  _fr(0.66, h: 10, c: AuthColors.navy, r: 6),
                  const SizedBox(height: 7),
                  _fr(0.84, h: 5),
                  const SizedBox(height: 7),
                  Expanded(
                    child: Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        gradient: const LinearGradient(colors: [AuthColors.brandTint, AuthColors.brandTint2]),
                      ),
                      child: Center(
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                          child: const Icon(Icons.play_arrow_rounded, size: 14, color: AuthColors.brand),
                        ),
                      ),
                    ),
                  ),
                ]),
              ),
              const SizedBox(width: 12),
              // `.funnelForm` width: 44% of the window's content box (264 − 2×14).
              SizedBox(
                width: 104,
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AuthColors.mock),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _fr(0.6, c: AuthColors.mock2),
                    for (final f in const [0.5, 0.65, 0.4]) ...[
                      const SizedBox(height: 7),
                      Container(
                        height: 20,
                        padding: const EdgeInsets.symmetric(horizontal: 7),
                        alignment: Alignment.centerLeft,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(color: AuthColors.mock2),
                        ),
                        child: _fr(f, h: 4),
                      ),
                    ],
                    const Spacer(),
                    Container(
                      height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: AuthColors.brand, borderRadius: BorderRadius.circular(6)),
                      child: FractionallySizedBox(
                        widthFactor: 0.5,
                        child: Container(
                            height: 5,
                            decoration: BoxDecoration(color: const Color(0xE6FFFFFF), borderRadius: BorderRadius.circular(3))),
                      ),
                    ),
                  ]),
                ),
              ),
            ]),
          ),
        ]),
      );

  Widget _phone() => Container(
        width: 206,
        height: 420,
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: const Color(0xFF0A0B10),
          borderRadius: BorderRadius.circular(38),
          border: Border.all(color: const Color(0xFF2A2E3D)),
          boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 60, offset: Offset(0, 34))],
        ),
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: const Color(0xFFF6F8FC), borderRadius: BorderRadius.circular(30)),
          child: Stack(children: [
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(
                height: 30,
                padding: const EdgeInsets.fromLTRB(22, 0, 18, 0),
                child: Row(children: [_ink(18, h: 5), const Spacer(), _ink(22, h: 5)]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Row(children: [
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _ln(54, h: 5),
                    const SizedBox(height: 5),
                    _ink(84, h: 9),
                  ]),
                  const Spacer(),
                  Container(
                      width: 26,
                      height: 26,
                      decoration: const BoxDecoration(color: AuthColors.brandTint, shape: BoxShape.circle)),
                ]),
              ),
              Container(
                margin: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: AuthColors.brand, borderRadius: BorderRadius.circular(14)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _ln(40, h: 4, c: const Color(0x8CFFFFFF)),
                  const SizedBox(height: 6),
                  _ln(70, h: 12, c: const Color(0xE6FFFFFF), r: 6),
                  const SizedBox(height: 6),
                  Container(
                    height: 5,
                    decoration: BoxDecoration(color: const Color(0x40FFFFFF), borderRadius: BorderRadius.circular(3)),
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: 0.68,
                      child: Container(
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(3))),
                    ),
                  ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                child: Row(children: [
                  for (final (i, f) in const [0.7, 0.6].indexed) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        height: 54,
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: const [BoxShadow(color: Color(0x0F0B1437), blurRadius: 8, offset: Offset(0, 2))],
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          _ico(s: 16),
                          const SizedBox(height: 7),
                          _fr(f, h: 4, c: AuthColors.mock2),
                        ]),
                      ),
                    ),
                  ],
                ]),
              ),
              for (final (a, b) in const [(0.7, 0.45), (0.6, 0.4)])
                Container(
                  margin: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                  child: Row(children: [
                    Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(color: AuthColors.mock, borderRadius: BorderRadius.circular(8))),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        _fr(a, h: 5, c: AuthColors.mock2),
                        const SizedBox(height: 4),
                        _fr(b, h: 4),
                      ]),
                    ),
                  ]),
                ),
              const Spacer(),
              Container(
                height: 46,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: AuthColors.mock)),
                ),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                  for (final (on, round) in const [(true, false), (false, false), (false, false), (false, true)])
                    Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: on ? AuthColors.brand : AuthColors.mock2,
                        borderRadius: BorderRadius.circular(round ? 8 : 5),
                      ),
                    ),
                ]),
              ),
            ]),
            Positioned(
              left: 0,
              right: 0,
              top: 7,
              child: Center(
                child: Container(
                  width: 62,
                  height: 18,
                  decoration: BoxDecoration(color: const Color(0xFF0A0B10), borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
          ]),
        ),
      );
}

class _Tag extends StatelessWidget {
  const _Tag(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(999),
          boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 16, offset: Offset(0, 6))],
        ),
        child: Text(label.tr, style: authText(size: 12, weight: FontWeight.w700)),
      );
}
