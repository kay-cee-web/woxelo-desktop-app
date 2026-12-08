import 'package:flutter/material.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, twText;
import '../builder_chrome.dart';
import 'panel_shared.dart';

/// react-site/ReactSitePanels.jsx ReactSiteSettingsPanel (SettingsForm): the
/// name, description, favicon and the code put in `<head>` and before `</body>`.
///
/// [basicOnly] keeps only the name and description: apps don't send their head
/// or body code back, so those boxes would open blank and saving would wipe
/// them (the app builder's "App name & description").
class ReactSettingsPanel extends StatefulWidget {
  const ReactSettingsPanel({
    super.key,
    required this.panel,
    this.title = /*tr*/ 'Site settings',
    this.nameLabel = /*tr*/ 'Site name',
    this.basicOnly = false,
  });

  final BuilderPanelContext panel;

  /// The drawer's title for this section (the drawer draws it).
  final String title;
  final String nameLabel;
  final bool basicOnly;

  @override
  State<ReactSettingsPanel> createState() => _ReactSettingsPanelState();
}

class _Field {
  const _Field(this.key, this.label, {this.rows, this.code = false, this.hint, this.placeholder, this.required = false});

  final String key;
  final String label;
  final int? rows;
  final bool code;
  final String? hint;
  final String? placeholder;
  final bool required;
}

class _ReactSettingsPanelState extends State<ReactSettingsPanel> {
  static const _keys = ['name', 'description', 'favicon_url', 'head_code', 'body_code'];

  late final Map<String, TextEditingController> _form = {
    for (final key in _keys) key: TextEditingController(text: _initial(key)),
  };
  Map<String, List<String>> _errors = {};
  bool _saving = false;

  String _initial(String key) {
    final value = widget.panel.site.raw[key];
    return value == null ? '' : '$value';
  }

  @override
  void dispose() {
    for (final c in _form.values) {
      c.dispose();
    }
    super.dispose();
  }

  List<_Field> get _fields => [
    _Field('name', widget.nameLabel.tr, required: true),
    _Field('description', 'Description'.tr, rows: 3),
    if (!widget.basicOnly) ...[
      _Field('favicon_url', 'Favicon URL'.tr, placeholder: 'https://…'),
      _Field('head_code', 'Code in <head>'.tr, rows: 5, code: true, hint: 'For analytics or verification tags.'.tr),
      _Field('body_code', 'Code before </body>'.tr, rows: 5, code: true),
    ],
  ];

  String _v(String key) => _form[key]!.text;
  String? _orNull(String value) => value.isEmpty ? null : value;

  Future<void> _submit() async {
    if (_saving) return;
    // The browser's `required` check on the name input.
    if (_v('name').isEmpty) {
      setState(() => _errors = {'name': ['Please fill out this field.'.tr]});
      return;
    }
    final panel = widget.panel;
    setState(() {
      _saving = true;
      _errors = {};
    });
    try {
      // The backend expects null, not an empty string, for a field left blank.
      final next = await panel.api.saveSettings(panel.slug, {
        'name': _v('name').trim(),
        'description': _orNull(_v('description').trim()),
        if (!widget.basicOnly) ...{
          'favicon_url': _orNull(_v('favicon_url').trim()),
          'head_code': _orNull(_v('head_code')),
          'body_code': _orNull(_v('body_code')),
        },
      });
      // The backend starts any build the new settings need.
      panel.onSaved(next);
      panel.close();
    } catch (e) {
      if (mounted) setState(() => _errors = panelFieldErrors(e));
      panel.notify(panelErrorMessage(e, 'Could not save the settings.'.tr));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final fields = _fields;
    return PanelBody(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final f in fields) ...[
          Text(f.label, style: twText(14, weight: FontWeight.w500, color: dark ? Tw.white : Tw.gray900)),
          const SizedBox(height: 4),
          TextField(
            key: ValueKey('site-${f.key}'),
            controller: _form[f.key],
            minLines: f.rows,
            maxLines: f.rows ?? 1,
            enableSuggestions: !f.code,
            autocorrect: !f.code,
            style: panelFieldText(context, mono: f.code, size: f.code ? 12 : 14),
            decoration: panelFieldDecoration(context, hint: f.placeholder, error: _errors[f.key] != null),
            onSubmitted: f.rows == null ? (_) => _submit() : null,
          ),
          if (f.hint != null) PanelHint(f.hint!),
          PanelFieldError(_errors[f.key]),
          const SizedBox(height: 16),
        ],
        PanelSubmitButton(label: 'Save settings'.tr, saving: _saving, onTap: _saving ? null : _submit),
      ]),
    );
  }
}
