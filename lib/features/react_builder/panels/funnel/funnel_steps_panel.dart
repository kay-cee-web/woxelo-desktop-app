import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/i18n/i18n.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/form_widgets.dart' show showToast;
import '../../../projects/widgets/react_project_card.dart'
    show SpinIcon, Tw, TwButton, TwSelect, showConfirmDialog, twInputDecoration, twText;
import '../../builder_chrome.dart';
import 'funnel_shared.dart';

/// react-site/ReactFunnelPanels.jsx → ReactFunnelStepsPanel ("Funnel steps"):
/// each step's name, its offer and order bump, and its A/B test. Creating a
/// version B spends AI tokens and is polled like a chat message.
class ReactFunnelStepsPanel extends StatefulWidget {
  const ReactFunnelStepsPanel({super.key, required this.panel});

  final BuilderPanelContext panel;

  @override
  State<ReactFunnelStepsPanel> createState() => _ReactFunnelStepsPanelState();
}

/// `value === '' ? value : Number(value)`: a number typed as text is sent as a
/// number; an empty one stays for the backend to reject; anything unreadable
/// is sent as null (JSON's NaN), and null as 0.
Object? _numeric(Object? value) {
  if (value == '' || value is num) return value;
  if (value == null) return 0;
  final text = '$value'.trim();
  return text.isEmpty ? 0 : num.tryParse(text);
}

/// withNumericPrice: a price left as typed would reach the backend as a string.
Map<String, dynamic>? _withNumericPrice(Object? product) {
  if (product is! Map) return null;
  final map = Map<String, dynamic>.from(product);
  return {...map, 'price': map.containsKey('price') ? _numeric(map['price']) : null};
}

/// stepForSaving.
Map<String, dynamic> funnelStepForSaving(Map<String, dynamic> step) => {
  ...step,
  'ab_split': step.containsKey('ab_split') ? _numeric(step['ab_split']) : null,
  if (step.containsKey('offer')) 'offer': _withNumericPrice(step['offer']),
  if (step.containsKey('bump')) 'bump': _withNumericPrice(step['bump']),
};

class _ReactFunnelStepsPanelState extends State<ReactFunnelStepsPanel> {
  List<Map<String, dynamic>>? _steps;
  var _dirty = false;
  Map<String, List<String>> _errors = const {};
  var _saving = false;

  /// Bumped on every load so the inputs take the new values.
  var _generation = 0;
  String? _version;

  BuilderPanelContext get _panel => widget.panel;

  @override
  void initState() {
    super.initState();
    _version = _panel.session.site?.updatedAt;
    _panel.session.addListener(_onSession);
    _load();
  }

