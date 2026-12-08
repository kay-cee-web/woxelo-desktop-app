import 'package:flutter/material.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, twText;
import '../../shell/page_frame.dart';

/// (LiveChatFeature)/chat-widgets/page.jsx — a placeholder page. The web
/// renders it without DashboardLayout; inside the desktop shell it sits in
/// the normal page frame.
class ChatWidgetsScreen extends StatelessWidget {
  const ChatWidgetsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return PageFrame(children: [
      Text('Chat widget'.tr, style: twText(24, lineHeight: 32, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
      const SizedBox(height: 16),
      Text('Your website content goes here...'.tr, style: twText(16, color: dark ? Tw.gray400 : Tw.gray600)),
    ]);
  }
}
