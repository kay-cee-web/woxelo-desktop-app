import 'package:flutter/material.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, TwButton, twText;
import '../builder_chrome.dart';
import 'panel_shared.dart';

/// react-site/ReactSitePanels.jsx ReactSiteSubmissionsPanel (SubmissionsList):
/// what visitors sent through the project's forms, newest first, with Load
/// more for the next page.
class ReactSubmissionsPanel extends StatefulWidget {
  const ReactSubmissionsPanel({super.key, required this.panel});

  final BuilderPanelContext panel;

  @override
  State<ReactSubmissionsPanel> createState() => _ReactSubmissionsPanelState();
}

class _ReactSubmissionsPanelState extends State<ReactSubmissionsPanel> {
  List<Map<String, dynamic>>? _items;
  int _currentPage = 0;
  int _lastPage = 1;
  int _total = 0;
  bool _loadingMore = false;

  @override
  void initState() {
    super.initState();
    _loadPage(1);
  }

  Future<void> _loadPage(int page) async {
    final panel = widget.panel;
    try {
      final result = await panel.api.submissions(panel.slug, page: page);
      if (!mounted) return;
      setState(() {
        _items = page == 1 ? result.items : [...?_items, ...result.items];
        _currentPage = result.currentPage;
        _lastPage = result.lastPage;
        _total = result.total;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _items ??= []);
      panel.notify(panelErrorMessage(e, 'Could not load the submissions.'.tr));
    }
  }

  Future<void> _more() async {
    setState(() => _loadingMore = true);
    await _loadPage(_currentPage + 1);
    if (mounted) setState(() => _loadingMore = false);
  }

  /// CSS `capitalize`: each word's first letter.
  static String _capitalize(String key) =>
      key.replaceAllMapped(RegExp(r'(^|\s)(\S)'), (m) => '${m[1]}${m[2]!.toUpperCase()}');

  @override
  Widget build(BuildContext context) {
    final items = _items;
    if (items == null) return const PanelBody(child: PanelSpinner());
    final dark = context.isDark;
    final muted = dark ? Tw.gray400 : Tw.gray500;
    if (items.isEmpty) {
      return PanelBody(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 32),
          child: Center(
            child: Text('Messages sent through the forms appear here.'.tr,
                textAlign: TextAlign.center, style: twText(14, color: muted)),
          ),
        ),
      );
    }
    return PanelBody(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('{total} total'.trf({'total': _total}), style: twText(12, color: muted)),
        for (final item in items) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(
                  child: Text('${item['form'] ?? ''}'.toUpperCase(),
                      overflow: TextOverflow.ellipsis,
                      style: twText(12, weight: FontWeight.w600, color: dark ? Tw.primary400 : Tw.primary600)
                          .copyWith(letterSpacing: .3)),
                ),
                const SizedBox(width: 12),
                Flexible(child: Text(formatPanelDate(item['created_at']), style: twText(12, color: muted))),
              ]),
              const SizedBox(height: 8),
              if (item['data'] is Map)
                for (final entry in (item['data'] as Map).entries) ...[
                  Text(_capitalize('${entry.key}'), style: twText(12, weight: FontWeight.w500, color: muted)),
                  SelectableText('${entry.value}', style: twText(14, color: dark ? Tw.gray100 : Tw.gray900)),
                  const SizedBox(height: 6),
                ],
            ]),
          ),
        ],
        if (_currentPage < _lastPage) ...[
          const SizedBox(height: 12),
          TwButton(
            onTap: _loadingMore ? null : _more,
            padding: const EdgeInsets.symmetric(vertical: 8),
            radius: 6,
            border: dark ? AppColors.darkBorder : Tw.gray200,
            hoverColor: dark ? Tw.gray800 : Tw.gray100,
            disabledOpacity: .6,
            alignment: Alignment.center,
            child: Text(_loadingMore ? 'Loading…'.tr : 'Load more'.tr,
                style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray200 : Tw.gray700)),
          ),
        ],
      ]),
    );
  }
}
