import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/form_widgets.dart' show showToast;
import '../../core/widgets/hoverable.dart';
import '../projects/widgets/react_project_card.dart' show Tw, twText;
import 'autopilot_api.dart';
import 'autopilot_store.dart';
import 'settings/settings_section.dart';

/// SidebarAutoPilot.jsx: the sidebar's Autopilot view. Same rail, different
/// body: Back, Home, All Autopilots, and the three most recent autopilots
/// (double-click one to rename it).
///
/// Below Recents, on a conversation, the Settings group: flyout panels for
/// that chat (settings/settings_section.dart). The plan card stays in the rail's
/// footer, where the shell already shows it.
class SidebarAutopilot extends ConsumerStatefulWidget {
  const SidebarAutopilot({super.key, required this.location, required this.onBack});

  final String location;
  final VoidCallback onBack;

  static const recentsLimit = 3;

  @override
  ConsumerState<SidebarAutopilot> createState() => _SidebarAutopilotState();
}

class _SidebarAutopilotState extends ConsumerState<SidebarAutopilot> {
  bool _recentsOpen = true;
  Object? _editingId;
  final _draft = TextEditingController();
  final _draftFocus = FocusNode();
  bool _saving = false;
  bool _cancelled = false;

  @override
  void initState() {
    super.initState();
    _draftFocus.addListener(() {
      // Blur commits, like the web's onBlur.
      if (!_draftFocus.hasFocus && _editingId != null) {
        final agent = ref.read(autopilotsProvider).all.where((a) => a.id == _editingId).firstOrNull;
        if (agent != null) _commit(agent);
      }
    });
  }

  @override
  void dispose() {
    _draft.dispose();
    _draftFocus.dispose();
    super.dispose();
  }

  void _startEditing(Autopilot agent) {
    setState(() {
      _editingId = agent.id;
      _draft.text = agent.name;
      _cancelled = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _draftFocus.requestFocus();
      _draft.selection = TextSelection(baseOffset: 0, extentOffset: _draft.text.length);
    });
  }

  void _stopEditing() => setState(() {
    _editingId = null;
    _saving = false;
  });

  Future<void> _commit(Autopilot agent) async {
    if (_cancelled || _saving) return;
    final name = _draft.text.trim();
    if (name.isEmpty || name == agent.name) {
      _stopEditing();
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(autopilotsProvider.notifier).rename(agent.id, name);
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    } finally {
      if (mounted) _stopEditing();
    }
  }

