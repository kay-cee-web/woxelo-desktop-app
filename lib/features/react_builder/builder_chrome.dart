import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/navigation/app_links.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../../core/widgets/popover.dart';
import '../projects/widgets/react_project_card.dart' show SpinIcon, Tw, TwButton, twText;
import 'builder_preview.dart';
import 'react_builder_api.dart';
import 'react_site_session.dart';

/// builderLayoutConfig.js.
const chatPanelMinWidth = 370.0;
const chatPanelMaxWidth = 760.0;
const chatPanelDefaultWidth = 420.0;
const chatPanelTransition = Duration(milliseconds: 300);

/// BUILDER_HEADER_HEIGHT (h-14).
const builderHeaderHeight = 56.0;

// ── Panels ───────────────────────────────────────────────────────────────────

/// What every Quick Actions panel gets (the web passes these as props:
/// api, slug, site, busy, onSaved, onNotify, onClose, onSendToChat).
class BuilderPanelContext {
  const BuilderPanelContext({
    required this.api,
    required this.session,
    required this.notify,
    required this.close,
    required this.sendToChat,
    required this.openSection,
    this.editsPending = false,
  });

  final ReactBuilderApi api;
  final ReactSiteSession session;

  /// The builder's error toast (long enough to read a raw backend reply).
  final void Function(String message) notify;
  final VoidCallback close;

  /// Fills the chat box (never sends: sending spends AI tokens).
  final void Function(String text) sendToChat;

  /// Switches the drawer to another section ('publish' opens the publish dialog).
  final void Function(String key) openSection;
  final bool editsPending;

  String get slug => session.slug;
  ReactSite get site => session.site!;
  ReactProduct get product => api.product;
  String get noun => api.product.noun;

  /// The AI is changing the project.
  bool get busy => session.aiBusy;

  /// applySite: takes a request's record (or refreshes), and a save's build_in.
  void onSaved(ReactSite? site, [ReactReply? reply]) => session.applyReply(site, reply);
}

/// One entry of the Quick Actions drawer.
class BuilderSection {
  const BuilderSection({required this.key, required this.label, required this.icon, required this.builder});

  final String key;
  final String label;
  final IconData icon;
  final Widget Function(BuildContext context, BuilderPanelContext panel) builder;
}

/// An entry that does something instead of opening a section (Download ZIP).
class BuilderAction {
  const BuilderAction({required this.key, required this.label, required this.icon, required this.onTap, this.danger = false});

  final String key;
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool danger;
}

// ── Loaders ──────────────────────────────────────────────────────────────────

/// BuilderLoader.jsx: the Woxelo mark, a title, the backend's current progress
/// line (or [subtitle]) and the dots.
class BuilderLoader extends StatelessWidget {
  const BuilderLoader({super.key, required this.title, this.subtitle, this.steps = const [], this.cover = false});

  final String title;
  final String? subtitle;
  final List<String> steps;

  /// Hides whatever is under it completely.
  final bool cover;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final backendSays = steps.isEmpty ? '' : steps.last.trim();
    final shown = backendSays.isNotEmpty ? backendSays : subtitle;
    return ColoredBox(
      color: dark ? AppColors.darkPage : const Color(0xFFF0F2F5),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: const BoxDecoration(color: Color(0xFFDDD6FE), shape: BoxShape.circle),
              child: ClipOval(child: Image.asset('assets/images/favicon.png', width: 48, height: 48, errorBuilder: (_, _, _) => const Icon(LucideIcons.sparkles, size: 32, color: Tw.primary600))),
            ),
            const SizedBox(height: 24),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 448),
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: twText(24, weight: FontWeight.w600, color: dark ? Tw.gray100 : Tw.gray800),
              ),
            ),
            if ((shown ?? '').isNotEmpty) ...[
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 448),
                child: Text(
                  shown!,
                  textAlign: TextAlign.center,
                  style: twText(14, color: dark ? Tw.gray400 : Tw.gray500),
                ),
              ),
            ],
            const SizedBox(height: 20),
            const LoaderDots(),
          ]),
        ),
      ),
    );
  }
}

/// The three pulsing dots.
class LoaderDots extends StatefulWidget {
  const LoaderDots({super.key, this.size = 8});

  final double size;

  @override
  State<LoaderDots> createState() => _LoaderDotsState();
}

