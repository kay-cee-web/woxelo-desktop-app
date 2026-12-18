import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/tw_breakpoints.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../projects/widgets/react_project_card.dart' show SpinIcon, showConfirmDialog;
import '../../shell/page_frame.dart';
import 'audit_api.dart';
import 'audit_history_table.dart';
import 'audit_info_tabs.dart';
import 'audit_modal.dart';
import 'audit_report.dart';
import 'audit_widgets.dart';

/// (WebsiteC&M)/full-website-audit/page.jsx — route `/full-website-audit`.
class FullWebsiteAuditScreen extends ConsumerStatefulWidget {
  const FullWebsiteAuditScreen({super.key});

  @override
  ConsumerState<FullWebsiteAuditScreen> createState() => _FullWebsiteAuditScreenState();
}

enum _MainTab { history, audit }

const _auditTabs = [
  (AuditKind.seo, /*tr*/ 'SEO Audit', LucideIcons.search),
  (AuditKind.accessibility, /*tr*/ 'Web Accessibility Audit', LucideIcons.accessibility),
  (AuditKind.performance, /*tr*/ 'Performance Optimization', LucideIcons.gauge),
];

String _heading(AuditKind k) => switch (k) {
      AuditKind.seo => 'Real-Time SEO Audits'.tr,
      AuditKind.accessibility => 'Paving the Way to a Barrier-Free Web'.tr,
      AuditKind.performance => 'Comprehensive Performance Audit Insights'.tr,
    };

String _description(AuditKind k) => switch (k) {
      AuditKind.seo =>
        "Check the website's search engine optimization (SEO) health by analyzing factors like on-page SEO (meta tags, keywords, headers), off-page SEO (backlinks, domain authority), and technical SEO (site speed, mobile-friendliness, structured data).".tr,
      AuditKind.accessibility =>
        "Check the website's accessibility for users with disabilities. This includes evaluating text alternatives for non-text content, keyboard navigation, screen reader compatibility, and overall alignment with the Web Content Accessibility Guidelines (WCAG).".tr,
      AuditKind.performance =>
        "Evaluates the website's loading speed, responsiveness, and overall performance. Tools like Google PageSpeed Insights or Lighthouse assess factors such as page load time, file compression, image optimization, and caching mechanisms.".tr,
    };

class _FullWebsiteAuditScreenState extends ConsumerState<FullWebsiteAuditScreen> {
  _MainTab _main = _MainTab.audit;
  AuditKind _kind = AuditKind.seo;
  final _url = TextEditingController();