  @override
  void didUpdateWidget(covariant ReactFunnelStepsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.panel.session != _panel.session) {
      oldWidget.panel.session.removeListener(_onSession);
      _panel.session.addListener(_onSession);
    }
  }

  @override
  void dispose() {
    _panel.session.removeListener(_onSession);
    super.dispose();
  }

  /// A finished build can add or remove a version B, so the list follows the funnel.
  void _onSession() {
    final next = _panel.session.site?.updatedAt;
    if (next != _version) {
      _version = next;
      _load();
    } else if (mounted) {
      setState(() {});
    }
  }

  Future<void> _load() async {
    final version = _version;
    try {
      final next = await _panel.api.steps(_panel.slug);
      if (!mounted || version != _version) return;
      setState(() {
        _steps = [for (final s in next) Map<String, dynamic>.from(s)];
        _dirty = false;
        _generation++;
      });
    } catch (error) {
      if (!mounted || version != _version) return;
      setState(() => _steps ??= []);
      _panel.notify(funnelErrorMessage(error, 'Could not load the steps.'.tr));
    }
  }

  void _change(Object? id, Map<String, dynamic> patch) {
    setState(() {
      _steps = [
        for (final step in _steps!) step['id'] == id ? {...step, ...patch} : step,
      ];
      _dirty = true;
    });
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _errors = const {};
    });
    try {
      final reply = await _panel.api.saveSteps(_panel.slug, [for (final s in _steps!) funnelStepForSaving(s)]);
      if (!mounted) return;
      final steps = reply.data['steps'];
      setState(() {
        if (steps is List) {
          _steps = [for (final s in steps) if (s is Map) Map<String, dynamic>.from(s)];
          _generation++;
        }
        _dirty = false;
      });
      if (reply.message != null) showToast(context, reply.message!);
      _panel.onSaved(reply.site, reply);
    } catch (error) {
      if (!mounted) return;
      setState(() => _errors = funnelFieldErrors(error));
      _panel.notify(funnelErrorMessage(error, 'Could not save the steps.'.tr));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmVariant(Map<String, dynamic> step, {required bool create}) async {
    final name = '${step['name'] ?? ''}';
    await showConfirmDialog(
      context,
      title: create ? 'Create version B?'.tr : 'Remove version B?'.tr,
      message: create
          ? 'The AI writes a second version of "{name}". This uses AI tokens.'.trf({'name': name})
          : '"{name}" goes back to one version.'.trf({'name': name}),
      confirmLabel: create ? 'Create'.tr : 'Remove'.tr,
      danger: !create,
      onConfirm: () async {
        try {
          final reply = create
              ? await _panel.api.createVariant(_panel.slug, step['id'] as Object)
              : await _panel.api.removeVariant(_panel.slug, step['id'] as Object);
          if (!mounted) return;
          if (reply.message != null) showToast(context, reply.message!);
          _panel.onSaved(reply.site, reply);
        } catch (error) {
          if (!mounted) return;
          _panel.notify(funnelErrorMessage(error, 'That did not go through. Please try again.'.tr));
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) => PanelBody(child: _body(context));

  Widget _body(BuildContext context) {
    final steps = _steps;
    if (steps == null) return const FunnelSpinner();
    if (steps.isEmpty) return FunnelEmpty("The funnel's steps appear here once it's built.".tr);
    final dark = context.isDark;
    final busy = _panel.busy;
    final published = _panel.session.site?.published ?? false;

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(
        published ? 'Saving updates your live funnel.'.tr : 'Saved changes reach your visitors when you publish.'.tr,
        style: twText(12, color: dark ? Tw.gray400 : Tw.gray500),
      ),
      const SizedBox(height: 16),
      for (var i = 0; i < steps.length; i++) ...[
        if (i > 0) const SizedBox(height: 12),
        _StepCard(
          key: ValueKey('step-${steps[i]['id']}'),
          step: steps[i],
          index: i,
          generation: _generation,
          errors: _errors,
          disabled: busy || _saving,
          dirty: _dirty,
          onChange: (patch) => _change(steps[i]['id'], patch),
          onCreateVariant: () => _confirmVariant(steps[i], create: true),
          onRemoveVariant: () => _confirmVariant(steps[i], create: false),
        ),
      ],
      const SizedBox(height: 16),
      TwButton(
        onTap: _saving || busy || !_dirty ? null : _save,
        tooltip: busy ? 'Wait for the current build to finish'.tr : null,
        disabledOpacity: .6,
        radius: 6,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        color: Tw.primary600,
        hoverColor: Tw.primary700,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (_saving) ...[
            const SpinIcon(size: 16, color: Tw.white),
            const SizedBox(width: 8),
          ],
          Text('Save steps'.tr, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
        ]),
      ),
    ]);
  }
}

class _StepCard extends StatelessWidget {
  const _StepCard({
    super.key,
    required this.step,
    required this.index,
    required this.generation,
    required this.errors,
    required this.disabled,
    required this.dirty,
    required this.onChange,
    required this.onCreateVariant,
    required this.onRemoveVariant,
  });

  final Map<String, dynamic> step;
  final int index;
  final int generation;
  final Map<String, List<String>> errors;
  final bool disabled;
  final bool dirty;
  final ValueChanged<Map<String, dynamic>> onChange;
  final VoidCallback onCreateVariant;
  final VoidCallback onRemoveVariant;