class _LoaderDotsState extends State<LoaderDots> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, _) => Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < 3; i++) ...[
        if (i > 0) const SizedBox(width: 8),
        Builder(builder: (context) {
          final t = ((_c.value - i * .167) % 1 + 1) % 1;
          final on = t < .4 ? t / .4 : (t < .8 ? (.8 - t) / .4 : 0.0);
          return Opacity(
            opacity: .2 + .8 * on,
            child: Transform.scale(
              scale: .8 + .2 * on,
              child: Container(
                width: widget.size,
                height: widget.size,
                decoration: BoxDecoration(shape: BoxShape.circle, color: i == 1 ? Tw.primary400 : Tw.primary600),
              ),
            ),
          );
        }),
      ],
    ]),
  );
}

// ── Collapsed chat rail ──────────────────────────────────────────────────────

/// CollapsedChatRail.jsx: the strip that replaces the hidden chat.
class CollapsedChatRail extends StatelessWidget {
  const CollapsedChatRail({super.key, required this.collapsed, required this.onExpand});

  final bool collapsed;
  final VoidCallback onExpand;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return AnimatedContainer(
      duration: chatPanelTransition,
      curve: Curves.easeInOut,
      width: collapsed ? 72 : 0,
      decoration: BoxDecoration(
        color: dark ? AppColors.darkCard : Tw.white,
        border: collapsed ? Border(right: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray200)) : null,
      ),
      child: collapsed
          ? OverflowBox(
              alignment: Alignment.topCenter,
              maxWidth: 72,
              child: Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Hoverable(
                  tooltip: 'Show chat panel'.tr,
                  onTap: onExpand,
                  builder: (h) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: h ? (dark ? Tw.gray800 : Tw.gray100) : null,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(LucideIcons.messageSquare, size: 24, color: h ? const Color(0xFF4F46E5) : (dark ? Tw.gray400 : Tw.gray500)),
                      const SizedBox(height: 12),
                      Text('CHAT'.tr,
                          style: twText(9, weight: FontWeight.w600, color: h ? const Color(0xFF4F46E5) : (dark ? Tw.gray300 : Tw.gray700))
                              .copyWith(letterSpacing: 2.2)),
                    ]),
                  ),
                ),
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}

// ── Header pieces (ReactBuilderHeader.jsx) ──────────────────────────────────

/// HEADER_ROW_CLASS: one height, left group then right group.
class BuilderHeaderRow extends StatelessWidget {
  const BuilderHeaderRow({super.key, required this.left, required this.right});

  final List<Widget> left;
  final List<Widget> right;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      height: builderHeaderHeight,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: dark ? AppColors.darkCard : Tw.white,
        border: Border(bottom: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray200)),
      ),
      child: Row(children: [
        Expanded(
          child: ClipRect(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: _gap(left)),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Row(mainAxisSize: MainAxisSize.min, children: _gap(right)),
      ]),
    );
  }

  static List<Widget> _gap(List<Widget> children) => [
    for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(width: 8), children[i]],
  ];
}

/// HeaderDivider.
class HeaderDivider extends StatelessWidget {
  const HeaderDivider({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 20,
    margin: const EdgeInsets.symmetric(horizontal: 4),
    color: context.isDark ? Tw.gray700 : Tw.gray200,
  );
}

/// HEADER_OUTLINE_BUTTON_CLASS; the label hides below [labelMinWidth].
class HeaderOutlineButton extends StatelessWidget {
  const HeaderOutlineButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.labelMinWidth = 1300,
    this.tooltip,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final double labelMinWidth;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final showLabel = MediaQuery.sizeOf(context).width >= labelMinWidth;
    final fg = dark ? Tw.gray200 : Tw.gray700;
    return Semantics(
      button: true,
      label: label,
      child: TwButton(
        onTap: onTap,
        tooltip: tooltip ?? label,
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        color: dark ? Tw.gray800 : Tw.white,
        hoverColor: dark ? Tw.gray700 : Tw.gray100,
        border: dark ? Tw.gray600 : Tw.gray300,
        shadow: Tw.shadowSm,
        alignment: Alignment.center,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: fg),
          if (showLabel) ...[
            const SizedBox(width: 8),
            Text(label, style: twText(14, weight: FontWeight.w600, color: fg)),
          ],
        ]),
      ),
    );
  }
}

