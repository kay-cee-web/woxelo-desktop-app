import 'package:flutter/material.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/form_widgets.dart' show showToast;
import '../../core/widgets/ui_kit.dart' show Breadcrumb, Crumb;
import '../projects/widgets/react_project_card.dart' show Tw, twText;
import '../shell/page_frame.dart';
import 'website_analytics_view.dart';

/// (SidebarPages)/website-statistics/[slug]/page.jsx: resolves the project
/// behind `/website-statistics/<slug>?projectId=&name=&project_type=` and hands
/// it to [WebsiteAnalyticsView], which renders the whole screen.
///
/// The web falls back to sessionStorage's `websiteBuilderData` when the query
/// has no project id or name; the desktop app has no such store, so the query
/// is the only source. Without a project id the page says so (and toasts).
class WebsiteStatisticsScreen extends StatefulWidget {
  const WebsiteStatisticsScreen({
    super.key,
    required this.slug,
    this.projectId,
    this.projectName,
    this.projectType,
  });

  final String slug;

  /// `?projectId=`.
  final String? projectId;

  /// `?name=`, the breadcrumb label.
  final String? projectName;

  /// `?project_type=`, shown in the form-data table.
  final String? projectType;

  @override
  State<WebsiteStatisticsScreen> createState() => _WebsiteStatisticsScreenState();
}

class _WebsiteStatisticsScreenState extends State<WebsiteStatisticsScreen> {
  String? get _projectId {
    final id = widget.projectId?.trim();
    return id == null || id.isEmpty ? null : id;
  }

  @override
  void initState() {
    super.initState();
    _checkProject();
  }

  @override
  void didUpdateWidget(WebsiteStatisticsScreen old) {
    super.didUpdateWidget(old);
    if (old.slug != widget.slug || old.projectId != widget.projectId) _checkProject();
  }

  void _checkProject() {
    if (widget.slug.isEmpty || _projectId != null) return;
    debugPrint('❌ [StatisticsPage] No project id in the URL for slug: ${widget.slug}');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showToast(context, 'Project data not found. Please open this page from your project dashboard.'.tr, error: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final name = widget.projectName?.trim();
    final type = widget.projectType?.trim();
    final id = _projectId;

    return PageFrame(children: [
      // Explicit trail — a URL-derived one would end in the raw slug.
      Breadcrumb(items: [
        Crumb('Projects'.tr, '/all-projects'),
        Crumb(name == null || name.isEmpty ? widget.slug : name),
        Crumb('Analytics'.tr),
      ]),
      const SizedBox(height: 8),
      if (id == null)
        Container(
          padding: const EdgeInsets.all(40),
          decoration: BoxDecoration(
            color: dark ? Tw.gray900 : Tw.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: dark ? Tw.gray800 : Tw.gray100),
          ),
          child: Column(children: [
            Text("We couldn't find this project".tr,
                textAlign: TextAlign.center,
                style: twText(16, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
            const SizedBox(height: 4),
            Text('Open this page from your project dashboard so we know which site to report on.'.tr,
                textAlign: TextAlign.center, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
          ]),
        )
      else
        WebsiteAnalyticsView(
          key: ValueKey(id),
          projectId: id,
          projectType: type == null || type.isEmpty ? '—' : type,
          onToast: (message, {error = true}) => showToast(context, message, error: error),
        ),
      const SizedBox(height: 32),
    ]);
  }
}
