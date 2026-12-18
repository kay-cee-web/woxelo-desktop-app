import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/navigation/app_links.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/form_widgets.dart' show showToast;
import '../../core/widgets/hoverable.dart';
import '../../core/widgets/ui_kit.dart';
import '../projects/widgets/react_project_card.dart'
    show
        TemplateProduct,
        Tw,
        WoxeloDialogBusy,
        categoryLabel,
        reactAppType,
        reactFunnelType,
        reactSiteType,
        showNewTemplateDialog,
        showWoxeloDialog,
        templateProduct,
        twText;
import '../shell/page_frame.dart';
import 'template_dialogs.dart';
import '../home/catalog/catalog_section.dart' show ReactTemplate, TemplateArtwork, reactTemplatesProvider;
import 'templates_api.dart';

/// ReactTemplateManager.jsx: the Template Builder pages. Lists a product's
/// templates, with Edit (the product's builder), Details and Delete.
///
/// Everyone's templates are in the public gallery at /templates.
class TemplateManagerScreen extends ConsumerStatefulWidget {
  const TemplateManagerScreen({super.key, required this.type, required this.title, required this.crumb});

  final String type;
  final String title;

  /// The breadcrumb's last label, from the URL as Breadcrumb.jsx derives it.
  final String crumb;

  /// (TemplateBuilder)/website-template, mobile-app-template, funnel-template.
  static const routes = {
    '/website-template': (reactSiteType, /*tr*/ 'Website Template Management', /*tr*/ 'Website Template'),
    '/mobile-app-template': (reactAppType, /*tr*/ 'Mobile App Template Management', /*tr*/ 'Mobile App Template'),
    '/funnel-template': (reactFunnelType, /*tr*/ 'Sales Funnel Template Management', /*tr*/ 'Funnel Template'),
  };

  @override
  ConsumerState<TemplateManagerScreen> createState() => _TemplateManagerScreenState();
}

class _TemplateManagerScreenState extends ConsumerState<TemplateManagerScreen> {
  String _search = '';

  /// Deleted here and hidden at once, before the reload confirms it.
  final Set<String> _removed = {};

  TemplateProduct get _product => templateProduct(widget.type);

