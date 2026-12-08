import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart';
import '../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, twText;
import 'email_api.dart';
import 'email_pages_api.dart';
import 'email_widgets.dart';

/// contacts/AddContactModal.jsx: the `max-w-lg rounded-md` panel top-right
/// to add a contact to the list (or edit one). Country and City are the
/// countriesnow.space lists, City loading once a country is picked. Resolves
/// true once saved.
Future<bool> showContactDialog(BuildContext context, {required String listId, EmailRow? editing}) async {
  final saved = await showEmailDialog<bool>(
    context,
    alignment: Alignment.topRight,
    padding: const EdgeInsets.all(8),
    barrierColor: const Color(0x66000000),
    builder: (_) => ContactDialog(listId: listId, editing: editing),
  );
  return saved ?? false;
}

class ContactDialog extends ConsumerStatefulWidget {
  const ContactDialog({super.key, required this.listId, this.editing});

  final String listId;
  final EmailRow? editing;

  @override
  ConsumerState<ContactDialog> createState() => _ContactDialogState();
}

class _ContactDialogState extends ConsumerState<ContactDialog> {
  late final _firstName = TextEditingController(text: _pick('first_name'));
  late final _lastName = TextEditingController(text: _pick('last_name'));
  late final _email = TextEditingController(text: _pick('email'));
  late final _phone = TextEditingController(text: _pick('phone'));
  late final _address = TextEditingController(text: _pick('address'));
  late String _country = _pick('country');
  late String _city = _pick('city');

  /// The web's initialiser (`status === 1 || 'active' ? 'active' : 'active'`)
  /// always starts on 'active', editing or not.
  String _status = 'active';

  final Map<String, String> _errors = {};
  bool _loading = false;
  bool _closing = false;
  List<String> _countries = const [];
  List<String> _cities = const [];
  bool _loadingCountries = true;
  bool _loadingCities = false;
  int _citiesRequest = 0;

  bool get _isEditing => widget.editing != null;

  String _pick(String key) {
    final v = widget.editing?[key];
    return jsTruthy(v) ? jsToString(v) : '';
  }

  @override
  void initState() {
    super.initState();
    _loadCountries();
    // An edited contact's country loads its cities, keeping the saved city
    // (the web's effect clears it here, losing it on every edit).
    if (_country.isNotEmpty) _loadCities(keepCity: true);
  }

  @override
  void dispose() {
    for (final c in [_firstName, _lastName, _email, _phone, _address]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadCountries() async {
    try {
      final list = await ref.read(emailPagesApiProvider).fetchCountries();
      if (mounted) setState(() => _countries = list);
    } catch (_) {
      if (mounted) showToast(context, 'Could not load countries.'.tr, error: true);
    } finally {
      if (mounted) setState(() => _loadingCountries = false);
    }
  }

  /// The `[form.country]` effect: clear the cities and the city, then load.
  Future<void> _loadCities({bool keepCity = false}) async {
    final request = ++_citiesRequest;
    if (_country.isEmpty) {
      setState(() {
        _cities = const [];
        _loadingCities = false;
      });
      return;
    }
    setState(() {
      _loadingCities = true;
      _cities = const [];
      if (!keepCity) _city = '';
    });
    List<String> cities = const [];
    try {
      cities = await ref.read(emailPagesApiProvider).fetchCities(_country);
    } catch (_) {
      cities = const [];
    }
    if (!mounted || request != _citiesRequest) return;
    setState(() {
      _cities = cities;
      _loadingCities = false;
    });
  }

  Map<String, String> _validate() {
    final e = <String, String>{};
    if (_firstName.text.trim().isEmpty) e['first_name'] = 'First name is required'.tr;
    if (_email.text.trim().isEmpty) {
      e['email'] = 'Email is required'.tr;
    } else if (!RegExp(r'\S+@\S+\.\S+').hasMatch(_email.text)) {
      e['email'] = 'Enter a valid email address'.tr;
    }
    return e;
  }

  Future<void> _submit() async {
    if (_loading || _closing) return;
    final errs = _validate();
    if (errs.isNotEmpty) {
      setState(() => _errors
        ..clear()
        ..addAll(errs));
      return;
    }
    final form = ContactForm(
      firstName: _firstName.text,
      lastName: _lastName.text,
      email: _email.text,
      phone: _phone.text,
      country: _country,
      city: _city,
      address: _address.text,
      status: _status,
    );
    setState(() => _loading = true);
    setEmailDialogBusy(context, true);
    final api = ref.read(emailPagesApiProvider);
    String? message;
    String? error;
    try {
      message = _isEditing
          ? await api.updateContact(widget.editing!['id'], form)
          : await api.createContact(form, listId: widget.listId);
    } on ApiException catch (e) {
      error = e.message;
    }
    if (!mounted) return;
    setEmailDialogBusy(context, false);
    setState(() => _loading = false);
    if (error != null) {
      showToast(context, error.isNotEmpty ? error : (_isEditing ? 'Failed to update contact.'.tr : 'Failed to add contact.'.tr),
          error: true);
      return;
    }
    showToast(context, message ?? (_isEditing ? 'Contact updated successfully!'.tr : 'Contact added successfully!'.tr));
    _closing = true;
    await Future<void>.delayed(const Duration(seconds: 1));
    if (mounted) Navigator.of(context).pop(true);
  }

  void _cancel() {
    if (_loading) return;
    Navigator.of(context).maybePop();
  }

  void _clearError(String key) {
    if ((_errors[key] ?? '').isNotEmpty) setState(() => _errors[key] = '');
  }

  Widget _field(String key, String label, TextEditingController c, {bool required = false}) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EmailLabel(label, required: required),
          EmailInput(
            controller: c,
            enabled: !_loading,
            error: (_errors[key] ?? '').isNotEmpty,
            radius: 12,
            lightBorder: Tw.gray200,
            lightBg: Tw.gray50,
            darkBg: Tw.darkBg,
            onChanged: (_) => _clearError(key),
            onSubmitted: (_) => _submit(),
          ),
          EmailFieldError(_errors[key]),
        ],
      );

