import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/navigation/app_links.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/form_widgets.dart' show showToast;
import '../../core/widgets/hoverable.dart';
import '../../core/widgets/popover.dart';
import '../chat/ai_message_text.dart' show chatMonoFont, chatMonoFallback;
import '../projects/widgets/react_project_card.dart' show SpinIcon, Tw, TwButton, twInputDecoration, twText;
import 'app_converter_api.dart';
import 'converter_phone_preview.dart' show hexColor;

/// The form pieces of ConverterSettingsPanel.jsx ("Fields").

TextStyle converterMono(TextStyle style) => style.copyWith(fontFamily: chatMonoFont, fontFamilyFallback: chatMonoFallback);

/// `space-y-*`.
List<Widget> spaced(List<Widget> children, [double gap = 16]) => [
  for (var i = 0; i < children.length; i++) ...[if (i > 0) SizedBox(height: gap), children[i]],
];

/// `text-xs text-gray-500`.
class ConverterHint extends StatelessWidget {
  const ConverterHint(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(text, style: twText(12, color: context.isDark ? Tw.gray400 : Tw.gray500));
}

/// Field: label, control, hint.
class ConverterField extends StatelessWidget {
  const ConverterField({super.key, this.label, this.hint, required this.child});

  final String? label;
  final String? hint;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    if (label != null) ...[
      Text(label!, style: twText(12, weight: FontWeight.w600, color: context.isDark ? Tw.gray300 : Tw.gray700)),
      const SizedBox(height: 6),
    ],
    child,
    if (hint != null) ...[const SizedBox(height: 6), ConverterHint(hint!)],
  ]);
}

class ConverterGroupTitle extends StatelessWidget {
  const ConverterGroupTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text(
      text.toUpperCase(),
      style: twText(11, weight: FontWeight.w600, color: context.isDark ? Tw.gray400 : Tw.gray500).copyWith(letterSpacing: .3),
    ),
  );
}

/// Note: a blue (or, when [bad], red) box.
class ConverterNote extends StatelessWidget {
  const ConverterNote({super.key, required this.spans, this.bad = false});

  final List<InlineSpan> spans;
  final bool bad;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final (bg, fg) = bad
        ? (dark ? Tw.red900.withValues(alpha: .2) : Tw.red50, dark ? Tw.red300 : Tw.red800)
        : (dark ? Tw.blue900.withValues(alpha: .2) : Tw.blue50, dark ? const Color(0xFFBFDBFE) : Tw.blue900);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Text.rich(TextSpan(children: spans), style: twText(12, color: fg, lineHeight: 19.5)),
    );
  }
}

/// A translated sentence whose `{name}` placeholders are drawn as [parts]
/// (bold words, links, code), so the sentence stays whole for translators:
/// `trSpans('Add an {app} with ID {id}.'.tr, {'app': boldSpan(...), ...})`.
List<InlineSpan> trSpans(String translated, Map<String, InlineSpan> parts) {
  final out = <InlineSpan>[];
  var at = 0;
  for (final m in RegExp(r'\{(\w+)\}').allMatches(translated)) {
    final part = parts[m.group(1)];
    if (part == null) continue;
    if (m.start > at) out.add(TextSpan(text: translated.substring(at, m.start)));
    out.add(part);
    at = m.end;
  }
  if (at < translated.length) out.add(TextSpan(text: translated.substring(at)));
  return out;
}

TextSpan boldSpan(String text) =>TextSpan(text: text, style: const TextStyle(fontWeight: FontWeight.w700));

/// ExternalAnchor: an underlined link that opens in the browser.
InlineSpan linkSpan(String text, String url) => WidgetSpan(
  alignment: PlaceholderAlignment.baseline,
  baseline: TextBaseline.alphabetic,
  child: Builder(builder: (context) {
    final style = DefaultTextStyle.of(context).style;
    return Semantics(
      link: true,
      child: Hoverable(
        onTap: () => AppLinks.openExternal(url),
        builder: (_) => Text.rich(
          TextSpan(text: text, children: [
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsets.only(left: 2),
                child: Icon(LucideIcons.externalLink, size: 12, color: context.isDark ? Tw.blue300 : Tw.blue700),
              ),
            ),
          ]),
          style: style.merge(twText(12, weight: FontWeight.w600, color: context.isDark ? Tw.blue300 : Tw.blue700, decoration: TextDecoration.underline)),
        ),
      ),
    );
  }),
);

