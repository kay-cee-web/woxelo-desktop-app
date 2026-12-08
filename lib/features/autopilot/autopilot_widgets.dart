import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../../core/widgets/tw_breakpoints.dart';
import '../../core/widgets/ui_kit.dart';
import '../content/widgets/content_collection.dart' show Pulse;
import '../projects/widgets/react_project_card.dart' show SpinIcon, Tw, twText;
import 'autopilot_api.dart';
import 'instructions_catalog.dart';

// ── AgentAvatar (_shared.jsx) ────────────────────────────────────────────────

enum AgentAvatarSize { sm, md, lg }

class AgentAvatar extends StatelessWidget {
  const AgentAvatar({
    super.key,
    required this.initials,
    required this.color,
    this.size = AgentAvatarSize.md,
    this.title,
  });

  factory AgentAvatar.of(Autopilot a, {AgentAvatarSize size = AgentAvatarSize.md, String? title}) =>
      AgentAvatar(initials: a.initials, color: a.color, size: size, title: title);

  final String initials;
  final Color color;
  final AgentAvatarSize size;

  /// Hover text: the chat thread shows the avatar alone, so hovering says who.
  final String? title;

  @override
  Widget build(BuildContext context) {
    final (d, font) = switch (size) {
      AgentAvatarSize.sm => (28.0, 10.0),
      AgentAvatarSize.md => (36.0, 12.0),
      AgentAvatarSize.lg => (44.0, 14.0),
    };
    final avatar = Container(
      width: d,
      height: d,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
      child: Text(
        initials,
        style: twText(font, weight: FontWeight.w700, color: Tw.white, lineHeight: font * 1.2),
      ),
    );
    return title == null ? avatar : Tooltip(message: title!, child: avatar);
  }
}

// ── AutopilotCard.jsx ────────────────────────────────────────────────────────

class AutopilotCard extends StatelessWidget {
  const AutopilotCard({
    super.key,
    required this.agent,
    required this.onOpen,
    this.onDelete,
    this.deleting = false,
    this.busy = false,
  });

  final Autopilot agent;
  final VoidCallback onOpen;
  final VoidCallback? onDelete;
  final bool deleting;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final locked = busy || deleting;
    final meta = [agent.lastActive, 'Autopilot'.tr].where((s) => s.isNotEmpty).join(' · ').toUpperCase();
    final accent = dark ? Tw.primary400 : Tw.primary600;