  @override
  void initState() {
    super.initState();
    // The web loads afresh on every visit; the list is shared with Home's and
    // /templates' galleries, which then show the same fresh copy.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  void _load() => ref.invalidate(reactTemplatesProvider(_product.type));

  List<ReactTemplate> _shown(List<ReactTemplate> templates) {
    final q = _search.trim().toLowerCase();
    return templates
        .where((t) => !_removed.contains(t.slug))
        .where((t) => q.isEmpty || t.name.toLowerCase().contains(q) || t.description.toLowerCase().contains(q))
        .toList()
      ..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
  }

  Future<void> _details(ReactTemplate t) async {
    final saved = await showTemplateDetailsDialog(
      context,
      product: _product,
      slug: t.slug,
      name: t.name,
      editing: true,
      description: t.description,
      category: t.category,
    );
    if (saved && mounted) _load();
  }

  Future<void> _delete(ReactTemplate t) async {
    final result = await showWoxeloDialog<({bool ok, String message})>(
      context,
      barrierColor: const Color(0x80000000),
      builder: (_) => _DeleteDialog(template: t, product: _product),
    );
    if (result == null || !mounted) return;
    if (!result.ok) {
      showToast(context, result.message, error: true);
      return;
    }
    setState(() => _removed.add(t.slug));
    showToast(context, result.message);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final product = _product;
    final list = ref.watch(reactTemplatesProvider(product.type));
    // A reload keeps showing the list it already has.
    final loaded = list.hasValue ? list.value : null;
    final error = loaded == null && list.hasError && !list.isLoading ? '${list.error}' : null;
    final shown = _shown(loaded?.templates ?? const []);

    return PageFrame(
      children: [
        Breadcrumb(items: [Crumb(widget.crumb.tr)]),
        const SizedBox(height: 32),
        PhoneStack(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title.tr,
                    style: twText(30, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900, lineHeight: 36),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Every {noun} template the backend returns. Build one in the {noun} builder and it '
                            'shows here after its first build.'
                        .trf({'noun': product.noun.tr}),
                    style: twText(14, color: dark ? Tw.gray400 : Tw.gray600),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Hoverable(
              onTap: () => showNewTemplateDialog(context, product.type),
              builder: (hover) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: hover ? Tw.primary700 : Tw.primary600,
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: [
                    BoxShadow(color: Tw.primary600.withValues(alpha: .3), blurRadius: 6, offset: const Offset(0, 4)),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(LucideIcons.plus, size: 16, color: Colors.white),
                    const SizedBox(width: 8),
                    Text(
                      'Build a {noun} template'.trf({'noun': product.noun.tr}),
                      style: twText(14, weight: FontWeight.w500, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 32),
        Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 448),
            child: _SearchBox(onChanged: (v) => setState(() => _search = v)),
          ),
        ),
        const SizedBox(height: 20),
        if (error != null)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: dark ? Tw.red900.withValues(alpha: .2) : Tw.red50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: dark ? Tw.red800 : Tw.red200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(error, style: twText(16, color: dark ? Tw.red400 : Tw.red600)),
                const SizedBox(height: 8),
                Hoverable(
                  onTap: _load,
                  builder: (hover) => Text(
                    'Try again'.tr,
                    style: twText(
                      14,
                      color: dark ? Tw.red400 : Tw.red600,
                    ).copyWith(decoration: hover ? TextDecoration.none : TextDecoration.underline),
                  ),
                ),
              ],
            ),
          )
        else if (loaded == null)
          Padding(
            padding: const EdgeInsets.only(top: 96),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(
                  width: 32,
                  height: 32,
                  child: CircularProgressIndicator(strokeWidth: 3, color: Tw.primary700),
                ),
                const SizedBox(width: 12),
                Flexible(child: Text('Loading templates...'.tr, style: twText(16, color: dark ? Tw.gray400 : Tw.gray600))),
              ],
            ),
          )
        else if (shown.isNotEmpty)
          _Grid(
            children: [
              for (final t in shown)
                _ManagerCard(
                  template: t,
                  product: product,
                  onEdit: () => AppLinks.open(context, '${product.builderPath}/${Uri.encodeComponent(t.slug)}'),
                  onDetails: () => _details(t),
                  onDelete: () => _delete(t),
                ),
            ],
          )
        else
          Padding(
            padding: const EdgeInsets.only(top: 80),
            child: Column(
              children: [
                Icon(LucideIcons.layoutTemplate, size: 56, color: dark ? Tw.gray600 : Tw.gray300),
                const SizedBox(height: 16),
                Text(
                  _search.isNotEmpty
                      ? 'No templates match'.tr
                      : 'No {noun} templates yet'.trf({'noun': product.noun.tr}),
                  style: twText(18, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900),
                ),
                const SizedBox(height: 8),
                Text(
                  _search.isNotEmpty ? 'Try another search.'.tr : 'A template shows here after its first build finishes.'.tr,
                  style: twText(14, color: dark ? Tw.gray400 : Tw.gray500),
                ),
              ],
            ),
          ),
        const SizedBox(height: 32),
      ],
    );
  }
}

class _SearchBox extends StatefulWidget {
  const _SearchBox({required this.onChanged});

  final ValueChanged<String> onChanged;

  @override
  State<_SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<_SearchBox> {
  final _focus = FocusNode();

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
    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: dark ? Tw.gray800 : Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: focused ? Tw.primary500 : (dark ? Tw.gray700 : Tw.gray200), width: focused ? 2 : 1),
      ),
      child: Row(
        children: [
          const SizedBox(width: 12),
          const Icon(LucideIcons.search, size: 16, color: Tw.gray400),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              focusNode: _focus,
              onChanged: widget.onChanged,
              style: twText(14, color: dark ? Tw.white : Tw.gray900),
              decoration: InputDecoration(
                isCollapsed: true, contentPadding: EdgeInsets.zero,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hintText: 'Search templates'.tr,
                hintStyle: twText(14, color: Tw.gray400),
              ),
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
    );
  }
}