  List<String>? _errorsAt(String path) => errors['steps.$index.$path'];

  String get _prefix => 'step-${step['id']}-$generation';

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final border = dark ? AppColors.darkBorder : Tw.gray200;
    final variantFile = step['variant_file'];
    final hasVariant = variantFile != null && variantFile != '' && variantFile != false;
    final offer = step['offer'] is Map ? Map<String, dynamic>.from(step['offer'] as Map) : null;
    final bump = step['bump'] is Map ? Map<String, dynamic>.from(step['bump'] as Map) : null;
    final bumpOn = bump != null && (bump['enabled'] == true || bump['enabled'] == 1);
    final versionB = 'Version B:'.tr;

    Widget section({required String legend, required List<Widget> children}) => Container(
      padding: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: border))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(legend.toUpperCase(),
            style: twText(12, weight: FontWeight.w600, color: dark ? Tw.gray400 : Tw.gray500).copyWith(letterSpacing: .6)),
        for (final c in children) ...[const SizedBox(height: 12), c],
      ]),
    );

    final splitField = _StepField(
      label: 'Split (%)'.tr,
      error: _errorsAt('ab_split'),
      child: _TextInput(
        key: ValueKey('$_prefix-split'),
        initial: plainOrEmpty(step['ab_split']),
        number: true,
        onChanged: (v) => onChange({'ab_split': v}),
      ),
    );
    final winnerField = _StepField(
      label: 'Winner'.tr,
      error: _errorsAt('ab_winner'),
      child: TwSelect(
        value: '${step['ab_winner'] ?? ''}',
        options: const ['', 'a', 'b'],
        labelOf: (v) => switch (v) {
          'a' => 'Version A'.tr,
          'b' => 'Version B'.tr,
          _ => 'Still testing'.tr,
        },
        onChanged: (v) => onChange({'ab_winner': v.isEmpty ? null : v}),
      ),
    );

    return FunnelCard(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              decoration: BoxDecoration(color: dark ? Tw.gray800 : Tw.gray100, borderRadius: BorderRadius.circular(999)),
              child: Text('${index + 1}. ${stepTypeLabel(step['type'])}',
                  style: twText(12, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray700)),
            ),
            Text('${step['path'] ?? ''}',
                style: twText(12, color: dark ? Tw.gray400 : Tw.gray500).copyWith(fontFamily: 'monospace')),
          ],
        ),
        const SizedBox(height: 12),
        _StepField(
          label: 'Step name'.tr,
          error: _errorsAt('name'),
          child: _TextInput(
            key: ValueKey('$_prefix-name'),
            initial: '${step['name'] ?? ''}',
            maxLength: 100,
            onChanged: (v) => onChange({'name': v}),
          ),
        ),
        if (offer != null) ...[
          const SizedBox(height: 12),
          section(legend: 'Offer'.tr, children: _productFields(
            prefix: '$_prefix-offer',
            value: offer,
            errorsAt: (key) => _errorsAt('offer.$key'),
            onChange: (next) => onChange({'offer': next}),
          )),
        ],
        if (bump != null) ...[
          const SizedBox(height: 12),
          section(legend: 'Order bump'.tr, children: [
            _CheckRow(
              label: 'Offer this at checkout'.tr,
              value: bumpOn,
              onChanged: (v) => onChange({'bump': {...bump, 'enabled': v}}),
            ),
            if (bumpOn)
              ..._productFields(
                prefix: '$_prefix-bump',
                value: bump,
                errorsAt: (key) => _errorsAt('bump.$key'),
                onChange: (next) => onChange({'bump': next}),
              ),
          ]),
        ],
        const SizedBox(height: 12),
        section(legend: 'A/B test'.tr, children: hasVariant
            ? [
                Text.rich(
                  TextSpan(children: [
                    TextSpan(text: '$versionB '),
                    TextSpan(text: '$variantFile', style: const TextStyle(fontFamily: 'monospace')),
                  ]),
                  style: twText(12, color: dark ? Tw.gray400 : Tw.gray500),
                ),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: splitField),
                  const SizedBox(width: 12),
                  Expanded(child: winnerField),
                ]),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FunnelOutlineButton(
                    label: 'Remove version B'.tr,
                    icon: LucideIcons.trash2,
                    danger: true,
                    onTap: disabled ? null : onRemoveVariant,
                  ),
                ),
              ]
            : [
                Align(
                  alignment: Alignment.centerLeft,
                  child: FunnelOutlineButton(
                    label: 'Create version B'.tr,
                    icon: LucideIcons.sparkles,
                    tooltip: dirty ? 'Save your changes first'.tr : 'The AI writes a second version of this step. This uses AI tokens.'.tr,
                    onTap: disabled || dirty ? null : onCreateVariant,
                  ),
                ),
              ]),
      ]),
    );
  }

  /// ProductFields: the product a step sells, its offer or its order bump.
  List<Widget> _productFields({
    required String prefix,
    required Map<String, dynamic> value,
    required List<String>? Function(String key) errorsAt,
    required ValueChanged<Map<String, dynamic>> onChange,
  }) => [
    _StepField(
      label: 'Product name'.tr,
      error: errorsAt('name'),
      child: _TextInput(
        key: ValueKey('$prefix-name'),
        initial: '${value['name'] ?? ''}',
        onChanged: (v) => onChange({...value, 'name': v}),
      ),
    ),
    _StepField(
      label: 'Price'.tr,
      error: errorsAt('price'),
      child: _TextInput(
        key: ValueKey('$prefix-price'),
        initial: plainOrEmpty(value['price']),
        number: true,
        onChanged: (v) => onChange({...value, 'price': v}),
      ),
    ),
    _StepField(
      label: 'Description'.tr,
      error: errorsAt('description'),
      child: _TextInput(
        key: ValueKey('$prefix-description'),
        initial: '${value['description'] ?? ''}',
        lines: 2,
        onChanged: (v) => onChange({...value, 'description': v}),
      ),
    ),
  ];
}