/// `<ol class="list-decimal">`.
class ConverterSteps extends StatelessWidget {
  const ConverterSteps({super.key, required this.steps});

  final List<List<InlineSpan>> steps;

  @override
  Widget build(BuildContext context) {
    final style = twText(12, color: context.isDark ? Tw.gray300 : Tw.gray700);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: spaced([
        for (var i = 0; i < steps.length; i++)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 20, child: Text('${i + 1}.', style: style)),
            Expanded(child: Text.rich(TextSpan(children: steps[i]), style: style)),
          ]),
      ], 4),
    );
  }
}

/// A text input showing [value]: a change from outside (the assistant)
/// replaces what's typed.
class ConverterTextField extends StatefulWidget {
  const ConverterTextField({
    super.key,
    required this.value,
    this.onChanged,
    this.onCommit,
    this.placeholder,
    this.max,
    this.mono = false,
    this.lines = 1,
    this.digits = false,
    this.semanticLabel,
  });

  final String value;
  final ValueChanged<String>? onChanged;

  /// On blur or Enter, for a value that only counts once it's whole.
  final ValueChanged<String>? onCommit;
  final String? placeholder;
  final int? max;
  final bool mono;

  /// More than one is a textarea of at least this many lines.
  final int lines;
  final bool digits;
  final String? semanticLabel;

  @override
  State<ConverterTextField> createState() => _ConverterTextFieldState();
}

class _ConverterTextFieldState extends State<ConverterTextField> {
  late final _text = TextEditingController(text: widget.value);
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) widget.onCommit?.call(_text.text);
    });
  }

  @override
  void didUpdateWidget(ConverterTextField old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value && widget.value != _text.text) {
      _text.value = TextEditingValue(text: widget.value, selection: TextSelection.collapsed(offset: widget.value.length));
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ConverterInput(
    controller: _text,
    focusNode: _focus,
    onChanged: widget.onChanged,
    onSubmitted: widget.onCommit,
    placeholder: widget.placeholder,
    max: widget.max,
    mono: widget.mono,
    lines: widget.lines,
    digits: widget.digits,
    semanticLabel: widget.semanticLabel,
  );
}

