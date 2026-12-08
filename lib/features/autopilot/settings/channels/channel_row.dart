import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/i18n/i18n.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../chat/connectors.dart';
import '../../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, twText;
import '../app_icon.dart';
import '../connections/pressable.dart';

/// Tailwind shades [Tw] does not carry.
const _emerald200 = Color(0xFFA7F3D0);
const _red950 = Color(0xFF450A0A);

/// communication-channels/ChannelRow.jsx: one channel — its mark, its name,
/// what it does, and the outlined button that sets it up. Only the button is
/// clickable (not the row).
///
/// The button, in order of precedence:
///  - "Coming soon" pill (nothing to press yet);
///  - an external link ([ChatChannel.href]) with the external-link mark;
///  - "Checking" (disabled, spinning) while the status call is out;
///  - "Connected" as a plain state when there is no disconnect route;
///  - "Connected" green at rest / "Disconnect" red under the pointer or focus
///    when there is one (semantic label "Disconnect …" throughout);
///  - otherwise the action label, or its pending label ("Getting code",
///    default "Opening") with a spinner while the flow starts.
class ChannelRow extends StatelessWidget {
  const ChannelRow({
    super.key,
    required this.channel,
    this.onAction,
    this.onDisconnect,
    this.pending = false,
    this.connected = false,
    this.disconnecting = false,
    this.checking = false,
  });

  final ChatChannel channel;
  final ValueChanged<ChatChannel>? onAction;

  /// Omitted where there is no disconnect route, which keeps a connected row
  /// a state rather than a toggle that cannot toggle.
  final ValueChanged<ChatChannel>? onDisconnect;
  final bool pending;
  final bool connected;
  final bool disconnecting;
  final bool checking;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 2), child: AppIcon(app: channel.id, size: 24)),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(channel.name.tr, style: twText(15, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
            const SizedBox(height: 2),
            Text(channel.detail.tr, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 14 * 1.625)),
          ]),
        ),
        const SizedBox(width: 14),
        _action(dark),
      ]),
    );
  }

  Widget _action(bool dark) {
    if (channel.comingSoon) {
      return Container(
        margin: const EdgeInsets.only(top: 2),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: dark ? Tw.darkBg : Tw.gray100,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text('Coming soon'.tr, style: twText(12, weight: FontWeight.w600, color: dark ? Tw.gray400 : Tw.gray500)),
      );
    }

    final idleText = dark ? Tw.white : Tw.gray900;
    final idleBorder = dark ? Tw.darkBorder : Tw.gray300;

    /// ACTION_SKIN: gray outline, deepening on hover.
    Widget plain({required List<Widget> children, VoidCallback? onTap, bool busy = false, bool dim = false, String? semantics}) =>
        SettingsPressable(
          onTap: onTap,
          busy: busy,
          semanticLabel: semantics,
          builder: (hover, focus) => _ActionShell(
            border: hover ? (dark ? Tw.gray500 : Tw.gray400) : (focus ? Tw.primary500 : idleBorder),
            fill: hover ? (dark ? Tw.darkBg : Tw.gray50) : null,
            dim: dim,
            children: children,
          ),
        );

    final href = channel.href;
    if (href != null) {
      return plain(
        onTap: () => onAction?.call(channel),
        children: [_label(channel.actionLabel.tr, idleText), const SizedBox(width: 8), Icon(LucideIcons.externalLink, size: 16, color: idleText)],
      );
    }

    if (checking) {
      return plain(
        busy: true,
        dim: true,
        semantics: 'Checking {name}'.trf({'name': channel.name.tr}),
        children: [SpinIcon(size: 16, color: idleText), const SizedBox(width: 8), _label('Checking'.tr, idleText)],
      );
    }

    if (connected && onDisconnect == null) {
      final green = dark ? Tw.emerald400 : Tw.emerald600;
      return _ActionShell(
        border: Colors.transparent,
        children: [Icon(LucideIcons.check, size: 16, color: green), const SizedBox(width: 8), _label('Connected'.tr, green)],
      );
    }

    if (connected) {
      return SettingsPressable(
        onTap: disconnecting ? null : () => onDisconnect!(channel),
        busy: disconnecting,
        semanticLabel: 'Disconnect {name}'.trf({'name': channel.name.tr}),
        builder: (hover, focus) {
          final hot = (hover || focus) && !disconnecting;
          final color = hot ? (dark ? Tw.red400 : Tw.red600) : (dark ? Tw.emerald400 : Tw.emerald700);
          return _ActionShell(
            border: hot
                ? (dark ? Tw.red900.withValues(alpha: .6) : Tw.red300)
                : (dark ? Tw.emerald900.withValues(alpha: .6) : _emerald200),
            fill: hot ? (dark ? _red950.withValues(alpha: .2) : Tw.red50) : null,
            dim: disconnecting,
            children: disconnecting
                ? [SpinIcon(size: 16, color: color), const SizedBox(width: 8), _label('Disconnecting'.tr, color)]
                : hot
                    ? [Icon(LucideIcons.unplug, size: 16, color: color), const SizedBox(width: 8), _label('Disconnect'.tr, color)]
                    : [Icon(LucideIcons.check, size: 16, color: color), const SizedBox(width: 8), _label('Connected'.tr, color)],
          );
        },
      );
    }

    final action = pending ? channel.pendingLabel?.tr ?? 'Opening'.tr : channel.actionLabel.tr;
    return plain(
      onTap: pending ? null : () => onAction?.call(channel),
      busy: pending,
      dim: pending,
      semantics: '{action} {name}'.trf({'action': action, 'name': channel.name.tr}),
      children: [
        if (pending) ...[SpinIcon(size: 16, color: idleText), const SizedBox(width: 8)],
        _label(action, idleText),
      ],
    );
  }

  static Widget _label(String text, Color color) => Text(text, style: twText(14, weight: FontWeight.w600, color: color));
}

/// ACTION_SHELL: rounded-lg border px-5 py-2.5, the colours passed in.
class _ActionShell extends StatelessWidget {
  const _ActionShell({required this.children, required this.border, this.fill, this.dim = false});

  final List<Widget> children;
  final Color border;
  final Color? fill;

  /// `disabled:opacity-60`.
  final bool dim;

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: dim ? .6 : 1,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: border),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: children),
        ),
      );
}