  @override
  void initState() {
    super.initState();
    _url.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  void _setMain(_MainTab tab) {
    if (tab == _main) return;
    setState(() => _main = tab);
    // The web refetches every time the history tab is opened.
    if (tab == _MainTab.history) ref.invalidate(auditHistoryProvider);
  }

  void _handleAudit() {
    if (_url.text.trim().isEmpty) return;
    showAuditModal(context, kind: _kind, websiteUrl: _url.text);
  }

  Future<void> _download(AuditHistoryRow row) async {
    final html = row.reportHtml;
    if (html == null || html.isEmpty) {
      showToast(context, 'No report available for download'.tr, error: true);
      return;
    }
    final type = row.type.isNotEmpty ? row.type : 'site';
    final code = row.trackCode.isNotEmpty ? row.trackCode : 'full';
    try {
      await saveReportHtml(html, 'audit-report-$code-$type.html');
    } catch (_) {
      if (mounted) showToast(context, 'Could not save the report.'.tr, error: true);
    }
  }

  Future<void> _delete(AuditHistoryRow row) async {
    await showConfirmDialog(
      context,
      title: 'Delete audit'.tr,
      message: 'Are you sure you want to delete audit {code}?'
          .trf({'code': row.trackCode.isNotEmpty ? row.trackCode : row.id}),
      confirmLabel: 'Delete'.tr,
      // The web confirms and then does nothing (its delete call was never written).
      onConfirm: () async {},
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return PageFrame(children: [
      Breadcrumb(items: [Crumb('Full Website Audit'.tr)]),
      Text('SEO & Site Audit'.tr, style: tw(36, 40, weight: FontWeight.w700, color: dark ? Colors.white : AppColors.gray900)),
      const SizedBox(height: 8),
      Text("A complete analysis of your site's SEO, performance, accessibility, and user experience".tr,
          style: tw(16, 24, color: dark ? AppColors.gray400 : AppColors.gray600)),
      const SizedBox(height: 32),
      PhoneStack(gap: 8, children: [
        _MainTabButton(
          label: 'Audit History'.tr,
          active: _main == _MainTab.history,
          activeColor: dark ? Colors.white : AppColors.primary700,
          onTap: () => _setMain(_MainTab.history),
        ),
        const Spacer(),
        _MainTabButton(
          label: 'Audit Website'.tr,
          active: _main == _MainTab.audit,
          activeColor: dark ? Colors.white : AppColors.gray900,
          onTap: () => _setMain(_MainTab.audit),
        ),
      ]),
      const SizedBox(height: 32),
      if (_main == _MainTab.history)
        _HistorySection(onDownload: _download, onDelete: _delete)
      else ...[
        _AuditTypeTabs(value: _kind, onChanged: (k) => setState(() => _kind = k)),
        const SizedBox(height: 48),
        _InputSection(kind: _kind, controller: _url, onAudit: _handleAudit),
        const SizedBox(height: 48),
        switch (_kind) {
          AuditKind.seo => const SeoAuditTab(),
          AuditKind.accessibility => const AccessibilityAuditTab(),
          AuditKind.performance => const PerformanceAuditTab(),
        },
      ],
      const SizedBox(height: 32),
    ]);
  }
}

class _MainTabButton extends StatelessWidget {
  const _MainTabButton({required this.label, required this.active, required this.activeColor, required this.onTap});

  final String label;
  final bool active;
  final Color activeColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: onTap,
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
        decoration: BoxDecoration(
          color: !active && hover ? (dark ? AppColors.gray700 : AppColors.gray50) : (dark ? AppColors.gray800 : Colors.white),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: active ? activeColor : (dark ? AppColors.gray700 : AppColors.gray200)),
        ),
        child: Text(label,
            style: tw(16, 24,
                weight: FontWeight.w500, color: active ? activeColor : (dark ? AppColors.gray400 : AppColors.gray600))),
      ),
    );
  }
}

class _AuditTypeTabs extends StatelessWidget {
  const _AuditTypeTabs({required this.value, required this.onChanged});