/// HEADER_ICON_BUTTON_CLASS.
class HeaderIconButton extends StatelessWidget {
  const HeaderIconButton({super.key, required this.icon, required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Semantics(
      button: true,
      label: tooltip,
      child: TwButton(
        onTap: onTap,
        tooltip: tooltip,
        width: 36,
        height: 36,
        alignment: Alignment.center,
        hoverColor: dark ? Tw.gray800 : Tw.gray100,
        child: Icon(icon, size: 16, color: dark ? Tw.gray300 : Tw.gray600),
      ),
    );
  }
}

/// HeaderPublishButton: Publish, Publish changes or Published.
class HeaderPublishButton extends StatelessWidget {
  const HeaderPublishButton({
    super.key,
    required this.published,
    required this.hasChanges,
    required this.publishing,
    required this.onTap,
  });

  final bool published;
  final bool hasChanges;
  final bool publishing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = !published ? 'Publish'.tr : (hasChanges ? 'Publish changes'.tr : 'Published'.tr);
    return Semantics(
      button: true,
      label: label,
      child: TwButton(
        onTap: onTap,
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        color: Tw.primary600,
        hoverColor: Tw.primary700,
        shadow: Tw.shadowSm,
        alignment: Alignment.center,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          publishing
              ? const SpinIcon(size: 16, color: Tw.white)
              : const Icon(LucideIcons.cloudUpload, size: 16, color: Tw.white),
          const SizedBox(width: 8),
          Text(label, style: twText(14, weight: FontWeight.w600, color: Tw.white)),
        ]),
      ),
    );
  }
}

/// HEADER_SELECT_CLASS: the page or screen picker.
class HeaderSelect extends StatelessWidget {
  const HeaderSelect({super.key, required this.value, required this.options, required this.onChanged, required this.label});

  final String value;

  /// (value, label).
  final List<(String, String)> options;
  final ValueChanged<String> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final current = options.where((o) => o.$1 == value).firstOrNull?.$2 ?? value;
    return Popover(
      anchor: (context, toggle, open) => _Tap(onTap: toggle, child: Container(
        height: 36,
        constraints: const BoxConstraints(maxWidth: 160),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: dark ? Tw.gray800 : Tw.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: dark ? Tw.gray600 : Tw.gray200),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(
            child: Text(current,
                overflow: TextOverflow.ellipsis,
                style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray200 : Tw.gray700)),
          ),
          const SizedBox(width: 4),
          Icon(LucideIcons.chevronDown, size: 14, color: dark ? Tw.gray400 : Tw.gray500),
        ]),
      )),
      panel: (context, close) => _Menu(
        children: [
          for (final (v, l) in options)
            _MenuItem(
              label: l,
              chosen: v == value,
              onTap: () {
                close();
                onChanged(v);
              },
            ),
        ],
      ),
    );
  }
}

class _Tap extends StatelessWidget {
  const _Tap({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: child),
  );
}

class _Menu extends StatelessWidget {
  const _Menu({required this.children, this.heading});

  final List<Widget> children;
  final String? heading;
  static const width = 224.0;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      width: width,
      constraints: const BoxConstraints(maxHeight: 360),
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: dark ? AppColors.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
        boxShadow: Tw.shadowXl,
      ),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          if (heading != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
              child: Text(heading!.toUpperCase(),
                  style: twText(10, weight: FontWeight.w600, color: dark ? Tw.gray500 : Tw.gray400).copyWith(letterSpacing: 1)),
            ),
          ...children,
        ]),
      ),
    );
  }
}

class _MenuItem extends StatelessWidget {
  const _MenuItem({required this.label, required this.chosen, required this.onTap, this.icon, this.description});

  final String label;
  final bool chosen;
  final VoidCallback onTap;
  final IconData? icon;
  final String? description;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: onTap,
      builder: (h) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        color: chosen
            ? (dark ? const Color(0x337C3AED) : Tw.primary50)
            : (h ? (dark ? Tw.gray800 : Tw.gray50) : null),
        child: Row(children: [
          if (icon != null) ...[
            Icon(icon, size: 16, color: chosen ? Tw.primary600 : (dark ? Tw.gray300 : Tw.gray700)),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Text(label,
                overflow: TextOverflow.ellipsis,
                style: twText(14,
                    weight: chosen ? FontWeight.w500 : FontWeight.w400,
                    color: chosen ? (dark ? Tw.primary300 : Tw.primary700) : (dark ? Tw.gray300 : Tw.gray700))),
          ),
          if (description != null) ...[
            const SizedBox(width: 8),
            Text(description!, style: twText(11, color: dark ? Tw.gray500 : Tw.gray400)),
          ],
          if (chosen) ...[
            const SizedBox(width: 6),
            Icon(LucideIcons.check, size: 14, color: dark ? Tw.primary300 : Tw.primary700),
          ],
        ]),
      ),
    );
  }
}

