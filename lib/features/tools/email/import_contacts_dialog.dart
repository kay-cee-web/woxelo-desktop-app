import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart';
import '../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, twText;
import 'email_pages_api.dart';
import 'email_widgets.dart';

/// contacts/ImportContactModal.jsx: a three-step CSV import. 1 — choose a
/// .csv (Browse… or drop it), preview its first rows, "Import Contact"
/// uploads it to /store-imported-contact; 2 — map CSV columns to contact
/// fields (auto-matched by header name), "Upload Contacts" sends the file with
/// each field's 1-based column to /upload-imported-contact/{listId}.
/// Resolves true once imported.
Future<bool> showImportContactsDialog(BuildContext context, {required String listId}) async {
  final done = await showEmailDialog<bool>(
    context,
    alignment: Alignment.topRight,
    padding: const EdgeInsets.all(8),
    barrierColor: const Color(0x66000000),
    builder: (_) => ImportContactsDialog(listId: listId),
  );
  return done ?? false;
}

/// parseCSV: naive quote-aware split, first line the headers, blank rows dropped.
({List<String> headers, List<List<String>> rows}) parseCsv(String text) {
  final lines = text.trim().split('\n');
  if (lines.length < 2) return (headers: const [], rows: const []);
  List<String> parseRow(String line) {
    final result = <String>[];
    final current = StringBuffer();
    var inQuotes = false;
    for (final ch in line.split('')) {
      if (ch == '"') {
        inQuotes = !inQuotes;
      } else if (ch == ',' && !inQuotes) {
        result.add(current.toString().trim());
        current.clear();
      } else {
        current.write(ch);
      }
    }
    result.add(current.toString().trim());
    return result;
  }

  return (
    headers: parseRow(lines.first),
    rows: lines.skip(1).map(parseRow).where((r) => r.any((c) => c.isNotEmpty)).toList(),
  );
}

/// CONTACT_FIELDS: (key, label, required).
const contactImportFields = [
  ('first_name', /*tr*/ 'First Name', true),
  ('last_name', /*tr*/ 'Last Name', false),
  ('email', /*tr*/ 'Email', true),
  ('phone', /*tr*/ 'Phone', false),
  ('country', /*tr*/ 'Country', false),
  ('city', /*tr*/ 'City', false),
  ('address', /*tr*/ 'Address', false),
];

/// FIELD_TO_BACKEND.
const _backendKeys = {
  'first_name': 'import_firstname',
  'last_name': 'import_lastname',
  'email': 'import_email',
  'phone': 'import_phone',
  'country': 'import_country',
  'city': 'import_city',
  'address': 'import_address',
};

/// autoMap: exact key/label match first, then "contains". Column indexes.
///
/// The web stores the matched *header name* while its selects list
/// "Column N", so auto-matched fields show as "Skip" and are dropped from
/// the upload; here the match is the column itself, so it sticks.
Map<String, int> autoMapColumns(List<String> headers) {
  final lower = headers.map((h) => h.toLowerCase().trim()).toList();
  final out = <String, int>{};
  for (final (key, label, _) in contactImportFields) {
    var i = lower.indexWhere((h) => h == key.toLowerCase() || h == label.toLowerCase());
    if (i == -1) i = lower.indexWhere((h) => h.contains(key.toLowerCase()) || h.contains(label.toLowerCase()));
    if (i != -1) out[key] = i;
  }
  return out;
}

/// handleUploadContacts' `finalMapping`: backend key → 1-based column.
Map<String, int> backendMapping(Map<String, int> mapping) => {
      for (final e in mapping.entries)
        if (_backendKeys[e.key] != null) _backendKeys[e.key]!: e.value + 1,
    };

class ImportContactsDialog extends ConsumerStatefulWidget {
  const ImportContactsDialog({super.key, required this.listId});

  final String listId;

  @override
  ConsumerState<ImportContactsDialog> createState() => _ImportContactsDialogState();
}

class _ImportContactsDialogState extends ConsumerState<ImportContactsDialog> {
  int _step = 1;
  CsvFile? _file;
  List<String> _originalHeaders = const [];
  List<List<String>> _rows = const [];
  bool _parsed = false;

  /// field key → 0-based column.
  Map<String, int> _mapping = {};
  bool _loading = false;
  bool _closing = false;
  bool _dragActive = false;

  List<String> get _numbered => [for (var i = 0; i < _originalHeaders.length; i++) 'Column {n}'.trf({'n': i + 1})];

  void _setLoading(bool v) {
    setState(() => _loading = v);
    setEmailDialogBusy(context, v);
  }