  final AuditKind value;
  final ValueChanged<AuditKind> onChanged;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: dark ? AppColors.gray600 : AppColors.gray200),
      ),
      child: GridRows(
        columns: twColumns(context, md: 3),
        gap: 16,
        children: [
          for (final (kind, label, icon) in _auditTabs)
            Hoverable(
              onTap: () => onChanged(kind),
              builder: (hover) {
                final active = kind == value;
                final Color bg = active
                    ? (hover ? AppColors.primary500 : AppColors.primary)
                    : (hover ? (dark ? AppColors.gray800 : AppColors.gray300) : (dark ? AppColors.gray700 : AppColors.gray200));
                final fg = active ? Colors.white : (dark ? Colors.white : AppColors.gray900);
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(icon, size: 20, color: fg),
                    const SizedBox(width: 12),
                    Flexible(child: Text(label.tr, style: tw(16, 24, weight: FontWeight.w600, color: fg))),
                  ]),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _InputSection extends StatefulWidget {
  const _InputSection({required this.kind, required this.controller, required this.onAudit});

  final AuditKind kind;
  final TextEditingController controller;
  final VoidCallback onAudit;

  @override
  State<_InputSection> createState() => _InputSectionState();
}

class _InputSectionState extends State<_InputSection> {
  final _focus = FocusNode(debugLabel: 'audit url');

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final focused = _focus.hasFocus;
    final enabled = widget.controller.text.trim().isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: dark ? AppColors.gray800 : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dark ? AppColors.gray700 : AppColors.gray200),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(_heading(widget.kind),
            textAlign: TextAlign.center,
            style: tw(24, 32, weight: FontWeight.w700, color: dark ? Colors.white : AppColors.gray900)),
        const SizedBox(height: 12),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 672),
            child: Text(_description(widget.kind),
                textAlign: TextAlign.center,
                style: tw(14, 20, weight: FontWeight.w500, color: dark ? AppColors.gray400 : AppColors.gray700)),
          ),
        ),
        const SizedBox(height: 32),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 768),
            child: Row(children: [
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  decoration: BoxDecoration(
                    color: dark ? AppColors.gray700 : Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                        color: focused ? AppColors.primary500 : (dark ? AppColors.gray600 : AppColors.gray300)),
                    boxShadow: focused ? const [BoxShadow(color: AppColors.primary300, spreadRadius: 2)] : null,
                  ),
                  child: TextField(
                    controller: widget.controller,
                    focusNode: _focus,
                    onSubmitted: (_) {
                      widget.onAudit();
                      _focus.requestFocus();
                    },
                    style: tw(16, 24, color: dark ? Colors.white : AppColors.gray900),
                    decoration: InputDecoration(
                      isCollapsed: true, contentPadding: EdgeInsets.zero,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      hintText: 'https://example.com',
                      hintStyle: tw(16, 24, color: dark ? AppColors.gray500 : AppColors.gray400),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Opacity(
                opacity: enabled ? 1 : .5,
                child: Hoverable(
                  onTap: enabled ? widget.onAudit : null,
                  builder: (hover) => MouseRegion(
                    cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.forbidden,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 13),
                      decoration: BoxDecoration(
                        color: enabled && hover ? AuditColors.primary800 : AppColors.primary,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(LucideIcons.search, size: 20, color: Colors.white),
                        const SizedBox(width: 8),
                        Text('Audit Website'.tr, style: tw(16, 24, weight: FontWeight.w500, color: Colors.white)),
                      ]),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _HistorySection extends ConsumerWidget {
  const _HistorySection({required this.onDownload, required this.onDelete});

  final void Function(AuditHistoryRow row) onDownload;
  final void Function(AuditHistoryRow row) onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = context.isDark;
    final async = ref.watch(auditHistoryProvider);

    final Widget child;
    if (async.isLoading) {
      child = Padding(
        padding: const EdgeInsets.symmetric(vertical: 64),
        child: Column(children: [
          const SpinIcon(size: 40, color: AppColors.primary),
          const SizedBox(height: 16),
          Text('Loading your audit history...'.tr,
              style: tw(14, 20, weight: FontWeight.w500, color: dark ? AppColors.gray200 : AppColors.gray600)),
        ]),
      );
    } else if (async.hasError) {
      final e = async.error;
      child = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 64),
        child: Column(children: [
          Text(e is AuditFailure ? e.message : 'Could not load audit history. Please try again later.'.tr,
              textAlign: TextAlign.center,
              style: tw(16, 24, color: dark ? AuditColors.red400 : AuditColors.red600)),
          const SizedBox(height: 16),
          Hoverable(
            onTap: () => ref.invalidate(auditHistoryProvider),
            builder: (hover) => AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              decoration: BoxDecoration(
                color: hover ? AuditColors.red700 : AuditColors.red600,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text('Try Again'.tr, style: tw(16, 24, color: Colors.white)),
            ),
          ),
        ]),
      );
    } else {
      final rows = async.value ?? const <AuditHistoryRow>[];
      child = rows.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 64),
              child: Column(children: [
                Text('No audits found'.tr,
                    style: tw(20, 28, weight: FontWeight.w500, color: dark ? AppColors.gray400 : AppColors.gray500)),
                const SizedBox(height: 8),
                Text('Run your first audit to see results here.'.tr,
                    style: tw(16, 24, color: dark ? AppColors.gray400 : AppColors.gray500)),
              ]),
            )
          : AuditHistoryTable(
              rows: rows,
              actions: [
                // The web only console.logs the row; the detail view was never written.
                AuditRowAction(label: 'View Details'.tr, icon: LucideIcons.eye, onTap: (_) {}),
                AuditRowAction(label: 'Download Report'.tr, icon: LucideIcons.download, onTap: onDownload),
                AuditRowAction(label: 'Delete'.tr, icon: LucideIcons.trash2, onTap: onDelete),
              ],
            );
    }

    // The page's own `bg-white rounded-xl border overflow-hidden` wrapper,
    // around DataTable's identical one.
    return Container(
      decoration: BoxDecoration(
        color: dark ? AppColors.gray800 : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? AppColors.gray700 : AppColors.gray200),
      ),
      child: ClipRRect(borderRadius: BorderRadius.circular(11), child: child),
    );
  }
}