/// A size the preview can take (viewport preset or phone).
class PreviewSize {
  const PreviewSize(this.id, this.label, this.icon, [this.description]);

  final String id;
  final String label;
  final IconData icon;
  final String? description;
}

final webPreviewSizes = [for (final p in viewportPresets) PreviewSize(p.id, p.label, p.icon, p.description)];
final phonePreviewSizes = [for (final d in phoneDevices) PreviewSize(d.id, d.label, LucideIcons.smartphone)];

/// BuilderViewSwitch.jsx: Preview (with its size), Edit and Code in one group.
///
/// Edit is click-to-edit on the preview (see visual_edit_view.dart).
class BuilderViewSwitch extends StatelessWidget {
  const BuilderViewSwitch({
    super.key,
    required this.view,
    required this.onView,
    required this.sizes,
    required this.size,
    required this.onSize,
    this.onEdit,
    this.editing = false,
  });

  /// 'preview' or 'code'.
  final String view;
  final ValueChanged<String> onView;
  final List<PreviewSize> sizes;
  final String size;
  final ValueChanged<String> onSize;

  /// Null while there is nothing to edit, or the AI would overwrite it.
  final VoidCallback? onEdit;
  final bool editing;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final showLabels = MediaQuery.sizeOf(context).width >= 1200;
    final active = sizes.where((s) => s.id == size).firstOrNull ?? sizes.first;
    final previewActive = view == 'preview' && !editing;

    Widget segment({
      required bool on,
      required IconData icon,
      String? label,
      required String tooltip,
      required VoidCallback? onTap,
      EdgeInsets padding = const EdgeInsets.symmetric(horizontal: 10),
      BorderRadius radius = const BorderRadius.all(Radius.circular(6)),
      Widget? trailing,
    }) {
      final fg = on ? Tw.white : (dark ? Tw.gray300 : Tw.gray600);
      return Semantics(
        button: true,
        selected: on,
        label: tooltip,
        child: Opacity(
          opacity: onTap == null ? .5 : 1,
          child: Hoverable(
            tooltip: tooltip,
            onTap: onTap,
            builder: (h) => Container(
              height: 32,
              padding: padding,
              decoration: BoxDecoration(
                color: on ? (h ? Tw.primary700 : Tw.primary600) : (h && onTap != null ? (dark ? Tw.gray800 : Tw.gray100) : null),
                borderRadius: radius,
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 16, color: fg),
                if (label != null && showLabels) ...[
                  const SizedBox(width: 6),
                  Text(label, style: twText(14, weight: FontWeight.w500, color: fg)),
                ],
                ?trailing,
              ]),
            ),
          ),
        ),
      );
    }

    return Container(
      height: 36,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: dark ? Tw.gray900 : Tw.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        segment(
          on: previewActive,
          icon: LucideIcons.eye,
          label: 'Preview'.tr,
          tooltip: 'Preview'.tr,
          onTap: () => onView('preview'),
          radius: const BorderRadius.horizontal(left: Radius.circular(6)),
          padding: const EdgeInsets.only(left: 10, right: 8),
        ),
        Popover(
          anchor: (context, toggle, open) => _Tap(onTap: toggle, child: IgnorePointer(
            child: segment(
              on: previewActive,
              icon: active.icon,
              tooltip: 'Preview size: {size}'.trf({'size': active.label.tr}),
              onTap: () {},
              radius: const BorderRadius.horizontal(right: Radius.circular(6)),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              trailing: Padding(
                padding: const EdgeInsets.only(left: 2),
                child: AnimatedRotation(
                  turns: open ? .5 : 0,
                  duration: const Duration(milliseconds: 150),
                  child: Icon(LucideIcons.chevronDown, size: 14, color: previewActive ? Tw.white : (dark ? Tw.gray300 : Tw.gray600)),
                ),
              ),
            ),
          )),
          panel: (context, close) => _Menu(
            heading: 'Screen size'.tr,
            children: [
              for (final s in sizes)
                _MenuItem(
                  label: s.label.tr,
                  icon: s.icon,
                  description: s.description?.tr,
                  chosen: s.id == active.id,
                  onTap: () {
                    close();
                    onSize(s.id);
                    onView('preview');
                  },
                ),
            ],
          ),
        ),
        const SizedBox(width: 2),
        segment(
          on: editing,
          icon: LucideIcons.pencilLine,
          label: 'Edit'.tr,
          tooltip: editing ? 'Stop editing'.tr : 'Click anything on the page to change it'.tr,
          onTap: onEdit,
        ),
        const SizedBox(width: 2),
        segment(
          on: view == 'code',
          icon: LucideIcons.code,
          label: 'Code'.tr,
          tooltip: 'Code'.tr,
          onTap: () => onView(view == 'code' ? 'preview' : 'code'),
        ),
      ]),
    );
  }
}