  /// The row's double-click recogniser holds a single click until it is sure
  /// it is not a double, so a rename never opens the chat first (the web's
  /// 250 ms grace timer).
  void _rowClick(Autopilot agent) => context.go('/auto-pilot/${agent.slug}');

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final agents = ref.watch(autopilotsProvider).agents;
    final recents = agents.take(SidebarAutopilot.recentsLimit).toList();
    final loc = widget.location;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: dark ? AppColors.darkBorder : AppColors.lightBorder)),
          ),
          child: Row(
            children: [
              Transform.translate(
                offset: const Offset(-6, 0),
                child: Hoverable(
                  tooltip: 'Back to menu'.tr,
                  onTap: widget.onBack,
                  builder: (h) => Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: h ? (dark ? Tw.gray800 : Tw.gray100) : null,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      LucideIcons.arrowLeft,
                      size: 20,
                      color: h ? (dark ? Tw.white : Tw.gray900) : (dark ? Tw.gray400 : Tw.gray600),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 2),
              Text(
                'Autopilot'.tr,
                style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _NavRow(
                icon: LucideIcons.house,
                label: 'Home'.tr,
                active: loc == '/auto-pilot',
                onTap: () => context.go('/auto-pilot'),
              ),
              const SizedBox(height: 2),
              _NavRow(
                icon: LucideIcons.users,
                label: 'All Autopilots'.tr,
                active: loc == '/auto-pilot/all',
                onTap: () => context.go('/auto-pilot/all'),
              ),
              if (agents.isNotEmpty) ...[
                const SizedBox(height: 20),
                Hoverable(
                  onTap: () => setState(() => _recentsOpen = !_recentsOpen),
                  builder: (h) {
                    final c = h ? (dark ? Tw.gray300 : Tw.gray600) : (dark ? Tw.gray500 : Tw.gray400);
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'RECENTS'.tr,
                              style: twText(10, weight: FontWeight.w600, color: c).copyWith(letterSpacing: 1),
                            ),
                          ),
                          AnimatedRotation(
                            turns: _recentsOpen ? .25 : 0,
                            duration: const Duration(milliseconds: 200),
                            child: Icon(LucideIcons.chevronRight, size: 12, color: c),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                if (_recentsOpen) ...[
                  for (final agent in recents)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: _editingId == agent.id ? _editRow(agent, dark) : _agentRow(agent, loc),
                    ),
                  if (agents.length > SidebarAutopilot.recentsLimit)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Hoverable(
                        onTap: () => context.go('/auto-pilot/all'),
                        builder: (h) => Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          child: Text(
                            'View all {count}'.trf({'count': agents.length}),
                            style: twText(
                              12,
                              weight: FontWeight.w500,
                              color: dark ? Tw.primary400 : Tw.primary600,
                              decoration: h ? TextDecoration.underline : null,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ],
              // Settings: only on a conversation; its panels act on that chat.
              if (openChatSlug(loc) != null) ...[
                const SizedBox(height: 20),
                SidebarSettingsSection(location: loc),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _monogram(Autopilot a) => Container(
    width: 20,
    height: 20,
    alignment: Alignment.center,
    decoration: BoxDecoration(shape: BoxShape.circle, color: a.color),
    child: Text(
      a.initials.isNotEmpty ? a.initials[0] : (a.name.isNotEmpty ? a.name[0] : '?'),
      style: twText(9, weight: FontWeight.w700, color: Tw.white, lineHeight: 11),
    ),
  );

  Widget _agentRow(Autopilot a, String loc) => GestureDetector(
    onDoubleTap: () => _startEditing(a),
    child: _NavRow(
      leading: _monogram(a),
      label: a.name,
      tooltip: 'Double-click to rename'.tr,
      active: loc == '/auto-pilot/${a.slug}',
      onTap: () => _rowClick(a),
    ),
  );

  Widget _editRow(Autopilot a, bool dark) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    child: Row(
      children: [
        _monogram(a),
        const SizedBox(width: 10),
        Expanded(
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.escape): () {
                _cancelled = true;
                _stopEditing();
              },
            },
            child: TextField(
              controller: _draft,
              focusNode: _draftFocus,
              enabled: !_saving,
              onSubmitted: (_) => _commit(a),
              style: twText(14, color: dark ? Tw.white : Tw.gray900),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: dark ? AppColors.darkPage : Tw.white,
                contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(4),
                  borderSide: BorderSide(color: dark ? Tw.primary700 : AppColors.primary300),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(4),
                  borderSide: const BorderSide(color: Tw.primary500),
                ),
                disabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(4)),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// SidebarNavItem: px-3 py-2 rounded-lg text-sm, primary tint when active.
class _NavRow extends StatelessWidget {
  const _NavRow({
    required this.label,
    required this.active,
    required this.onTap,
    this.icon,
    this.leading,
    this.tooltip,
  });

  final IconData? icon;
  final Widget? leading;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      tooltip: tooltip,
      onTap: onTap,
      builder: (h) {
        final fg = active
            ? (dark ? Tw.white : Tw.primary700)
            : (h ? (dark ? Tw.white : Tw.gray900) : (dark ? Tw.gray400 : Tw.gray600));
        return AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: active
                ? (dark ? Tw.gray800 : Tw.primary50)
                : (h ? (dark ? Tw.gray800.withValues(alpha: .5) : Tw.gray50) : null),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              leading ?? Icon(icon, size: 16, color: active ? (dark ? Tw.primary400 : Tw.primary600) : Tw.gray400),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: twText(14, weight: active ? FontWeight.w600 : FontWeight.w400, color: fg),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
