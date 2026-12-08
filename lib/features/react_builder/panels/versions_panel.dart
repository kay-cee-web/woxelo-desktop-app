import 'package:flutter/material.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart' show showToast;
import '../../projects/widgets/react_project_card.dart' show Tw, TwButton, showConfirmDialog, twText;
import '../builder_chrome.dart';
import 'panel_shared.dart';

/// react-site/ReactAppPanels.jsx ReactAppVersionsPanel, shared by the app,
/// website and funnel builders: every saved snapshot, newest first, each with
/// Restore. Restoring waits while the AI works or code edits are unsaved, since
/// the two would clash.
class ReactVersionsPanel extends StatefulWidget {
  const ReactVersionsPanel({super.key, required this.panel, this.noun});

  final BuilderPanelContext panel;

  /// What is rolled back: 'app', 'website', 'funnel'. Defaults to the product's.
  final String? noun;

  @override
  State<ReactVersionsPanel> createState() => _ReactVersionsPanelState();
}

class _ReactVersionsPanelState extends State<ReactVersionsPanel> {
  List<Map<String, dynamic>>? _versions;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final panel = widget.panel;
    try {
      final next = await panel.api.versions(panel.slug);
      if (mounted) setState(() => _versions = next);
    } catch (e) {
      if (!mounted) return;
      setState(() => _versions = []);
      panel.notify(panelErrorMessage(e, 'Could not load the versions.'.tr));
    }
  }

  Future<void> _restore(Map<String, dynamic> entry) async {
    final panel = widget.panel;
    var restored = false;
    await showConfirmDialog(
      context,
      title: 'Restore this version?'.tr,
      message: 'The current one is saved first.'.tr,
      confirmLabel: 'Restore'.tr,
      onConfirm: () async {
        try {
          final site = await panel.api.restore(panel.slug, entry['id'] as Object);
          panel.onSaved(site);
          restored = true;
        } catch (e) {
          panel.notify(panelErrorMessage(e, 'Could not restore that version.'.tr));
        }
      },
    );
    if (!restored) return;
    if (mounted) showToast(context, 'Restoring…'.tr);
    panel.close();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final noun = widget.noun ?? widget.panel.noun;
    final versions = _versions;
    final border = dark ? AppColors.darkBorder : Tw.gray200;
    return PanelBody(
      child: ListenableBuilder(
        listenable: widget.panel.session,
        builder: (context, _) {
          final disabled = widget.panel.busy || widget.panel.editsPending;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(
              switch (noun) {
                'website' => 'Every change is kept as a snapshot of the whole website. Restore one to roll the website back to how it looked then.'.tr,
                'app' => 'Every change is kept as a snapshot of the whole app. Restore one to roll the app back to how it looked then.'.tr,
                'funnel' => 'Every change is kept as a snapshot of the whole funnel. Restore one to roll the funnel back to how it looked then.'.tr,
                _ => 'Every change is kept as a snapshot of the whole {noun}. Restore one to roll the {noun} back to how it looked then.'.trf({'noun': noun}),
              },
              style: twText(14, color: dark ? Tw.gray300 : Tw.gray600),
            ),
            const SizedBox(height: 14),
            if (disabled) ...[
              Text('Wait for the AI to finish and your edits to save before restoring.'.tr,
                  style: twText(12, color: dark ? Tw.amber300 : Tw.amber700)),
              const SizedBox(height: 14),
            ],
            if (versions == null) const PanelSpinner(top: 0),
            if (versions != null && versions.isEmpty)
              Text('No earlier versions yet.'.tr, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
            if (versions != null && versions.isNotEmpty)
              Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: border)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Container(
                    color: dark ? Tw.gray800.withValues(alpha: .4) : Tw.gray50,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    child: Text('Saved'.tr, style: twText(12, weight: FontWeight.w700, color: dark ? Tw.gray400 : Tw.gray500)),
                  ),
                  for (final entry in versions)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(border: Border(top: BorderSide(color: border))),
                      child: Row(children: [
                        Expanded(
                          child: Text(formatPanelDateOrBlank(entry['created_at']),
                              style: twText(13, color: dark ? Tw.white : Tw.gray900)),
                        ),
                        const SizedBox(width: 12),
                        // OUTLINE_SM.
                        TwButton(
                          onTap: disabled ? null : () => _restore(entry),
                          height: 32,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          alignment: Alignment.center,
                          color: dark ? Tw.gray800 : Tw.white,
                          border: dark ? Tw.gray600 : Tw.gray300,
                          hoverColor: dark ? Tw.gray700 : Tw.gray50,
                          shadow: Tw.shadowSm,
                          child: Text('Restore'.tr,
                              style: twText(12, weight: FontWeight.w700, color: dark ? Tw.gray200 : Tw.gray800)),
                        ),
                      ]),
                    ),
                ]),
              ),
          ]);
        },
      ),
    );
  }
}