// ── Quick Actions drawer (ReactSettingsDrawer.jsx) ───────────────────────────

/// The panel from the right with sections on its left. Esc, the ✕ or the
/// backdrop close it.
class QuickActionsDrawer extends StatefulWidget {
  const QuickActionsDrawer({
    super.key,
    required this.sections,
    required this.active,
    required this.onSelect,
    required this.onClose,
    required this.panel,
    this.actions = const [],
    this.destructive,
    this.projectId,
  });

  final List<BuilderSection> sections;

  /// The open section; anything else hides the drawer.
  final String? active;
  final ValueChanged<String> onSelect;
  final VoidCallback onClose;
  final BuilderPanelContext panel;
  final List<BuilderAction> actions;
  final BuilderAction? destructive;
  final Object? projectId;

  @override
  State<QuickActionsDrawer> createState() => _QuickActionsDrawerState();
}

class _QuickActionsDrawerState extends State<QuickActionsDrawer> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.sections.where((s) => s.key == widget.active).firstOrNull;
    final open = current != null;
    final dark = context.isDark;
    final width = MediaQuery.sizeOf(context).width;
    final drawerWidth = width < 768 ? width : (width * .7).clamp(0.0, 860.0);
    final border = dark ? Tw.gray800 : Tw.gray200;
    if (open) WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());

    return IgnorePointer(
      ignoring: !open,
      child: Stack(children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: widget.onClose,
            child: AnimatedOpacity(
              opacity: open ? 1 : 0,
              duration: chatPanelTransition,
              child: const ColoredBox(color: Color(0x66000000)),
            ),
          ),
        ),
        AnimatedPositioned(
          duration: chatPanelTransition,
          curve: Curves.easeOut,
          top: 0,
          bottom: 0,
          right: open ? 0 : -drawerWidth - 40,
          width: drawerWidth,
          child: !open
              ? const SizedBox.shrink()
              : Focus(
                  focusNode: _focus,
                  onKeyEvent: (_, event) {
                    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) {
                      widget.onClose();
                      return KeyEventResult.handled;
                    }
                    return KeyEventResult.ignored;
                  },
                  child: Semantics(
                    label: 'Quick Actions'.tr,
                    scopesRoute: true,
                    explicitChildNodes: true,
                    child: Material(
                      color: dark ? const Color(0xFF030712) : Tw.white,
                      elevation: 24,
                      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Container(
                          width: 224,
                          decoration: BoxDecoration(border: Border(right: BorderSide(color: border))),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Container(
                              height: 56,
                              padding: const EdgeInsets.symmetric(horizontal: 20),
                              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: border))),
                              child: Row(children: [
                                Container(
                                  width: 20,
                                  height: 20,
                                  decoration: BoxDecoration(color: const Color(0xFF2563EB), borderRadius: BorderRadius.circular(4)),
                                  child: const Icon(LucideIcons.settings, size: 12, color: Tw.white),
                                ),
                                const SizedBox(width: 8),
                                Text('Settings'.tr, style: twText(14, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
                              ]),
                            ),
                            Expanded(
                              child: ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
                                for (final s in widget.sections)
                                  _NavRow(
                                    icon: s.icon,
                                    label: s.label.tr,
                                    active: s.key == widget.active,
                                    onTap: () => widget.onSelect(s.key),
                                  ),
                                for (final a in widget.actions) _NavRow(icon: a.icon, label: a.label, onTap: a.onTap),
                                if (widget.destructive != null)
                                  _NavRow(
                                    icon: widget.destructive!.icon,
                                    label: widget.destructive!.label,
                                    onTap: widget.destructive!.onTap,
                                    danger: true,
                                    topBorder: true,
                                  ),
                                _NavRow(
                                  icon: LucideIcons.lifeBuoy,
                                  label: 'Community and Support'.tr,
                                  topBorder: true,
                                  onTap: () => AppLinks.open(
                                    context,
                                    widget.projectId == null
                                        ? '/community-and-support'
                                        : '/community-and-support?project=${Uri.encodeComponent('${widget.projectId}')}',
                                  ),
                                ),
                              ]),
                            ),
                          ]),
                        ),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Container(
                              height: 56,
                              padding: const EdgeInsets.symmetric(horizontal: 24),
                              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: border))),
                              child: Row(children: [
                                Expanded(
                                  child: Text(current.label.tr,
                                      overflow: TextOverflow.ellipsis,
                                      style: twText(18, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
                                ),
                                Hoverable(
                                  tooltip: 'Close'.tr,
                                  onTap: widget.onClose,
                                  builder: (h) => Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: h ? (dark ? Tw.gray800 : Tw.gray100) : null,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Icon(LucideIcons.x, size: 20, color: h ? (dark ? Tw.gray200 : Tw.gray700) : Tw.gray500),
                                  ),
                                ),
                              ]),
                            ),
                            Expanded(
                              child: KeyedSubtree(
                                key: ValueKey(current.key),
                                child: current.builder(context, widget.panel),
                              ),
                            ),
                          ]),
                        ),
                      ]),
                    ),
                  ),
                ),
        ),
      ]),
    );
  }
}

