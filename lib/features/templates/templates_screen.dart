import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../home/catalog/catalog_section.dart' show ReactTemplateGallery, TemplateSort;
import '../projects/widgets/react_project_card.dart'
    show Tw, TwButton, TwSelect, showNewTemplateDialog, templateProduct, templateProducts, twText;
import '../shell/page_frame.dart';

/// (Templates)/templates/page.jsx: the React templates gallery for websites,
/// mobile apps and sales funnels — the same gallery as Home's Templates tab,
/// with a product switch, search and sort. `/templates?type=react_app` opens
/// on that product's templates.
class TemplatesScreen extends StatefulWidget {
  const TemplatesScreen({super.key, this.initialType});

  final String? initialType;

  @override
  State<TemplatesScreen> createState() => _TemplatesScreenState();
}

class _TemplatesScreenState extends State<TemplatesScreen> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  TemplateSort _sort = TemplateSort.newest;
  late String _type = templateProduct(widget.initialType).type;

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
    _searchFocus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final product = templateProduct(_type);
    final focused = _searchFocus.hasFocus;
    final sm = MediaQuery.sizeOf(context).width >= 640;

    final search = Container(
      height: 36,
      decoration: BoxDecoration(
        color: dark ? Tw.gray800 : Tw.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: focused ? Tw.primary500 : (dark ? Tw.gray700 : Tw.gray200), width: focused ? 2 : 1),
      ),
      child: Row(children: [
        const SizedBox(width: 12),
        const Icon(LucideIcons.search, size: 16, color: Tw.gray400),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: _search,
            focusNode: _searchFocus,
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
      ]),
    );

    return PageFrame(children: [
      Text('Templates'.tr,
          style: twText(24, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900, lineHeight: 32)
              .copyWith(letterSpacing: -.6)),
      const SizedBox(height: 4),
      Text('Start from a website, mobile app or sales funnel someone already built, then make it yours.'.tr,
          style: twText(14, color: dark ? Tw.gray400 : Tw.gray600)),
      const SizedBox(height: 24),
      PhoneStack(phoneStretch: true, gap: 12, children: [
        // min-w-52 flex-1 sm:max-w-md
        Flexible(
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: 208, maxWidth: sm ? 448 : double.infinity),
            child: search,
          ),
        ),
        const Spacer(),
        const SizedBox(width: 12),
        SizedBox(
          width: 180,
          child: TwSelect(
            value: _sort.name,
            options: [for (final s in TemplateSort.values) s.name],
            labelOf: (v) => TemplateSort.values.byName(v).label,
            onChanged: (v) => setState(() => _sort = TemplateSort.values.byName(v)),
          ),
        ),
      ]),
      const SizedBox(height: 16),
      // The gallery's own bar: product switch and "Build a … template".
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 12,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: _ProductSwitch(type: _type, onPick: (t) => setState(() => _type = t)),
          ),
          TwButton(
            onTap: () => showNewTemplateDialog(context, product.type),
            height: 36,
            color: dark ? Tw.gray800 : Tw.white,
            hoverColor: dark ? Tw.gray700 : Tw.gray50,
            border: dark ? Tw.gray700 : Tw.gray200,
            shadow: Tw.shadowSm,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(LucideIcons.plus, size: 16, color: dark ? Tw.white : Tw.gray900),
              const SizedBox(width: 4),
              Flexible(child: Text('Build a {noun} template'.trf({'noun': product.noun.tr}),
                  style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900))),
            ]),
          ),
        ],
      ),
      const SizedBox(height: 16),
      ReactTemplateGallery(type: _type, search: _search.text, sort: _sort, fixed: false),
      const SizedBox(height: 32),
    ]);
  }
}

class _ProductSwitch extends StatelessWidget {
  const _ProductSwitch({required this.type, required this.onPick});

  final String type;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark ? Tw.gray800 : Tw.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: dark ? Tw.gray700 : Tw.gray200),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (final p in templateProducts)
          Semantics(
            button: true,
            selected: p.type == type,
            child: Hoverable(
              onTap: () => onPick(p.type),
              builder: (hover) {
                final on = p.type == type;
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  color: on
                      ? (dark ? Tw.primary900.withValues(alpha: .3) : Tw.primary50)
                      : (hover ? (dark ? Tw.gray700 : Tw.gray50) : null),
                  child: Text(p.label.tr,
                      style: twText(14,
                          weight: on ? FontWeight.w600 : FontWeight.w500,
                          color: on ? (dark ? Tw.primary300 : Tw.primary700) : (dark ? Tw.gray300 : Tw.gray600))),
                );
              },
            ),
          ),
      ]),
    );
  }
}
