import 'package:flutter/widgets.dart';

import '../../../../core/i18n/i18n.dart';
import '../../../../core/widgets/tw_breakpoints.dart';
import '../guidance/automation_card.dart';
import '../guidance/automation_catalog.dart';
import '../guidance/segmented_tabs.dart';
import '../hover_flyout.dart';
import '../settings_panel.dart';

/// guidance-hub/GuidanceHubPanel.jsx: suggested automations, by category.
///
/// "Send to chat" stages the automation in the open conversation's composer
/// (it never sends it). A send that landed closes the panel — closing is the
/// confirmation, since the composer is behind the panel. A no-op (no chat
/// open) leaves the panel up.
class GuidanceHubPanel extends StatefulWidget {
  const GuidanceHubPanel({super.key, required this.args});

  final SettingsPanelArgs args;

  @override
  State<GuidanceHubPanel> createState() => _GuidanceHubPanelState();
}

class _GuidanceHubPanelState extends State<GuidanceHubPanel> {
  String _category = defaultAutomationCategory;

  void _send(Automation automation) {
    if (widget.args.sendToChat(promptFor(automation))) widget.args.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final list = automations[_category] ?? const <Automation>[];
    // `grid-cols-1 lg:grid-cols-2`: one column until the window has room for two.
    final columns = twColumns(context, base: 1, lg: 2);
    return FlyoutPanel(
      title: 'Suggested Automations'.tr,
      subtitle: 'Discover automations your agent can do for you'.tr,
      onClose: widget.args.onClose,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SegmentedTabs(
          options: [for (final c in automationCategories) SegmentedTabOption(value: c.value, label: c.label.tr)],
          value: _category,
          onChanged: (v) => setState(() => _category = v),
          semanticLabel: 'Automation category'.tr,
        ),
        const SizedBox(height: 20),
        for (var i = 0; i < list.length; i += columns) ...[
          if (i > 0) const SizedBox(height: 16),
          // A grid row: its cards share the tallest one's height.
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var c = 0; c < columns; c++) ...[
                if (c > 0) const SizedBox(width: 16),
                Expanded(
                  child: i + c < list.length
                      ? AutomationCard(
                          key: ValueKey(list[i + c].id),
                          automation: list[i + c],
                          onSend: _send,
                          // Nothing is in flight: the send is a navigation.
                          sending: false,
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ]),
          ),
        ],
      ]),
    );
  }
}
