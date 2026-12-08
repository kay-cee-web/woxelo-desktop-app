import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../projects/widgets/react_project_card.dart' show Tw, twText;

/// chat/MessageCopyButton.jsx: "Copy" under a chat message, turning into
/// "Copied" for two seconds after a click. Copies the message's source (its
/// Markdown), not what is on screen.
class MessageCopyButton extends StatefulWidget {
  const MessageCopyButton({super.key, required this.text, this.label = /*tr*/ 'Copy', this.tooltip = /*tr*/ 'Copy message'});

  final String text;
  final String label;
  final String tooltip;

  /// How long the confirmation stays up.
  static const confirmDuration = Duration(seconds: 2);

  @override
  State<MessageCopyButton> createState() => _MessageCopyButtonState();
}

class _MessageCopyButtonState extends State<MessageCopyButton> {
  bool _copied = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    try {
      await Clipboard.setData(ClipboardData(text: widget.text));
    } catch (e) {
      debugPrint('[chat] Copy failed: $e');
      return;
    }
    if (!mounted) return;
    setState(() => _copied = true);
    _timer?.cancel();
    _timer = Timer(MessageCopyButton.confirmDuration, () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    const green = Color(0xFF16A34A);
    return Hoverable(
      onTap: _copy,
      tooltip: widget.tooltip.tr,
      builder: (hover) {
        final color = hover ? (dark ? Tw.gray200 : Tw.gray700) : (dark ? Tw.gray400 : Tw.gray500);
        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: hover ? (dark ? Tw.gray800 : Tw.gray100) : null,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(_copied ? LucideIcons.check : LucideIcons.copy, size: 12, color: _copied ? green : color),
              const SizedBox(width: 4),
              Text(_copied ? 'Copied'.tr : widget.label.tr, style: twText(12, color: _copied ? green : color)),
            ],
          ),
        );
      },
    );
  }
}