  /// handleFile: only .csv; parse and auto-map.
  void _handleFile(CsvFile? selected) {
    if (selected == null || !selected.name.endsWith('.csv')) {
      showToast(context, 'Please select a valid CSV file.'.tr, error: true);
      return;
    }
    setState(() => _file = selected);
    final parsed = parseCsv(selected.text);
    if (parsed.headers.isEmpty) {
      showToast(context, 'CSV file appears to be empty or invalid.'.tr, error: true);
      return;
    }
    setState(() {
      _originalHeaders = parsed.headers;
      _rows = parsed.rows;
      _parsed = true;
      _mapping = autoMapColumns(parsed.headers);
    });
  }

  Future<void> _browse() async {
    if (_loading) return;
    final file = await ref.read(csvPickerProvider)();
    if (file == null || !mounted) return;
    _handleFile(file);
  }

  /// Step 1 → 2: upload the file to /store-imported-contact.
  Future<void> _uploadFile() async {
    final file = _file;
    if (file == null || _loading) return;
    _setLoading(true);
    try {
      await ref.read(emailPagesApiProvider).importContacts(file);
      if (mounted) setState(() => _step = 2);
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message.isNotEmpty ? e.message : 'Failed to upload file.'.tr, error: true);
    } finally {
      if (mounted) _setLoading(false);
    }
  }

  /// Step 2: send the mapping.
  Future<void> _uploadContacts() async {
    if (_loading || _closing) return;
    final missing = contactImportFields.where((f) => f.$3 && !_mapping.containsKey(f.$1)).toList();
    if (missing.isNotEmpty) {
      showToast(context, 'Please map required fields: {fields}'.trf({'fields': missing.map((f) => f.$2.tr).join(', ')}), error: true);
      return;
    }
    final file = _file;
    if (file == null) {
      showToast(context, 'File not found.'.tr, error: true);
      return;
    }
    _setLoading(true);
    try {
      final message = await ref.read(emailPagesApiProvider).uploadImportedContact(widget.listId, backendMapping(_mapping), file);
      if (!mounted) return;
      showToast(context, message);
      _closing = true;
      _setLoading(false);
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) {
        showToast(context, e.message.isNotEmpty ? e.message : 'Failed to import contacts.'.tr, error: true);
        _setLoading(false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return EmailModalCard(
      width: 672,
      radius: 8,
      height: MediaQuery.sizeOf(context).height * .96,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.fromLTRB(32, 28, 32, 16),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: dark ? Tw.gray700 : Tw.gray100))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Import Contacts'.tr,
                    style: twText(24, lineHeight: 32, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
                const SizedBox(height: 2),
                Text('Effortlessly Transfer and Add Contact Information from External Sources'.tr,
                    style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
              ]),
            ),
            EmailCloseButton(onTap: _loading ? null : () => Navigator.of(context).maybePop()),
          ]),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _Steps(current: _step),
              const SizedBox(height: 24),
              if (_step == 1) ..._stepOne(dark) else if (_parsed) ..._stepTwo(dark),
            ]),
          ),
        ),
      ]),
    );
  }

  List<Widget> _stepOne(bool dark) => [
        Text('Choose CSV file with contacts'.tr,
            style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700)),
        const SizedBox(height: 8),
        Row(children: [
          _SmallButton(
            label: 'Browse…'.tr,
            onTap: _browse,
            bg: null,
            hoverBg: dark ? Tw.gray700 : Tw.gray50,
            fg: dark ? Tw.gray300 : Tw.gray700,
            border: dark ? Tw.gray600 : Tw.gray300,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: dark ? Tw.gray800 : Tw.gray50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: dark ? Tw.gray600 : Tw.gray200),
              ),
              child: Text(_file?.name ?? 'No file chosen'.tr,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: twText(14, color: dark ? Tw.gray400 : Tw.gray600)),
            ),
          ),
          const SizedBox(width: 12),
          _SmallButton(
            label: _loading ? 'Uploading…'.tr : 'Import Contact'.tr,
            busy: _loading,
            onTap: _file == null || _loading ? null : _uploadFile,
            bg: _file == null || _loading ? Tw.gray400 : Tw.gray700,
            hoverBg: Tw.gray800,
            fg: Tw.white,
            bold: true,
          ),
        ]),
        if (_file == null) ...[
          const SizedBox(height: 20),
          DropTarget(
            enable: ModalRoute.isCurrentOf(context) ?? true,
            onDragEntered: (_) => setState(() => _dragActive = true),
            onDragExited: (_) => setState(() => _dragActive = false),
            onDragDone: (detail) async {
              setState(() => _dragActive = false);
              if (detail.files.isEmpty) return;
              final f = detail.files.first;
              final bytes = await f.readAsBytes();
              if (mounted) _handleFile(CsvFile(name: f.name, bytes: bytes));
            },
            child: Hoverable(
              onTap: _browse,
              builder: (hover) => AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
                decoration: BoxDecoration(
                  color: hover || _dragActive ? (dark ? tw(Tw.gray800, .5) : Tw.gray50) : null,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: hover || _dragActive ? Tw.primary400 : (dark ? Tw.gray600 : Tw.gray300), width: 2),
                ),
                child: Column(children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(shape: BoxShape.circle, color: dark ? Tw.gray700 : Tw.gray100),
                    child: Icon(LucideIcons.upload, size: 28, color: dark ? Tw.gray500 : Tw.gray400),
                  ),
                  const SizedBox(height: 12),
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(text: 'Drop your CSV here or '.tr),
                      TextSpan(text: 'browse'.tr, style: TextStyle(color: dark ? Tw.primary400 : Tw.primary600)),
                    ]),
                    textAlign: TextAlign.center,
                    style: twText(14, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray700),
                  ),
                  const SizedBox(height: 2),
                  Text('Only .csv files are supported'.tr, style: twText(12, color: dark ? Tw.gray500 : Tw.gray400)),
                ]),
              ),
            ),
          ),
        ],
        if (_parsed && _rows.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text('PREVIEW ({count} ROWS DETECTED)'.trf({'count': _rows.length}),
              style: twText(12, weight: FontWeight.w600, color: dark ? Tw.gray400 : Tw.gray500)),
          const SizedBox(height: 8),
          _PreviewTable(headers: _numbered, rows: _rows.take(5).toList(), mappingHeader: false),
        ],
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: dark ? tw(Tw.blue900, .2) : Tw.blue50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: dark ? const Color(0xFF1E40AF) : Ec.blue100),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(LucideIcons.alertCircle, size: 16, color: dark ? Ec.blue400 : Tw.blue500),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: 'CSV must include columns: '.tr),
                  const TextSpan(text: 'first_name, email', style: TextStyle(fontWeight: FontWeight.w600)),
                  TextSpan(text: '. Optional: last_name, phone, country, city, address, status.'.tr),
                ]),
                style: twText(12, color: dark ? Tw.blue300 : Tw.blue700),
              ),
            ),
          ]),
        ),
      ];

  List<Widget> _stepTwo(bool dark) => [
        _PreviewTable(headers: _numbered, rows: _rows.take(5).toList(), mappingHeader: true),
        const SizedBox(height: 20),
        Text.rich(
          TextSpan(children: [
            TextSpan(text: 'Map CSV columns to contact fields'.tr),
            TextSpan(
                text: '  (* required)'.tr,
                style: twText(12, weight: FontWeight.w400, color: dark ? Tw.gray500 : Tw.gray400)),
          ]),
          style: twText(14, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray700),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < contactImportFields.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 16),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _mappingField(contactImportFields[i], dark)),
            const SizedBox(width: 16),
            Expanded(
                child: i + 1 < contactImportFields.length ? _mappingField(contactImportFields[i + 1], dark) : const SizedBox()),
          ]),
        ],
        const SizedBox(height: 20),
        Row(children: [
          _SmallButton(
            label: _loading ? 'Uploading…'.tr : 'Upload Contacts'.tr,
            icon: LucideIcons.arrowRight,
            busy: _loading,
            onTap: _loading ? null : _uploadContacts,
            bg: _loading ? Tw.primary400 : Tw.primary600,
            hoverBg: Tw.primary700,
            fg: Tw.white,
            bold: true,
          ),
          const Spacer(),
          Opacity(
            opacity: _loading ? .5 : 1,
            child: Hoverable(
              onTap: _loading ? null : () => setState(() => _step = 1),
              builder: (hover) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                child: Text('← Back'.tr,
                    style: twText(14,
                        color: hover ? (dark ? Tw.gray200 : Tw.gray700) : (dark ? Tw.gray400 : Tw.gray500))),
              ),
            ),
          ),
        ]),
      ];

  Widget _mappingField((String, String, bool) field, bool dark) {
    final (key, label, required) = field;
    final col = _mapping[key];
    final original = col != null && col < _originalHeaders.length ? _originalHeaders[col] : '';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text.rich(
          TextSpan(children: [
            TextSpan(text: label.tr),
            if (required) const TextSpan(text: ' *', style: TextStyle(color: Tw.red500)),
            if (original.isNotEmpty)
              TextSpan(
                  text: '   → $original',
                  style: TextStyle(fontSize: 10, color: dark ? Tw.emerald400 : Tw.emerald600)),
          ]),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: twText(12, weight: FontWeight.w500, color: dark ? Tw.gray400 : Tw.gray600),
        ),
      ),
      EmailSelect(
        value: col == null ? '' : '$col',
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        lightBorder: Tw.gray200,
        darkBorder: Tw.gray600,
        darkBg: Tw.gray800,
        options: [
          EmailOption('', '— Skip —'.tr),
          for (final (i, h) in _numbered.indexed) EmailOption('$i', h),
        ],
        onChanged: (v) => setState(() {
          if (v.isEmpty) {
            _mapping.remove(key);
          } else {
            _mapping[key] = int.parse(v);
          }
        }),
      ),
    ]);
  }
}