  /// [hint] is the empty option (the web's `Select {label}`), [labelOf] how an option reads.
  Widget _select(String label, String value, List<String> options, ValueChanged<String> onChanged,
      {required String hint, bool isLoading = false, bool disabled = false, String Function(String)? labelOf}) {
    final dark = context.isDark;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      EmailLabel(label),
      Stack(alignment: Alignment.centerRight, children: [
        EmailSelect(
          value: value,
          enabled: !_loading && !isLoading && !disabled,
          radius: 12,
          lightBorder: Tw.gray200,
          darkBg: Tw.darkBg,
          options: [
            EmailOption('', isLoading ? 'Loading…'.tr : hint),
            for (final o in options) EmailOption(o, labelOf?.call(o) ?? o),
          ],
          onChanged: onChanged,
        ),
        if (isLoading)
          Positioned(
            right: 12,
            child: IgnorePointer(
              child: Container(
                color: dark ? Tw.darkBg : Tw.white,
                child: const SpinIcon(size: 16, color: Tw.gray400),
              ),
            ),
          ),
      ]),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return EmailModalCard(
      width: 512,
      radius: 6,
      maxHeight: MediaQuery.sizeOf(context).height * .95,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_isEditing ? 'Edit Contact'.tr : 'Add Contact'.tr,
                    style: twText(24, lineHeight: 32, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
                const SizedBox(height: 2),
                Text(
                    _isEditing
                        ? 'Update contact information'.tr
                        : 'Input and Save New Contact Information Seamlessly'.tr,
                    style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
              ]),
            ),
            EmailCloseButton(onTap: _loading ? null : _cancel),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: _field('first_name', 'First Name'.tr, _firstName, required: true)),
              const SizedBox(width: 16),
              Expanded(child: _field('last_name', 'Last Name'.tr, _lastName)),
            ]),
            const SizedBox(height: 16),
            _field('email', 'Email'.tr, _email, required: true),
            const SizedBox(height: 16),
            _field('phone', 'Phone'.tr, _phone),
            const SizedBox(height: 16),
            _select('Country'.tr, _country, _countries, (v) {
              if (v == _country) return;
              setState(() => _country = v);
              _loadCities();
            }, hint: 'Select Country'.tr, isLoading: _loadingCountries),
            const SizedBox(height: 16),
            _select('City'.tr, _city, _cities, (v) => setState(() => _city = v),
                isLoading: _loadingCities,
                disabled: _country.isEmpty,
                hint: _country.isEmpty ? 'Select a country first'.tr : 'Select City'.tr),
            const SizedBox(height: 16),
            EmailLabel('Address'.tr),
            EmailInput(
              controller: _address,
              lines: 3,
              enabled: !_loading,
              radius: 12,
              lightBorder: Tw.gray200,
              lightBg: Tw.gray50,
              darkBg: Tw.darkBg,
            ),
            const SizedBox(height: 16),
            _select('Status'.tr, _status, const ['active', 'inactive'], (v) => setState(() => _status = v),
                hint: 'Select Status'.tr, labelOf: (o) => o == 'active' ? 'active'.tr : 'inactive'.tr),
            const SizedBox(height: 24),
            Row(children: [
              _RoundButton(
                label: _loading
                    ? (_isEditing ? 'Saving…'.tr : 'Adding…'.tr)
                    : (_isEditing ? 'Save Changes'.tr : 'Add Contact'.tr),
                primary: true,
                busy: _loading,
                onTap: _loading ? null : _submit,
              ),
              const SizedBox(width: 12),
              _RoundButton(label: 'Cancel'.tr, primary: false, onTap: _loading ? null : _cancel),
            ]),
          ]),
        ),
      ]),
    );
  }
}

/// `px-8 py-2.5 rounded-full font-semibold`: primary or grey.
class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.label, required this.primary, required this.onTap, this.busy = false});

  final String label;
  final bool primary;
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final enabled = onTap != null;
    final bg = primary
        ? (busy ? Tw.primary400 : Tw.primary600)
        : (dark ? Tw.gray700 : Tw.gray200);
    final hover = primary ? Tw.primary700 : (dark ? Tw.gray600 : Tw.gray300);
    return Opacity(
      opacity: !primary && !enabled ? .5 : 1,
      child: Hoverable(
        onTap: onTap,
        builder: (h) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 10),
          decoration: BoxDecoration(color: h && enabled ? hover : bg, borderRadius: BorderRadius.circular(999)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (busy) ...[const SpinIcon(size: 16, color: Tw.white), const SizedBox(width: 8)],
            Text(label,
                style: twText(16,
                    weight: FontWeight.w600, color: primary ? Tw.white : (dark ? Tw.gray300 : Tw.gray700))),
          ]),
        ),
      ),
    );
  }
}
