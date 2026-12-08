import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../projects/widgets/react_project_card.dart' show SpinIcon, twText;
import '../react_builder_api.dart';
import 'code_theme.dart';
import 'console_commands.dart';

/// ReactSiteCodeEditor.jsx's PackagesPanel: the project's npm packages. Add
/// with `name`, `name@^5` or `name@2.2.0`, remove the ones the owner added.
/// Core packages are Woxelo's and can't change. What the backend says about a
/// change is shown as it said it.
class CodePackagesPanel extends StatefulWidget {
  const CodePackagesPanel({
    super.key,
    required this.api,
    required this.slug,
    required this.version,
    required this.busy,
    required this.onChange,
    required this.onNotify,
  });

  final ReactBuilderApi api;
  final String slug;

  /// The record's updated_at: the list is read again when it changes.
  final String version;
  final bool busy;

  /// Adds (true) or removes packages; throws [ConsoleHostError] with the backend's words.
  final Future<PackageResult> Function(bool add, List<String> names) onChange;
  final void Function(String message) onNotify;

  @override
  State<CodePackagesPanel> createState() => _CodePackagesPanelState();
}

class _CodePackagesPanelState extends State<CodePackagesPanel> {
  PackageList? _state;
  String _loadError = '';
  final _input = TextEditingController();
  String _working = '';
  PackageResult? _result;
  int _loadSeq = 0;

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
    unawaited(_load());
  }

  @override
  void didUpdateWidget(CodePackagesPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.version != widget.version || oldWidget.slug != widget.slug) unawaited(_load());
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final seq = ++_loadSeq;
    try {
      final next = await widget.api.packages(widget.slug);
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _state = next;
        _loadError = '';
      });
    } catch (error) {
      if (!mounted || seq != _loadSeq) return;
      setState(() => _loadError = reactErrorMessage(error, 'Could not read the packages.'.tr));
    }
  }

  Future<void> _run(bool add, List<String> names, String key) async {
    setState(() {
      _working = key;
      _result = null;
    });
    try {
      final next = await widget.onChange(add, names);
      if (!mounted) return;
      setState(() => _result = next);
      if (add) _input.clear();
      final list = await widget.api.packages(widget.slug);
      if (mounted) setState(() => _state = list);
    } catch (error) {
      widget.onNotify(reactErrorMessage(error, 'Could not change the packages.'.tr));
    } finally {
      if (mounted) setState(() => _working = '');
    }
  }

  void _add() {
    final names = _input.text.split(RegExp(r'[\s,]+')).where((name) => name.isNotEmpty).toList();
    if (names.isNotEmpty) unawaited(_run(true, names, 'add'));
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final c = CodeColors(dark);
    if (_loadError.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Text(_loadError, style: twText(12, color: c.danger)),
      );
    }
    final state = _state;
    if (state == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Align(alignment: Alignment.centerLeft, child: SpinIcon(size: 16, color: c.faint)),
      );
    }

    final disabled = widget.busy || _working.isNotEmpty;
    final canAdd = !disabled && _input.text.trim().isNotEmpty;
    final label = twText(11, weight: FontWeight.w600, color: dark ? c.faint : c.muted).copyWith(letterSpacing: .8);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Semantics(
              label: 'Packages to add'.tr,
              child: TextField(
                controller: _input,
                autocorrect: false,
                enableSuggestions: false,
                onSubmitted: (_) => canAdd ? _add() : null,
                style: twText(12, color: c.text),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'dayjs, react-icons@^5',
                  hintStyle: twText(12, color: c.faint),
                  filled: true,
                  fillColor: c.input,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide(color: c.inputBorder)),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: const BorderSide(color: CodeColors.blue)),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide(color: c.inputBorder)),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Opacity(
            opacity: canAdd ? 1 : .5,
            child: Hoverable(
              tooltip: widget.busy ? 'Wait for the current build to finish'.tr : 'Add and rebuild'.tr,
              onTap: canAdd ? _add : null,
              builder: (h) => Container(
                height: 28,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: h && canAdd ? CodeColors.buttonHovered : CodeColors.button,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  _working == 'add'
                      ? const SpinIcon(size: 12, color: Colors.white)
                      : const Icon(LucideIcons.plus, size: 12, color: Colors.white),
                  const SizedBox(width: 4),
                  Text('Add'.tr, style: twText(12, weight: FontWeight.w500, color: Colors.white)),
                ]),
              ),
            ),
          ),
        ]),
        if (_result != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(color: c.chip, borderRadius: BorderRadius.circular(4)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final line in _result!.lines) Text(line, style: codeMonoStyle(11, color: c.text)),
              if ((_result!.message ?? '').isNotEmpty)
                Text(_result!.message!, style: codeMonoStyle(11, color: dark ? const Color(0xFF969696) : const Color(0xFF616161))),
            ]),
          ),
        ],
        const SizedBox(height: 12),
        Text('ADDED ({count} OF {max})'.trf({'count': state.packages.length, 'max': state.max}), style: label),
        const SizedBox(height: 4),
        if (state.packages.isEmpty) Text('None yet.'.tr, style: twText(12, color: c.faint)),
        for (final p in state.packages)
          _PackageRow(
            package: p,
            colors: c,
            working: _working == p.name,
            disabled: disabled,
            tooltip: widget.busy ? 'Wait for the current build to finish'.tr : 'Remove {name} and rebuild'.trf({'name': p.name}),
            onRemove: () => unawaited(_run(false, [p.name], p.name)),
          ),
        const SizedBox(height: 12),
        Text('WOXELO SETUP'.tr, style: label),
        const SizedBox(height: 4),
        for (final p in state.core)
          Tooltip(
            message: 'Always installed; managed by Woxelo'.tr,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(children: [
                Icon(LucideIcons.lock, size: 12, color: c.faint),
                const SizedBox(width: 4),
                Expanded(child: Text(p.name, overflow: TextOverflow.ellipsis, style: twText(13, color: c.faint))),
                Flexible(child: Text(p.version, overflow: TextOverflow.ellipsis, style: twText(11, color: c.faint))),
              ]),
            ),
          ),
      ]),
    );
  }
}

class _PackageRow extends StatelessWidget {
  const _PackageRow({
    required this.package,
    required this.colors,
    required this.working,
    required this.disabled,
    required this.tooltip,
    required this.onRemove,
  });

  final PackageInfo package;
  final CodeColors colors;
  final bool working;
  final bool disabled;
  final String tooltip;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Hoverable(
    builder: (rowHover) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(children: [
        Expanded(
          child: Tooltip(
            message: '${package.name}@${package.version}',
            child: Text(package.name, overflow: TextOverflow.ellipsis, style: twText(13, color: colors.text)),
          ),
        ),
        const SizedBox(width: 4),
        Flexible(child: Text(package.version, overflow: TextOverflow.ellipsis, style: twText(11, color: colors.faint))),
        const SizedBox(width: 4),
        Opacity(
          opacity: disabled ? .3 : (rowHover || working ? 1 : 0),
          child: Hoverable(
            tooltip: tooltip,
            onTap: disabled ? null : onRemove,
            builder: (h) => Semantics(
              button: true,
              label: 'Remove {name}'.trf({'name': package.name}),
              child: Container(
                width: 20,
                height: 20,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: h && !disabled ? colors.buttonHover : null, borderRadius: BorderRadius.circular(4)),
                child: working
                    ? SpinIcon(size: 12, color: colors.text)
                    : Icon(LucideIcons.trash2, size: 12, color: colors.text),
              ),
            ),
          ),
        ),
      ]),
    ),
  );
}