/// INPUT (and MONO).
class ConverterInput extends StatelessWidget {
  const ConverterInput({
    super.key,
    required this.controller,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.placeholder,
    this.max,
    this.mono = false,
    this.lines = 1,
    this.digits = false,
    this.semanticLabel,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final String? placeholder;
  final int? max;
  final bool mono;
  final int lines;
  final bool digits;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final style = twText(mono ? 13 : 14, color: context.isDark ? Tw.white : Tw.gray900, lineHeight: 20);
    final field = TextField(
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      minLines: lines > 1 ? lines : null,
      maxLines: lines > 1 ? 10 : 1,
      maxLength: max,
      inputFormatters: digits ? [FilteringTextInputFormatter.digitsOnly] : null,
      style: mono ? converterMono(style) : style,
      decoration: twInputDecoration(context, hint: placeholder, focus: Tw.primary500),
    );
    return semanticLabel == null ? field : Semantics(label: semanticLabel, child: field);
  }
}

/// ColorInput: a swatch and its hex. The browser's colour dialog becomes a
/// small palette; any other colour is typed.
class ConverterColorInput extends StatefulWidget {
  const ConverterColorInput({super.key, required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  static const palette = [
    '#ffffff', '#f3f4f6', '#9ca3af', '#4b5563', '#1f2937', '#000000', //
    '#fee2e2', '#ef4444', '#b91c1c', '#fef3c7', '#f59e0b', '#b45309',
    '#d1fae5', '#10b981', '#047857', '#dbeafe', '#3b82f6', '#1d4ed8',
    '#ede9fe', '#8b5cf6', '#6d28d9', '#fce7f3', '#ec4899', '#be185d',
  ];

  @override
  State<ConverterColorInput> createState() => _ConverterColorInputState();
}

class _ConverterColorInputState extends State<ConverterColorInput> {
  static final _hex = RegExp(r'^#[0-9a-f]{6}$', caseSensitive: false);

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final border = dark ? Tw.gray600 : Tw.gray300;
    return Row(children: [
      Popover(
        offset: const Offset(0, 6),
        anchor: (context, toggle, open) => Hoverable(
          tooltip: 'Pick a colour'.tr,
          onTap: toggle,
          builder: (_) => Container(
            width: 44,
            height: 36,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: dark ? Tw.gray800 : Tw.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: open ? Tw.primary500 : border),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: _hex.hasMatch(widget.value) ? hexColor(widget.value) : Tw.black,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: const Color(0x1A000000)),
              ),
            ),
          ),
        ),
        panel: (context, close) => PopoverCard(
          width: 198,
          padding: const EdgeInsets.all(10),
          child: Wrap(spacing: 6, runSpacing: 6, children: [
            for (final c in ConverterColorInput.palette)
              Hoverable(
                tooltip: c,
                onTap: () {
                  close();
                  widget.onChanged(c);
                },
                builder: (h) => Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: hexColor(c),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: h || widget.value.toLowerCase() == c ? Tw.primary500 : const Color(0x1A000000),
                      width: widget.value.toLowerCase() == c ? 2 : 1,
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: ConverterTextField(
          value: widget.value,
          max: 7,
          mono: true,
          onChanged: (text) {
            if (_hex.hasMatch(text)) widget.onChanged(text);
          },
        ),
      ),
    ]);
  }
}

/// toLines: one per line (or comma separated), saved as a list.
List<String> toLines(String text) =>
    [for (final item in text.split(RegExp(r'\n|,'))) if (item.trim().isNotEmpty) item.trim().toLowerCase()];

/// LinesField: kept as typed until it changes from outside, so a half-typed
/// line stays put.
class ConverterLinesInput extends StatefulWidget {
  const ConverterLinesInput({super.key, required this.value, required this.onChanged});

  final List<String> value;
  final ValueChanged<List<String>> onChanged;

  @override
  State<ConverterLinesInput> createState() => _ConverterLinesInputState();
}

class _ConverterLinesInputState extends State<ConverterLinesInput> {
  late String _seen = widget.value.join('\n');
  late final _text = TextEditingController(text: _seen);

  @override
  void didUpdateWidget(ConverterLinesInput old) {
    super.didUpdateWidget(old);
    final joined = widget.value.join('\n');
    if (joined == _seen) return;
    _seen = joined;
    if (toLines(_text.text).join('\n') != joined) _text.text = joined;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ConverterInput(
    controller: _text,
    mono: true,
    lines: 3,
    onChanged: (text) {
      final lines = toLines(text);
      _seen = lines.join('\n');
      widget.onChanged(lines);
    },
  );
}

/// The label-and-switch row.
class ConverterToggle extends StatelessWidget {
  const ConverterToggle({super.key, required this.value, required this.title, this.sub, required this.onChanged});

  final bool value;
  final String title;
  final String? sub;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Semantics(
      toggled: value,
      child: Hoverable(
        onTap: () => onChanged(!value),
        builder: (_) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: twText(14, weight: FontWeight.w500, color: dark ? Tw.white : Tw.gray900)),
                if (sub != null) ConverterHint(sub!),
              ]),
            ),
            const SizedBox(width: 12),
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 36,
              height: 20,
              margin: const EdgeInsets.only(top: 2),
              padding: const EdgeInsets.all(2),
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              decoration: BoxDecoration(
                color: value ? Tw.primary600 : (dark ? Tw.gray600 : Tw.gray300),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Container(width: 16, height: 16, decoration: const BoxDecoration(color: Tw.white, shape: BoxShape.circle, boxShadow: Tw.shadow)),
            ),
          ]),
        ),
      ),
    );
  }
}

/// BUTTON: the small outlined button.
class ConverterButton extends StatelessWidget {
  const ConverterButton({super.key, required this.label, required this.onTap, this.icon, this.busy = false});

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;