/// grid-cols-1 md:2 xl:3 2xl:4 gap-5, rows stretched like CSS grid.
class _Grid extends StatelessWidget {
  const _Grid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final cols = w >= 1536
        ? 4
        : w >= 1280
        ? 3
        : w >= 768
        ? 2
        : 1;
    const gap = 20.0;
    return Column(
      children: [
        for (var r = 0; r < children.length; r += cols) ...[
          if (r > 0) const SizedBox(height: gap),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var c = 0; c < cols; c++) ...[
                  if (c > 0) const SizedBox(width: gap),
                  Expanded(child: r + c < children.length ? children[r + c] : const SizedBox()),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// formatDate: "Nov 20, 2026", or — when missing or unparseable.
String managerDate(DateTime? d) {
  return d == null ? '—' : DateFormat('MMM d, y').format(d.toLocal());
}

class _ManagerCard extends StatelessWidget {
  const _ManagerCard({
    required this.template,
    required this.product,
    required this.onEdit,
    required this.onDetails,
    required this.onDelete,
  });

  final ReactTemplate template;
  final TemplateProduct product;
  final VoidCallback onEdit;
  final VoidCallback onDetails;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final border = dark ? AppColors.darkBorder : Tw.gray200;
    Widget tag(String text) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: dark ? Tw.gray800 : Tw.gray100, borderRadius: BorderRadius.circular(6)),
      child: Text(
        text,
        style: twText(11, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700, lineHeight: 16),
      ),
    );

    return Hoverable(
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        transform: Matrix4.translationValues(0, hover ? -2 : 0, 0),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: dark ? AppColors.darkCard : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border),
          boxShadow: hover ? Tw.shadowXl : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 16 / 10,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: dark ? const [Tw.gray800, Tw.gray900] : const [Tw.gray100, Tw.gray200],
                      ),
                    ),
                    child: template.previewUrl.isEmpty
                        ? Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(LucideIcons.layoutTemplate, size: 32, color: dark ? Tw.gray600 : Tw.gray400),
                              const SizedBox(height: 8),
                              Text(
                                'No preview yet'.tr,
                                style: twText(12, weight: FontWeight.w500, color: dark ? Tw.gray600 : Tw.gray400),
                              ),
                            ],
                          )
                        : TemplateArtwork(template: template, phone: product.type == reactAppType),
                  ),
                  // Hover overlay: Preview (when there is one) and Edit.
                  IgnorePointer(
                    ignoring: !(hover || kTouchUi),
                    child: AnimatedOpacity(
                      opacity: hover || kTouchUi ? 1 : 0,
                      duration: const Duration(milliseconds: 300),
                      child: DecoratedBox(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [Color(0xCC000000), Color(0x4D000000), Color(0x00000000)],
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (template.previewUrl.isNotEmpty) ...[
                              _OverlayButton(
                                label: 'Preview'.tr,
                                icon: LucideIcons.eye,
                                onTap: () => AppLinks.openExternal(template.previewUrl),
                              ),
                              const SizedBox(width: 10),
                            ],
                            _OverlayButton(label: 'Edit'.tr, icon: LucideIcons.squarePen, primary: true, onTap: onEdit),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Tooltip(
                      message: template.name,
                      child: Text(
                        template.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: twText(14, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        tag(categoryLabel(template.category)),
                        tag(template.uses == 1 ? 'Used once'.tr : 'Used {count} times'.trf({'count': template.uses})),
                      ],
                    ),
                    if (template.description.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        template.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: twText(12, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 19.5),
                      ),
                    ],
                    const Spacer(),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.only(top: 12),
                      decoration: BoxDecoration(
                        border: Border(top: BorderSide(color: dark ? AppColors.darkBorder : Tw.gray100)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              managerDate(template.createdAt),
                              style: twText(11, color: dark ? Tw.gray500 : Tw.gray400, lineHeight: 16),
                            ),
                          ),
                          Hoverable(
                            onTap: onDetails,
                            builder: (h) => Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: h ? (dark ? AppColors.darkPage : Tw.gray100) : null,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'Details'.tr,
                                style: twText(
                                  12,
                                  weight: FontWeight.w600,
                                  color: h ? (dark ? Tw.gray200 : Tw.gray800) : Tw.gray500,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Hoverable(
                            tooltip: 'Delete template'.tr,
                            onTap: onDelete,
                            builder: (h) => Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: h ? (dark ? Tw.red900.withValues(alpha: .3) : Tw.red50) : null,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                LucideIcons.trash2,
                                size: 16,
                                color: h ? (dark ? Tw.red400 : Tw.red600) : Tw.gray400,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OverlayButton extends StatelessWidget {
  const _OverlayButton({required this.label, required this.icon, required this.onTap, this.primary = false});

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) => Hoverable(
    onTap: onTap,
    builder: (hover) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: primary ? (hover ? Tw.primary700 : Tw.primary600) : Colors.white.withValues(alpha: hover ? 1 : .95),
        borderRadius: BorderRadius.circular(8),
        boxShadow: Tw.shadowLg,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: primary ? Colors.white : Tw.gray900),
          const SizedBox(width: 6),
          Text(
            label,
            style: twText(12, weight: FontWeight.w600, color: primary ? Colors.white : Tw.gray900),
          ),
        ],
      ),
    ),
  );
}

/// DeleteDialog. Pops with whether it worked and the message to show.
class _DeleteDialog extends ConsumerStatefulWidget {
  const _DeleteDialog({required this.template, required this.product});

  final ReactTemplate template;
  final TemplateProduct product;

  @override
  ConsumerState<_DeleteDialog> createState() => _DeleteDialogState();
}

class _DeleteDialogState extends ConsumerState<_DeleteDialog> {
  bool _busy = false;

  Future<void> _confirm() async {
    setState(() => _busy = true);
    WoxeloDialogBusy.of(context)?.value = true;
    ({bool ok, String message}) result;
    try {
      final message = await ref.read(templatesApiProvider).remove(widget.product, widget.template.slug);
      result = (ok: true, message: message ?? 'Template deleted.'.tr);
    } catch (e) {
      result = (
        ok: false,
        message: e is ApiException && e.message.isNotEmpty ? e.message : 'Could not delete this project.'.tr,
      );
    }
    if (!mounted) return;
    WoxeloDialogBusy.of(context)?.value = false;
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    Widget button(String label, {required bool danger, VoidCallback? onTap, bool busy = false}) => Expanded(
      child: Opacity(
        opacity: onTap == null ? (danger ? .6 : .5) : 1,
        child: Hoverable(
          onTap: onTap,
          builder: (hover) => Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: danger
                  ? (hover && onTap != null ? Tw.red700 : Tw.red600)
                  : (hover && onTap != null ? (dark ? AppColors.darkPage : Tw.gray50) : null),
              borderRadius: BorderRadius.circular(8),
              border: danger ? null : Border.all(color: dark ? AppColors.darkBorder : Tw.gray300),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (busy) ...[
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  ),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: twText(
                      16,
                      weight: FontWeight.w500,
                      color: danger ? Colors.white : (dark ? Tw.gray300 : Tw.gray700),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return Container(
      width: 448,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: dark ? AppColors.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
        boxShadow: Tw.shadow2xl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Delete template'.tr,
            style: twText(18, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900),
          ),
          const SizedBox(height: 8),
          Text('Are you sure you want to delete'.tr, style: twText(14, color: dark ? Tw.gray400 : Tw.gray600)),
          const SizedBox(height: 4),
          Text(
            widget.template.name,
            textAlign: TextAlign.center,
            style: twText(14, weight: FontWeight.w600, color: dark ? Tw.red400 : Tw.red600),
          ),
          const SizedBox(height: 16),
          Text('This action cannot be undone.'.tr, style: twText(12, color: Tw.gray500)),
          const SizedBox(height: 24),
          Row(
            children: [
              button('Cancel'.tr, danger: false, onTap: _busy ? null : () => Navigator.of(context).pop()),
              const SizedBox(width: 12),
              button(_busy ? 'Deleting...'.tr : 'Delete'.tr, danger: true, busy: _busy, onTap: _busy ? null : _confirm),
            ],
          ),
        ],
      ),
    );
  }
}
