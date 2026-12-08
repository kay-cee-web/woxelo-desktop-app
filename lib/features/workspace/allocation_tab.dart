import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_exception.dart';
import '../../core/widgets/form_widgets.dart';
import '../../core/widgets/hoverable.dart';
import '../projects/widgets/react_project_card.dart' show Tw, twText;
import 'workspace_api.dart';
import 'workspace_widgets.dart';

/// AllocationTab: pick a resource, see what is left of it, and set the
/// workspace's allocation of it.
class AllocationTab extends ConsumerStatefulWidget {
  const AllocationTab({super.key, required this.workspaceId});

  final String workspaceId;

  @override
  ConsumerState<AllocationTab> createState() => _AllocationTabState();
}

class _AllocationTabState extends ConsumerState<AllocationTab> {
  AllocationField _active = allocationFields.first;
  Map<String, dynamic>? _workspace;
  bool _loading = true;
  String? _error;
  bool _saving = false;

  /// Held as text, so the field can be empty (an empty field is not a 0).
  final _value = TextEditingController();

  @override
  void initState() {
    super.initState();
    _value.addListener(() => setState(() {}));
    _fetch();
  }

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  Future<void> _fetch() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      _workspace = await ref.read(workspaceApiProvider).fetchWorkspace(widget.workspaceId);
      _value.clear();
    } on ApiException {
      _error = 'Could not load allocation data.'.tr;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// `Number(value)`; '' and a lone '.' are "nothing typed yet".
  num? get _amount {
    final text = _value.text;
    if (text.isEmpty) return null;
    final parsed = double.tryParse(text);
    if (parsed == null || !parsed.isFinite) return null;
    return parsed == parsed.truncateToDouble() ? parsed.toInt() : parsed;
  }

  Future<void> _save() async {
    final amount = _amount;
    if (amount == null) return;
    final field = _active;
    setState(() => _saving = true);
    try {
      final message = await ref.read(workspaceApiProvider).updateAllocation(widget.workspaceId, field, amount);
      _workspace = {...?_workspace, field.allocationField: amount};
      // The web's effect on [workspace, active] empties the field again.
      _value.clear();
      if (mounted) showToast(context, message ?? '{resource} allocation updated'.trf({'resource': field.label.tr}));
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _pick(AllocationField field) {
    if (field.key == _active.key) return;
    setState(() => _active = field);
    _value.clear();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return WsLoading('Loading allocation...'.tr);
    if (_error != null) return WsErrorBanner(message: _error!, onRetry: _fetch);

    final t = WsTone(context);
    final current = _active;
    final used = toAllocationNumber(_workspace?[current.usedField]);
    final total = toAllocationNumber(_workspace?[current.allocationField]);
    final remaining = total - used > 0 ? total - used : 0;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final field in allocationFields) _Chip(field: field, active: field.key == current.key, onTap: _pick),
      ]),
      const SizedBox(height: 24),
      Text('Assign {resource} allocation to your workspace.'.trf({'resource': current.label.tr.toLowerCase()}),
          style: twText(14, color: t.muted)),
      const SizedBox(height: 24),
      WsStatCard(
        icon: current.icon,
        label: '{resource} Remaining'.trf({'resource': current.label.tr}),
        value: formatAllocation(remaining, current.unit),
        sub: '{used} used of {total}'
            .trf({'used': formatAllocation(used, current.unit), 'total': formatAllocation(total, current.unit)}),
      ),
      const SizedBox(height: 24),
      WsCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
              current.unit != null
                  ? '{resource} Allocation ({unit})'.trf({'resource': current.label.tr, 'unit': current.unit})
                  : '{resource} Allocation'.trf({'resource': current.label.tr}),
              style: twText(14, weight: FontWeight.w600, color: t.strong)),
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('allocation-value'),
            controller: _value,
            keyboardType: TextInputType.numberWithOptions(decimal: current.unit != null),
            inputFormatters: [_AllocationFormatter(fractional: current.unit != null)],
            style: twText(16, color: t.strong),
            decoration: wsInputDecoration(
              context,
              hint: '0',
              // The unit sits inside the field: 5 GB of storage vs. 5 websites.
              suffix: current.unit == null
                  ? null
                  : Padding(
                      padding: const EdgeInsets.only(right: 16),
                      child: Text(current.unit!, style: twText(14, weight: FontWeight.w500, color: t.faint)),
                    ),
            ),
          ),
          const SizedBox(height: 20),
          WsPrimaryButton(
            label: 'Save Changes'.tr,
            busy: _saving,
            // Nothing to submit until something is typed.
            onTap: _amount == null ? null : _save,
          ),
        ]),
      ),
    ]);
  }
}

class _AllocationFormatter extends TextInputFormatter {
  _AllocationFormatter({required this.fractional});

  final bool fractional;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final cleaned = sanitizeAllocationInput(newValue.text, fractional: fractional);
    if (cleaned == newValue.text) return newValue;
    return TextEditingValue(text: cleaned, selection: TextSelection.collapsed(offset: cleaned.length));
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.field, required this.active, required this.onTap});

  final AllocationField field;
  final bool active;
  final ValueChanged<AllocationField> onTap;

  @override
  Widget build(BuildContext context) {
    final t = WsTone(context);
    final color = active ? (t.dark ? Tw.primary400 : Tw.primary600) : t.strong;
    return Hoverable(
      onTap: () => onTap(field),
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active
              ? (t.dark ? Tw.primary600.withValues(alpha: .2) : Tw.primary50)
              : (hover ? t.hover : null),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
              color: active ? (t.dark ? Tw.primary600.withValues(alpha: .4) : const Color(0xFFB8CCF5)) : t.border),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(field.icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(field.label.tr, style: twText(14, weight: FontWeight.w500, color: color)),
        ]),
      ),
    );
  }
}