class _NavRow extends StatelessWidget {
  const _NavRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.danger = false,
    this.topBorder = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final bool danger;
  final bool topBorder;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    const blue = Color(0xFF2563EB);
    return Container(
      margin: topBorder ? const EdgeInsets.only(top: 8) : null,
      padding: topBorder ? const EdgeInsets.only(top: 4) : null,
      decoration: topBorder
          ? BoxDecoration(border: Border(top: BorderSide(color: dark ? Tw.gray800 : Tw.gray200)))
          : null,
      child: Hoverable(
        onTap: onTap,
        builder: (h) {
          final fg = danger
              ? (dark ? const Color(0xFFF87171) : const Color(0xFFDC2626))
              : active
              ? (dark ? const Color(0xFF60A5FA) : blue)
              : (h ? (dark ? Tw.gray200 : Tw.gray900) : (dark ? Tw.gray400 : Tw.gray600));
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            decoration: BoxDecoration(
              color: active
                  ? (dark ? const Color(0x331E3A8A) : const Color(0xFFEFF6FF))
                  : (h ? (danger ? (dark ? const Color(0x337F1D1D) : const Color(0xFFFEF2F2)) : (dark ? const Color(0x801F2937) : Tw.gray50)) : null),
              border: Border(left: BorderSide(width: 2, color: active ? (dark ? const Color(0xFF60A5FA) : const Color(0xFF3B82F6)) : const Color(0x00000000))),
            ),
            child: Row(children: [
              Icon(icon, size: 16, color: fg),
              const SizedBox(width: 10),
              Expanded(
                child: Text(label, style: twText(14, weight: active ? FontWeight.w600 : FontWeight.w400, color: fg)),
              ),
            ]),
          );
        },
      ),
    );
  }
}

/// The scrolling body every panel puts its content in (`flex-1 overflow-y-auto p-6`).
class PanelBody extends StatelessWidget {
  const PanelBody({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(padding: const EdgeInsets.all(24), child: child);
}

/// A section not built yet: says so and offers the web builder.
class PanelOnWeb extends StatelessWidget {
  const PanelOnWeb({super.key, required this.panel, required this.what});

  final BuilderPanelContext panel;
  final String what;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return PanelBody(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('{what} opens in the web builder for now.'.trf({'what': what}), style: twText(14, color: dark ? Tw.gray300 : Tw.gray600)),
        const SizedBox(height: 12),
        TwButton(
          onTap: () => unawaited(AppLinks.openWeb('${panel.product.builderPath}/${Uri.encodeComponent(panel.slug)}')),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          border: dark ? Tw.gray600 : Tw.gray300,
          hoverColor: dark ? Tw.gray800 : Tw.gray100,
          child: Text('Open in browser'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.gray200 : Tw.gray700)),
        ),
      ]),
    );
  }
}