  /// A spinner in place of the icon; [onTap] is off meanwhile.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final fg = dark ? Tw.gray200 : Tw.gray700;
    return Semantics(
      button: true,
      child: TwButton(
        onTap: busy ? null : onTap,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        color: dark ? Tw.gray800 : Tw.white,
        hoverColor: dark ? Tw.gray700 : Tw.gray50,
        border: dark ? Tw.gray600 : Tw.gray300,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (busy || icon != null) ...[
            busy ? SpinIcon(size: 14, color: fg) : Icon(icon, size: 14, color: fg),
            const SizedBox(width: 6),
          ],
          Flexible(child: Text(label, style: twText(12, weight: FontWeight.w600, color: fg))),
        ]),
      ),
    );
  }
}

/// PRIMARY, and the platform build buttons with their own [color].
class ConverterPrimaryButton extends StatelessWidget {
  const ConverterPrimaryButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.busy = false,
    this.color = Tw.primary600,
    this.hoverColor = Tw.primary700,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool busy;
  final Color color;
  final Color hoverColor;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: TwButton(
      onTap: busy ? null : onTap,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: color,
      hoverColor: hoverColor,
      child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
        if (busy || icon != null) ...[
          busy ? const SpinIcon(size: 16, color: Tw.white) : Icon(icon, size: 16, color: Tw.white),
          const SizedBox(width: 8),
        ],
        Flexible(child: Text(label, style: twText(14, weight: FontWeight.w600, color: Tw.white))),
      ]),
    ),
  );
}

/// A bare icon button (close, move, remove).
class ConverterIconButton extends StatelessWidget {
  const ConverterIconButton({super.key, required this.icon, required this.tooltip, required this.onTap, this.danger = false, this.padding = 6});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool danger;
  final double padding;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Semantics(
      button: true,
      label: tooltip,
      child: Opacity(
        opacity: onTap == null ? .3 : 1,
        child: Hoverable(
          tooltip: tooltip,
          onTap: onTap,
          builder: (h) {
            final on = h && onTap != null;
            return Container(
              padding: EdgeInsets.all(padding),
              decoration: BoxDecoration(
                color: !on
                    ? null
                    : danger
                    ? (dark ? Tw.red900.withValues(alpha: .2) : Tw.red50)
                    : (dark ? Tw.gray800 : Tw.gray100),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 16, color: on && danger ? Tw.red600 : Tw.gray500),
            );
          },
        ),
      ),
    );
  }
}

/// CopyBox: a file's text with a Copy button.
class ConverterCopyBox extends StatelessWidget {
  const ConverterCopyBox({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      decoration: BoxDecoration(
        color: dark ? Tw.gray900 : Tw.gray50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
      ),
      child: Stack(children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 192, minWidth: double.infinity, minHeight: 48),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 12, 88, 12),
            child: SelectableText(text, style: converterMono(twText(11, color: dark ? Tw.gray200 : Tw.gray800, lineHeight: 18))),
          ),
        ),
        Positioned(
          top: 8,
          right: 8,
          child: ConverterButton(
            label: 'Copy'.tr,
            icon: LucideIcons.copy,
            onTap: () async {
              await Clipboard.setData(ClipboardData(text: text));
              if (context.mounted) showToast(context, 'Copied.'.tr);
            },
          ),
        ),
      ]),
    );
  }
}

/// The `<select>`: looks like the projects' TwSelect, but opens upwards when the window
/// ends below it, as the browser's does (a panel's last select can't be
/// scrolled any higher).
class ConverterSelect extends StatefulWidget {
  const ConverterSelect({super.key, required this.value, required this.options, required this.onChanged});

  final Object? value;
  final List<(Object, String)> options;
  final ValueChanged<Object> onChanged;

  @override
  State<ConverterSelect> createState() => _ConverterSelectState();
}

class _ConverterSelectState extends State<ConverterSelect> {
  bool _up = false;