/// The 1 · Choose File — 2 · Map Columns — 3 · Upload indicator.
class _Steps extends StatelessWidget {
  const _Steps({required this.current});

  final int current;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    const labels = [/*tr*/ 'Choose File', /*tr*/ 'Map Columns', /*tr*/ 'Upload'];
    return Row(children: [
      for (var i = 0; i < 3; i++) ...[
        if (i > 0) const SizedBox(width: 8),
        Builder(builder: (_) {
          final step = i + 1;
          final done = current > step;
          final active = current == step;
          return Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done ? Tw.emerald500 : (active ? Tw.primary600 : (dark ? Tw.gray700 : Tw.gray200)),
              ),
              child: done
                  ? const Icon(LucideIcons.checkCircle2, size: 14, color: Tw.white)
                  : Text('$step',
                      style: twText(12,
                          weight: FontWeight.w700, color: active ? Tw.white : (dark ? Tw.gray400 : Tw.gray500))),
            ),
            const SizedBox(width: 6),
            Text(labels[i].tr,
                style: twText(12,
                    weight: FontWeight.w500,
                    color: active ? (dark ? Tw.primary400 : Tw.primary600) : (dark ? Tw.gray500 : Tw.gray400))),
          ]);
        }),
        if (i < 2) ...[
          const SizedBox(width: 8),
          Expanded(
            child: Container(
                height: 1, color: current > i + 1 ? Tw.emerald400 : (dark ? Tw.gray700 : Tw.gray200)),
          ),
        ],
      ],
    ]);
  }
}