    return Hoverable(
      onTap: locked ? null : onOpen,
      builder: (hover) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            transform: Matrix4.translationValues(0, hover ? -3 : 0, 0),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: dark ? Tw.gray800 : Tw.white,
              border: Border.all(
                color: hover ? (dark ? Tw.primary400 : Tw.primary500) : (dark ? Tw.gray700 : Tw.gray200),
              ),
            ),
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: const Alignment(-.5, -1),
                        end: const Alignment(.5, 1),
                        colors: [agent.color, agent.color.withValues(alpha: .8)],
                      ),
                    ),
                  ),
                  Center(
                    child: Text(
                      agent.initials,
                      style: twText(48, weight: FontWeight.w500, color: Tw.white.withValues(alpha: .9), lineHeight: 48),
                    ),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x00000000), Color(0x00000000), Color(0x80000000)],
                      ),
                    ),
                  ),
                  if (onDelete != null)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Hoverable(
                        tooltip: 'Delete autopilot'.tr,
                        onTap: locked ? null : onDelete,
                        builder: (h) => Opacity(
                          opacity: locked ? .6 : 1,
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: h && !locked ? Tw.red600 : Colors.black.withValues(alpha: .25),
                            ),
                            child: deleting
                                ? const SpinIcon(size: 14, color: Tw.white)
                                : Icon(LucideIcons.trash2, size: 14, color: Tw.white.withValues(alpha: .9)),
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 16,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          agent.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: twText(19, weight: FontWeight.w500, color: Tw.white, lineHeight: 26),
                        ),
                        if (agent.lastMsg.isNotEmpty)
                          Text(
                            agent.lastMsg,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: twText(11, color: Tw.white.withValues(alpha: .8)).copyWith(letterSpacing: .22),
                          ),
                      ],
                    ),
                  ),
                  if (busy)
                    Container(
                      color: Colors.black.withValues(alpha: .6),
                      alignment: Alignment.center,
                      child: const SpinIcon(size: 32, color: Tw.white),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 12, 2, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        agent.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: twText(15, weight: FontWeight.w500, color: dark ? Tw.white : Tw.gray900),
                      ),
                      Text(
                        meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: twText(10.5, color: dark ? Tw.gray400 : Tw.gray500).copyWith(letterSpacing: 1.05),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Opacity(
                  opacity: locked ? .5 : 1,
                  child: Hoverable(
                    onTap: locked ? null : onOpen,
                    builder: (h) {
                      final filled = h && !locked;
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: filled ? Tw.primary600 : null,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: accent),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            busy
                                ? SpinIcon(size: 12, color: filled ? Tw.white : accent)
                                : Icon(LucideIcons.messageCircleCode, size: 12, color: filled ? Tw.white : accent),
                            const SizedBox(width: 6),
                            Text(
                              busy ? 'OPENING'.tr : 'CHAT'.tr,
                              style: twText(
                                11,
                                weight: FontWeight.w600,
                                color: filled ? Tw.white : accent,
                              ).copyWith(letterSpacing: .55),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// AutopilotCardSkeleton.jsx.
class AutopilotCardSkeleton extends StatelessWidget {
  const AutopilotCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final strong = dark ? Tw.gray700 : Tw.gray200;
    final soft = dark ? Tw.gray700.withValues(alpha: .6) : Tw.gray100;
    Widget bar(double f, double h, Color c, [double r = 4]) => FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: f,
      child: Container(
        height: h,
        decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(r)),
      ),
    );
    return Pulse(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: dark ? Tw.gray800 : Tw.white,
              border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
            ),
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: ColoredBox(color: strong),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [bar(2 / 3, 14, strong), const SizedBox(height: 8), bar(5 / 6, 10, soft)],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 86,
                height: 28,
                decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(999)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── ui/CategoryChips.jsx ─────────────────────────────────────────────────────

class CategoryChips extends StatelessWidget {
  const CategoryChips({
    super.key,
    required this.categories,
    required this.active,
    required this.onChange,
    this.disabled = false,
  });

  /// (id, label).
  final List<(String, String)> categories;
  final String active;
  final ValueChanged<String> onChange;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (i, (id, label)) in categories.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Opacity(
              opacity: disabled ? .5 : 1,
              child: Hoverable(
                onTap: disabled ? null : () => onChange(id),
                builder: (hover) {
                  final on = id == active;
                  final h = hover && !disabled;
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: on
                          ? (dark ? Tw.white : Tw.black)
                          : (dark ? (h ? Tw.gray800 : Tw.gray900) : (h ? Tw.gray50 : Tw.white)),
                      borderRadius: BorderRadius.circular(999),
                      border: on ? null : Border.all(color: dark ? Tw.gray800 : Tw.gray200),
                    ),
                    child: Text(
                      label,
                      style: twText(
                        12,
                        weight: FontWeight.w500,
                        color: on
                            ? (dark ? Tw.black : Tw.white)
                            : (dark ? (h ? Tw.gray200 : Tw.gray400) : (h ? Tw.gray900 : Tw.gray600)),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ── InstructionCard.jsx ──────────────────────────────────────────────────────

/// TAG_TONES: (light bg, light fg, dark bg, dark fg), picked by the tag's
/// character sum.
const _tagTones = [
  (Color(0xFFEFF6FF), Color(0xFF1D4ED8), Color(0x66172554), Color(0xFF93C5FD)),
  (Color(0xFFF5F3FF), Color(0xFF6D28D9), Color(0x662E1065), Color(0xFFC4B5FD)),
  (Color(0xFFECFDF5), Color(0xFF047857), Color(0x66022C22), Color(0xFF6EE7B7)),
  (Color(0xFFFFFBEB), Color(0xFFB45309), Color(0x66451A03), Color(0xFFFCD34D)),
  (Color(0xFFFFF1F2), Color(0xFFBE123C), Color(0x664C0519), Color(0xFFFDA4AF)),
  (Color(0xFFF1F5F9), Color(0xFF334155), Color(0x991E293B), Color(0xFFCBD5E1)),
];

(Color, Color) tagTone(String tag, bool dark) {
  final t = _tagTones[tag.codeUnits.fold<int>(0, (s, c) => s + c) % _tagTones.length];
  return dark ? (t.$3, t.$4) : (t.$1, t.$2);
}

class InstructionCard extends StatefulWidget {
  const InstructionCard({
    super.key,
    required this.instruction,
    required this.onSelect,
    this.busy = false,
    this.disabled = false,
  });

  final Instruction instruction;
  final VoidCallback onSelect;
  final bool busy;
  final bool disabled;

  @override
  State<InstructionCard> createState() => _InstructionCardState();
}

class _InstructionCardState extends State<InstructionCard> {
  bool _copied = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.instruction.prompt.tr));
    if (!mounted) return;
    setState(() => _copied = true);
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final i = widget.instruction;
    final category = categoryById(i.category);
    final apps = [for (final id in i.apps) ?instructionApps[id]];
    final locked = widget.busy || widget.disabled;
    final border = dark ? AppColors.darkBorder : Tw.gray200;

    return Hoverable(
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: dark ? AppColors.darkCard : Tw.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: border),
          boxShadow: hover ? Tw.shadowSm : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (category != null) ...[
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: dark ? Tw.primary900.withValues(alpha: .3) : Tw.primary50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(category.icon, size: 16, color: dark ? Tw.primary400 : Tw.primary600),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        i.title.tr,
                        style: twText(
                          14,
                          weight: FontWeight.w600,
                          color: dark ? AppColors.darkBold : Tw.gray900,
                          lineHeight: 17.5,
                        ),
                      ),
                      if (category != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(category.label.tr, style: twText(12, color: dark ? AppColors.darkText : Tw.gray500)),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: dark ? AppColors.darkPage : Tw.gray100,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.sparkles, size: 12, color: dark ? Tw.gray400 : Tw.gray600),
                      const SizedBox(width: 4),
                      Text(
                        'Built-in'.tr,
                        style: twText(11, weight: FontWeight.w500, color: dark ? Tw.gray400 : Tw.gray600),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            // The short line when there is one: builder briefs run to twenty lines.
            Text(
              (i.summary ?? i.prompt).tr,
              style: twText(12, color: dark ? AppColors.darkText : Tw.gray600, lineHeight: 19.5),
            ),
            if (i.tags.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final tag in i.tags)
                    Builder(
                      builder: (context) {
                        final (bg, fg) = tagTone(tag, dark);
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
                          child: Text(
                            // A builder row's second tag is its title, lowercased.
                            tag == i.title.toLowerCase() ? i.title.tr.toLowerCase() : tag.tr,
                            style: twText(11, weight: FontWeight.w500, color: fg, lineHeight: 16),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ],
            const Spacer(),
            if (apps.isNotEmpty) ...[
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: apps.length > 1 ? MainAxisAlignment.spaceBetween : MainAxisAlignment.end,
                children: [
                  for (final app in apps)
                    Flexible(
                      child: Text(
                        app.label.tr,
                        overflow: TextOverflow.ellipsis,
                        style: twText(11, color: dark ? AppColors.darkText : Tw.gray500),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Opacity(
                    opacity: locked ? .6 : 1,
                    child: Hoverable(
                      onTap: locked ? null : widget.onSelect,
                      builder: (h) => Container(
                        height: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: h && !locked ? Tw.primary700 : Tw.primary600,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            widget.busy
                                ? const SpinIcon(size: 16, color: Tw.white)
                                : const Icon(LucideIcons.circleCheck, size: 16, color: Tw.white),
                            const SizedBox(width: 8),
                            Text(
                              widget.busy ? 'Creating…'.tr : 'Use Template'.tr,
                              style: twText(14, weight: FontWeight.w600, color: Tw.white),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Opacity(
                  opacity: locked ? .5 : 1,
                  child: Hoverable(
                    tooltip: _copied ? 'Copied'.tr : 'Copy this instruction'.tr,
                    onTap: locked ? null : _copy,
                    builder: (h) => Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: h && !locked ? (dark ? AppColors.darkPage : Tw.gray50) : null,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: h && !locked ? Tw.gray300 : border),
                      ),
                      child: _copied
                          ? const Icon(LucideIcons.check, size: 16, color: Color(0xFF16A34A))
                          : Icon(LucideIcons.copy, size: 16, color: h ? (dark ? Tw.gray300 : Tw.gray600) : Tw.gray400),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ── InstructionsSection.jsx ──────────────────────────────────────────────────

class InstructionsSection extends StatefulWidget {
  const InstructionsSection({super.key, required this.onSelect, this.busyId});

  final ValueChanged<Instruction> onSelect;

  /// The card mid-create; every other card is locked meanwhile.
  final String? busyId;

  @override
  State<InstructionsSection> createState() => _InstructionsSectionState();
}

class _InstructionsSectionState extends State<InstructionsSection> {
  String _category = allCategories;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final list = filterInstructions(_category, _query);
    final filtered = _category != allCategories || _query.trim().isNotEmpty;
    final lg = MediaQuery.sizeOf(context).width >= 1024;
    final search = SearchField(
      value: _query,
      placeholder: 'Search templates...'.tr,
      onChanged: (v) => setState(() => _query = v),
    );
    final chips = CategoryChips(
      categories: [(allCategories, 'All'.tr), for (final c in activeCategories) (c.id, c.label.tr)],
      active: _category,
      onChange: (id) => setState(() => _category = id),
      disabled: widget.busyId != null,
    );
    final cols = twColumns(context, base: 1, sm: 2, lg: 3);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (lg)
          Row(
            children: [
              ConstrainedBox(constraints: const BoxConstraints(minWidth: 256, maxWidth: 420), child: search),
              const SizedBox(width: 12),
              Expanded(child: chips),
            ],
          )
        else ...[
          search,
          const SizedBox(height: 12),
          chips,
        ],
        const SizedBox(height: 24),
        if (list.isEmpty)
          EmptyState(
            search: true,
            icon: LucideIcons.searchX,
            title: 'No templates match that'.tr,
            description: 'Try a different word, or browse another category.'.tr,
            secondaryAction: filtered
                ? EmptyAction(
                    label: 'Clear filters'.tr,
                    onTap: () => setState(() {
                      _category = allCategories;
                      _query = '';
                    }),
                  )
                : null,
          )
        else
          Column(
            children: [
              for (var r = 0; r < list.length; r += cols) ...[
                if (r > 0) const SizedBox(height: 20),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var c = 0; c < cols; c++) ...[
                        if (c > 0) const SizedBox(width: 20),
                        Expanded(
                          child: r + c < list.length
                              ? InstructionCard(
                                  key: ValueKey(list[r + c].id),
                                  instruction: list[r + c],
                                  onSelect: () => widget.onSelect(list[r + c]),
                                  busy: widget.busyId == list[r + c].id,
                                  disabled: widget.busyId != null && widget.busyId != list[r + c].id,
                                )
                              : const SizedBox(),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        const SizedBox(height: 24),
        Text(
          'Using one creates a new autopilot with the instruction ready to edit — nothing is sent until you send it.'.tr,
          textAlign: TextAlign.center,
          style: twText(12, color: dark ? AppColors.darkText : Tw.gray400),
        ),
      ],
    );
  }
}