  void _open(BuildContext anchor, VoidCallback toggle) {
    final box = anchor.findRenderObject()! as RenderBox;
    final bottom = box.localToGlobal(Offset(0, box.size.height)).dy;
    setState(() => _up = bottom + widget.options.length * 34 + 16 > MediaQuery.sizeOf(context).height);
    toggle();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    // Options compare as text, as the browser's do.
    bool chosen((Object, String) o) => '${o.$1}' == '${widget.value ?? ''}';
    return Popover(
      targetAnchor: _up ? Alignment.topLeft : Alignment.bottomLeft,
      followerAnchor: _up ? Alignment.bottomLeft : Alignment.topLeft,
      offset: Offset(0, _up ? -4 : 4),
      anchor: (context, toggle, open) => Semantics(
        button: true,
        child: Hoverable(
          onTap: () => _open(context, toggle),
          builder: (_) => Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: dark ? Tw.gray800 : Tw.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: open ? Tw.primary500 : (dark ? Tw.gray600 : Tw.gray300), width: open ? 2 : 1),
            ),
            child: Row(children: [
              Expanded(
                child: Text(
                  widget.options.where(chosen).firstOrNull?.$2 ?? '${widget.value ?? ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: twText(14, color: dark ? Tw.white : Tw.gray900),
                ),
              ),
              const Icon(LucideIcons.chevronDown, size: 16, color: Tw.gray400),
            ]),
          ),
        ),
      ),
      panel: (context, close) => PopoverCard(
        width: 280,
        radius: 8,
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final o in widget.options)
            TwButton(
              onTap: () {
                close();
                widget.onChanged(o.$1);
              },
              radius: 0,
              color: chosen(o) ? (dark ? Tw.gray800 : Tw.gray100) : null,
              hoverColor: dark ? Tw.gray800 : Tw.gray100,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text(o.$2, style: twText(14, color: dark ? Tw.gray200 : Tw.gray700)),
            ),
        ]),
      ),
    );
  }
}

/// useFields: the helpers that write straight into the config.
class ConverterFields {
  const ConverterFields(this.config, this.setConfig);

  final Json config;
  final void Function(String path, Object? value) setConfig;

  Object? _value(String path) => getPath(config, path);

  Widget text(String path, String label, {String? hint, String? placeholder, int? max, bool mono = false}) => ConverterField(
    key: ValueKey(path),
    label: label,
    hint: hint,
    child: ConverterTextField(
      value: '${_value(path) ?? ''}',
      placeholder: placeholder,
      max: max,
      mono: mono,
      onChanged: (v) => setConfig(path, v),
    ),
  );

  Widget area(String path, String label, {String? hint, String? placeholder, bool mono = false}) => ConverterField(
    key: ValueKey(path),
    label: label,
    hint: hint,
    child: ConverterTextField(
      value: '${_value(path) ?? ''}',
      placeholder: placeholder,
      mono: mono,
      lines: 3,
      onChanged: (v) => setConfig(path, v),
    ),
  );

  Widget color(String path, String label) {
    final value = '${_value(path) ?? ''}';
    return ConverterField(
      key: ValueKey(path),
      label: label,
      child: ConverterColorInput(value: value.isEmpty ? '#000000' : value, onChanged: (v) => setConfig(path, v)),
    );
  }

  /// `grid grid-cols-2 gap-3`.
  Widget colors((String, String) a, (String, String) b) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Expanded(child: color(a.$1, a.$2)),
    const SizedBox(width: 12),
    Expanded(child: color(b.$1, b.$2)),
  ]);

  Widget toggle(String path, String title, [String? sub]) => ConverterToggle(
    key: ValueKey(path),
    value: _value(path) == true,
    title: title,
    sub: sub,
    onChanged: (v) => setConfig(path, v),
  );

  /// Options keep their own type: a number is saved as a number.
  Widget select(String path, String label, List<(Object, String)> options, [String? hint]) => ConverterField(
    key: ValueKey(path),
    label: label,
    hint: hint,
    child: ConverterSelect(value: _value(path), options: options, onChanged: (v) => setConfig(path, v)),
  );

  Widget number(String path, String label, [String? hint]) => ConverterField(
    key: ValueKey(path),
    label: label,
    hint: hint,
    child: ConverterTextField(
      value: '${_value(path) ?? 0}',
      digits: true,
      max: 2,
      onChanged: (v) => setConfig(path, int.tryParse(v) ?? 0),
    ),
  );

  Widget lines(String path, String label, [String? hint]) {
    final value = _value(path);
    return ConverterField(
      key: ValueKey(path),
      label: label,
      hint: hint,
      child: ConverterLinesInput(
        value: value is List ? [for (final v in value) '$v'] : const [],
        onChanged: (v) => setConfig(path, v),
      ),
    );
  }
}
