import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/i18n/i18n.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../chat/connectors.dart';
import '../../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, twText;
import '../app_icon.dart';
import 'pressable.dart';

/// Tailwind shades [Tw] does not carry.
const _red950 = Color(0xFF450A0A);

/// app-connections/ConnectionRow.jsx: one app in the App Connections grid —
/// its mark, its name, what connecting it gets you.
///
/// The whole row is the control ("Connect" sits on the right at all times,
/// deepening on hover). A connected row is a button only where it can be
/// undone ([onDisconnect] given): green "Connected" at rest, red "Disconnect"
/// under the pointer or keyboard focus, and its semantic label always says
/// "Disconnect …". Without a disconnect route (Google) "Connected" is a plain
/// state with no click. While the status call is out, rows that have one show
/// a quiet spinner instead of a "Connect" that would flip under the cursor.
class ConnectionRow extends StatelessWidget {
  const ConnectionRow({
    super.key,
    required this.connection,
    this.onConnect,
    this.onDisconnect,
    this.pending = false,
    this.disconnecting = false,
    this.connected = false,
    this.checking = false,
  });

  final ChatConnection connection;
  final ValueChanged<ChatConnection>? onConnect;

  /// Omitted where the app has no disconnect route — that is what makes a
  /// connected row inert rather than a toggle that cannot toggle.
  final ValueChanged<ChatConnection>? onDisconnect;
  final bool pending;
  final bool disconnecting;
  final bool connected;
  final bool checking;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;

    Widget shell({required Widget trailing, Color? border, Color? fill}) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: fill ?? (dark ? Tw.darkCard : Tw.white),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border ?? (dark ? Tw.darkBorder : Tw.gray200)),
          ),
          child: Row(children: [
            AppIcon(app: connection.id, size: 26),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(connection.name.tr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: twText(15, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
                const SizedBox(height: 2),
                Text(connection.detail.tr,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
              ]),
            ),
            const SizedBox(width: 14),
            trailing,
          ]),
        );

    Widget label(IconData? icon, String text, Color color, {bool spin = false}) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (spin) SpinIcon(size: 16, color: color) else if (icon != null) Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Text(text, style: twText(14, weight: FontWeight.w500, color: color)),
          ],
        );

    final green = dark ? Tw.emerald400 : Tw.emerald600;

    if (connected) {
      // No route to undo it — a state, not a control.
      if (onDisconnect == null) {
        return shell(trailing: label(LucideIcons.check, 'Connected'.tr, green));
      }
      return SettingsPressable(
        onTap: disconnecting ? null : () => onDisconnect!(connection),
        busy: disconnecting,
        semanticLabel: 'Disconnect {name}'.trf({'name': connection.name.tr}),
        builder: (hover, focus) {
          final hot = hover || focus;
          return shell(
            border: hot ? (dark ? Tw.red900.withValues(alpha: .5) : Tw.red200) : null,
            fill: hot ? (dark ? _red950.withValues(alpha: .2) : Tw.red50.withValues(alpha: .5)) : null,
            trailing: disconnecting
                ? label(null, 'Disconnecting'.tr, dark ? Tw.gray500 : Tw.gray400, spin: true)
                : hot
                    ? label(LucideIcons.unplug, 'Disconnect'.tr, dark ? Tw.red400 : Tw.red600)
                    : label(LucideIcons.check, 'Connected'.tr, green),
          );
        },
      );
    }

    final busy = pending || checking;
    return SettingsPressable(
      onTap: busy || onConnect == null ? null : () => onConnect!(connection),
      busy: busy,
      semanticLabel: '${connection.name.tr}. ${connection.detail.tr}. ${pending ? 'Connecting'.tr : 'Connect'.tr}',
      builder: (hover, focus) {
        final accent = hover
            ? (dark ? Tw.primary300 : Tw.primary700)
            : (dark ? Tw.primary400 : Tw.primary600);
        return shell(
          border: hover ? (dark ? Tw.gray600 : Tw.gray300) : (focus ? Tw.primary500 : null),
          fill: hover ? (dark ? Tw.darkBg.withValues(alpha: .5) : Tw.gray50) : null,
          trailing: checking
              ? SpinIcon(size: 16, color: dark ? Tw.gray500 : Tw.gray400)
              : pending
                  ? label(null, 'Connecting'.tr, accent, spin: true)
                  : label(LucideIcons.appWindow, 'Connect'.tr, accent),
        );
      },
    );
  }
}
