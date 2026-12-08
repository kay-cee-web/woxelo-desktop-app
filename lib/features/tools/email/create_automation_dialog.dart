import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, twText;
import 'email_widgets.dart';

/// email-automation/CreateAutomationModal.jsx — the centred `max-w-xl`
/// sequence builder. Nothing is sent to the API (the web keeps automations in
/// page state only); resolves to `{ name, trigger, description, steps }` with
/// `steps` the number of email steps.
Future<Map<String, dynamic>?> showCreateAutomationDialog(BuildContext context) =>
    showEmailDialog<Map<String, dynamic>>(context, builder: (_) => const CreateAutomationDialog());

const automationTriggerOptions = [
  EmailOption('signup', /*tr*/ 'New Subscriber Signup'),
  EmailOption('purchase', /*tr*/ 'After Purchase'),
  EmailOption('abandoned', /*tr*/ 'Abandoned Cart'),
  EmailOption('tag_added', /*tr*/ 'Tag Added'),
  EmailOption('date', /*tr*/ 'Specific Date'),
  EmailOption('manual', /*tr*/ 'Manual Enrollment'),
];

class _Step {
  final subject = TextEditingController();
  final delayDays = TextEditingController(text: '1');
  final delayHours = TextEditingController(text: '0');

  void dispose() {
    subject.dispose();
    delayDays.dispose();
    delayHours.dispose();
  }
}

class CreateAutomationDialog extends StatefulWidget {
  const CreateAutomationDialog({super.key});

  @override
  State<CreateAutomationDialog> createState() => _CreateAutomationDialogState();
}

class _CreateAutomationDialogState extends State<CreateAutomationDialog> {
  final _name = TextEditingController();
  final _description = TextEditingController();
  String _trigger = '';
  final List<_Step> _steps = [_Step()];
  Map<String, String> _errors = {};

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    for (final s in _steps) {
      s.dispose();
    }
    super.dispose();
  }

  Map<String, String> _validate() => {
        if (_name.text.trim().isEmpty) 'name': 'Sequence name is required'.tr,
        if (_trigger.trim().isEmpty) 'trigger': 'Trigger is required'.tr,
        for (final (i, s) in _steps.indexed)
          if (s.subject.text.trim().isEmpty) 'step_$i': 'Email subject required'.tr,
      };

  void _submit() {
    final errs = _validate();
    if (errs.isNotEmpty) {
      setState(() => _errors = errs);
      return;
    }
    Navigator.of(context).pop(<String, dynamic>{
      'name': _name.text,
      'trigger': _trigger,
      'description': _description.text,
      'steps': _steps.length,
    });
  }

  void _clear(String key) {
    if (_errors[key]?.isNotEmpty ?? false) setState(() => _errors = {..._errors, key: ''});
  }

  bool _hasError(String key) => _errors[key]?.isNotEmpty ?? false;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return EmailModalCard(
      width: 576,
      maxHeight: MediaQuery.sizeOf(context).height * .9,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        EmailModalHeader(
          icon: LucideIcons.workflow,
          iconBg: Ec.purple50,
          iconBgDark: tw(Ec.purple900, .3),
          iconFg: Ec.purple600,
          iconFgDark: Ec.purple400,
          title: 'Create Email Automation'.tr,
          subtitle: 'Automate your email follow-up workflow'.tr,
          onClose: () => Navigator.of(context).maybePop(),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            EmailLabel('Sequence Name'.tr, required: true),
            EmailInput(
              controller: _name,
              placeholder: 'e.g. Welcome Series'.tr,
              error: _hasError('name'),
              onChanged: (_) => _clear('name'),
              onSubmitted: (_) => _submit(),
            ),
            EmailFieldError(_errors['name']),
            const SizedBox(height: 16),
            EmailLabel('Trigger'.tr, required: true),
            EmailSelect(
              value: _trigger,
              error: _hasError('trigger'),
              options: [
                EmailOption('', 'Select a trigger...'.tr),
                for (final o in automationTriggerOptions) EmailOption(o.value, o.label.tr),
              ],
              onChanged: (v) => setState(() {
                _trigger = v;
                _errors = {..._errors, 'trigger': ''};
              }),
            ),
            EmailFieldError(_errors['trigger']),
            const SizedBox(height: 16),
            EmailLabel('Description'.tr),
            EmailInput(controller: _description, placeholder: 'Describe the goal of this sequence...'.tr, lines: 2),
            const SizedBox(height: 20),
            // Steps
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(children: [
                Expanded(
                  child: Text('Email Steps ({count})'.trf({'count': _steps.length}),
                      style: twText(14, weight: FontWeight.w700, color: dark ? Tw.gray200 : Tw.gray800)),
                ),
                Hoverable(
                  onTap: () => setState(() => _steps.add(_Step())),
                  builder: (hover) {
                    final c = hover ? (dark ? Tw.primary300 : Tw.primary700) : (dark ? Tw.primary400 : Tw.primary600);
                    return Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(LucideIcons.plus, size: 14, color: c),
                      const SizedBox(width: 4),
                      Text('Add Step'.tr, style: twText(12, weight: FontWeight.w600, color: c)),
                    ]);
                  },
                ),
              ]),
            ),
            for (final (i, step) in _steps.indexed) ...[
              if (i > 0) const SizedBox(height: 12),
              _stepCard(i, step, dark),
            ],
            const SizedBox(height: 20),
            EmailModalActions(
              submitLabel: 'Create Automation'.tr,
              onSubmit: _submit,
              onCancel: () => Navigator.of(context).maybePop(),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _stepCard(int i, _Step step, bool dark) {
    Widget delay(String label, TextEditingController c) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            EmailLabel(label, small: true),
            EmailInput(
              controller: c,
              digitsOnly: true,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              onSubmitted: (_) => _submit(),
            ),
          ]),
        );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: dark ? tw(Tw.gray800, .5) : Tw.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(children: [
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: const BoxDecoration(shape: BoxShape.circle, color: Tw.primary600),
              child: Text('${i + 1}', style: twText(12, weight: FontWeight.w700, color: Tw.white)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text('Email {n}'.trf({'n': i + 1}),
                  style: twText(14, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray700)),
            ),
            if (_steps.length > 1)
              Hoverable(
                tooltip: 'Remove step'.tr,
                onTap: () {
                  final removed = _steps.removeAt(i);
                  setState(() {});
                  // Its fields let go of the controllers on the next build.
                  WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
                },
                builder: (hover) => AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: hover ? (dark ? tw(Tw.red900, .2) : Tw.red50) : null,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Icon(LucideIcons.trash2,
                      size: 16, color: hover ? (dark ? Tw.red400 : Tw.red600) : Tw.red400),
                ),
              ),
          ]),
        ),
        EmailLabel('Subject'.tr, small: true),
        EmailInput(
          controller: step.subject,
          placeholder: 'Email subject line...'.tr,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          error: _hasError('step_$i'),
          onChanged: (_) => _clear('step_$i'),
          onSubmitted: (_) => _submit(),
        ),
        EmailFieldError(_errors['step_$i']),
        if (i > 0) ...[
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            delay('Delay (days)'.tr, step.delayDays),
            const SizedBox(width: 12),
            delay('Delay (hours)'.tr, step.delayHours),
          ]),
        ],
      ]),
    );
  }
}