/// `value ?? ''` for an input.
String plainOrEmpty(Object? value) => value == null ? '' : plainValue(value);

/// StepField: a small label, the input, and its errors.
class _StepField extends StatelessWidget {
  const _StepField({required this.label, required this.child, this.error});

  final String label;
  final Widget child;
  final List<String>? error;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(label, style: twText(12, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700)),
      const SizedBox(height: 4),
      child,
      if (error != null && error!.isNotEmpty) ...[
        const SizedBox(height: 4),
        Text(error!.join(' '), style: twText(12, color: dark ? Tw.red400 : Tw.red600)),
      ],
    ]);
  }
}

/// FIELD_CLASS input that owns its controller; a new key resets it.
class _TextInput extends StatefulWidget {
  const _TextInput({
    super.key,
    required this.initial,
    required this.onChanged,
    this.maxLength,
    this.lines = 1,
    this.number = false,
  });

  final String initial;
  final ValueChanged<String> onChanged;
  final int? maxLength;
  final int lines;
  final bool number;

  @override
  State<_TextInput> createState() => _TextInputState();
}

class _TextInputState extends State<_TextInput> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _controller,
    maxLength: widget.maxLength,
    minLines: widget.lines,
    maxLines: widget.lines,
    keyboardType: widget.number ? const TextInputType.numberWithOptions(decimal: true) : null,
    style: twText(14, color: context.isDark ? Tw.white : Tw.gray900),
    decoration: twInputDecoration(context, focus: Tw.primary600),
    onChanged: widget.onChanged,
  );
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({required this.label, required this.value, required this.onChanged});

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: Row(children: [
          SizedBox(
            width: 16,
            height: 16,
            child: Checkbox(
              value: value,
              onChanged: (v) => onChanged(v ?? false),
              activeColor: Tw.primary600,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(child: Text(label, style: twText(14, color: dark ? Tw.gray300 : Tw.gray700))),
        ]),
      ),
    );
  }
}