/// The first rows of the CSV, scrolling sideways; [mappingHeader] gives the
/// step-2 `bg-primary-50` header row.
class _PreviewTable extends StatelessWidget {
  const _PreviewTable({required this.headers, required this.rows, required this.mappingHeader});

  final List<String> headers;
  final List<List<String>> rows;
  final bool mappingHeader;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final cols = headers.length;
    Widget cell(String text, {bool head = false}) => Container(
          constraints: const BoxConstraints(maxWidth: 180),
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: head && mappingHeader ? 8 : 10),
          child: Text(text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: head
                  ? (mappingHeader
                      ? twText(12, weight: FontWeight.w600, color: dark ? Tw.primary400 : Tw.primary700)
                      : twText(14, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray700))
                  : twText(14, color: dark ? Tw.gray300 : Tw.gray700)),
        );
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          children: [
            TableRow(
              decoration: BoxDecoration(
                color: mappingHeader ? (dark ? tw(Tw.primary900, .2) : Tw.primary50) : (dark ? Tw.gray800 : Tw.gray50),
                border: Border(
                    bottom: BorderSide(
                        color: mappingHeader ? (dark ? const Color(0xFF1E3A8A) : Tw.primary100) : (dark ? Tw.gray700 : Tw.gray200))),
              ),
              children: [for (final h in headers) cell(h, head: true)],
            ),
            for (final (ri, r) in rows.indexed)
              TableRow(
                decoration: ri == rows.length - 1
                    ? null
                    : BoxDecoration(border: Border(bottom: BorderSide(color: dark ? Tw.gray800 : Tw.gray100))),
                children: [for (var c = 0; c < cols; c++) cell(c < r.length && r[c].isNotEmpty ? r[c] : '—')],
              ),
          ],
        ),
      ),
    );
  }
}

class _SmallButton extends StatelessWidget {
  const _SmallButton({
    required this.label,
    required this.onTap,
    required this.bg,
    required this.hoverBg,
    required this.fg,
    this.border,
    this.icon,
    this.busy = false,
    this.bold = false,
  });

  final String label;
  final VoidCallback? onTap;
  final Color? bg;
  final Color hoverBg;
  final Color fg;
  final Color? border;
  final IconData? icon;
  final bool busy;
  final bool bold;

  @override
  Widget build(BuildContext context) => Hoverable(
        onTap: onTap,
        builder: (hover) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: hover && onTap != null ? hoverBg : bg,
            borderRadius: BorderRadius.circular(8),
            border: border == null ? null : Border.all(color: border!),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (busy)
              ...[SpinIcon(size: 16, color: fg), const SizedBox(width: 8)]
            else if (icon != null)
              ...[Icon(icon, size: 16, color: fg), const SizedBox(width: 8)],
            Text(label, style: twText(14, weight: bold ? FontWeight.w600 : FontWeight.w500, color: fg)),
          ]),
        ),
      );
}
