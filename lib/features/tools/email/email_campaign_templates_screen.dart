import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/popover.dart';
import '../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, twText;
import '../../shell/page_frame.dart';
import 'email_html_view.dart';
import 'email_pages_api.dart';
import 'email_widgets.dart';
import 'template_preview_dialog.dart';

/// (EmailMarketing)/email-campaign-templates/page.jsx — the template gallery
/// behind "Use a template": a sticky bar with the multi-select "Email Type"
/// filter, Clear, search and the count, then the templates grouped by type
/// (four per group, "See all (n)" / "Show less"). Each card has a live HTML
/// thumbnail, a FREE badge, Preview (the full-screen preview) and Use, which
/// creates a campaign from the template and opens it in the email editor.
///
/// Serves `/email-campaign-templates`.
class EmailCampaignTemplatesScreen extends ConsumerStatefulWidget {
  const EmailCampaignTemplatesScreen({super.key});

  @override
  ConsumerState<EmailCampaignTemplatesScreen> createState() => _EmailCampaignTemplatesScreenState();
}

/// EMAIL_TYPES (the filter's labels, matching the partials).
const templateEmailTypes = [
  /*tr*/ 'Basic', /*tr*/ 'Welcome', /*tr*/ 'Announce', /*tr*/ 'Educate-inform', /*tr*/ 'Invite-to-event',
  /*tr*/ 'Seasonal', /*tr*/ 'Promotional', /*tr*/ 'Newsletter', /*tr*/ 'Thank You', /*tr*/ 'SMS',
];

const _itemsPerGroup = 4;

class _EmailCampaignTemplatesScreenState extends ConsumerState<EmailCampaignTemplatesScreen> {
  List<String> _selectedTypes = const [];
  final _search = TextEditingController();
  String _debouncedSearch = '';
  Timer? _debounce;
  List<EmailTemplate> _templates = const [];
  bool _loading = false;
  String? _error;
  final _usingId = ValueNotifier<String?>(null);
  bool _previewOpen = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    _debounce?.cancel();
    _usingId.dispose();
    super.dispose();
  }

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (!mounted || v == _debouncedSearch) return;
      _debouncedSearch = v;
      _load();
    });
  }

  void _setTypes(List<String> types) {
    setState(() => _selectedTypes = types);
    _load();
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await ref
          .read(emailPagesApiProvider)
          .fetchEmailCampaignTemplates(types: _selectedTypes, search: _debouncedSearch);
      if (!mounted || request != _request) return;
      setState(() => _templates = list);
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _error = e is ApiException && e.message.isNotEmpty ? e.message : 'Failed to load templates. Please try again.'.tr;
        _templates = const [];
      });
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  /// handleUseTemplate: the template's full HTML → a new campaign → its editor.
  Future<void> _use(EmailTemplate t) async {
    if (_usingId.value != null) return;
    _usingId.value = t.id;
    setState(() {});
    final api = ref.read(emailPagesApiProvider);
    try {
      final html = await api.fetchEmailTemplateSingle(t.partial, t.section);
      if (html.isEmpty) throw ApiException('Failed to fetch template HTML.'.tr);
      final slug = await api.createEmailCampaignFromTemplate(html);
      if (!mounted) return;
      if (_previewOpen) Navigator.of(context, rootNavigator: true).pop();
      await ref.read(emailLinkProvider)(context, '/email-editor/$slug');
    } on ApiException catch (e) {
      // The web only logs this; a silent no-op button is worse on desktop.
      if (mounted) showToast(context, e.message.isNotEmpty ? e.message : 'Failed to create campaign.'.tr, error: true);
    } finally {
      _usingId.value = null;
      if (mounted) setState(() {});
    }
  }

  Future<void> _preview(EmailTemplate t) async {
    _previewOpen = true;
    await showTemplatePreview(context, template: t, onUse: _use, usingId: _usingId);
    _previewOpen = false;
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final grouped = <String, List<EmailTemplate>>{};
    for (final t in _templates) {
      grouped.putIfAbsent(t.type.isEmpty ? /*tr*/ 'Other' : t.type, () => []).add(t);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _filterBar(dark),
      Expanded(
        child: PageFrame(children: [
          if (_loading)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 96),
              child: Column(children: [
                const SpinIcon(size: 32, color: Tw.primary600),
                const SizedBox(height: 16),
                Text('Loading templates...'.tr, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
              ]),
            )
          else if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 96),
              child: Column(children: [
                Text(_error!, style: twText(16, color: dark ? Tw.red400 : Tw.red500)),
                const SizedBox(height: 16),
                Hoverable(
                  onTap: _load,
                  builder: (hover) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    decoration: BoxDecoration(
                      color: hover ? (dark ? Tw.gray700 : Tw.gray200) : (dark ? Tw.gray800 : Tw.gray100),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text('Retry'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.gray200 : Tw.gray700)),
                  ),
                ),
              ]),
            )
          else if (_templates.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 96),
              child: Column(children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: dark ? Tw.gray800 : Tw.gray100,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(LucideIcons.monitor, size: 32, color: dark ? Tw.gray500 : Tw.gray400),
                ),
                const SizedBox(height: 16),
                Text('No templates found'.tr,
                    style: twText(18, weight: FontWeight.w600, color: dark ? Tw.gray300 : Tw.gray700)),
                const SizedBox(height: 8),
                Text(
                    _selectedTypes.isNotEmpty || _debouncedSearch.isNotEmpty
                        ? 'Try adjusting your filters or search term.'.tr
                        : 'Email templates will appear here once loaded.'.tr,
                    style: twText(14, color: dark ? Tw.gray500 : Tw.gray400)),
              ]),
            )
          else ...[
            const SizedBox(height: 8),
            for (final e in grouped.entries)
              _TemplateGroup(
                key: ValueKey(e.key),
                title: e.key.tr,
                templates: e.value,
                onPreview: _preview,
                onUse: _use,
                usingId: _usingId.value,
              ),
          ],
        ]),
      ),
    ]);
  }

  Widget _filterBar(bool dark) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF030712) : Tw.white,
          border: Border(bottom: BorderSide(color: dark ? Tw.gray800 : Tw.gray200)),
        ),
        child: Row(children: [
          Text('Email Type:'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.gray400 : Tw.gray500)),
          const SizedBox(width: 12),
          _TypeFilterDropdown(selected: _selectedTypes, onChanged: _setTypes),
          if (_selectedTypes.isNotEmpty) ...[
            const SizedBox(width: 12),
            Hoverable(
              onTap: () => _setTypes(const []),
              builder: (hover) => Text('Clear'.tr,
                  style: twText(12,
                      color: hover ? (dark ? Tw.gray300 : Tw.gray600) : Tw.gray400,
                      decoration: TextDecoration.underline)),
            ),
          ],
          const Spacer(),
          SizedBox(
            width: 224,
            child: _SearchField(controller: _search, onChanged: _onSearch),
          ),
          if (_templates.isNotEmpty) ...[
            const SizedBox(width: 16),
            Text('{count} templates'.trf({'count': NumberFormat.decimalPattern('en_US').format(_templates.length)}),
                style: twText(14, weight: FontWeight.w700, color: dark ? Tw.gray200 : Tw.gray700)),
          ],
        ]),
      );
}

class _SearchField extends StatefulWidget {
  const _SearchField({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: dark ? Tw.gray800 : Tw.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _focus.hasFocus ? Colors.transparent : (dark ? Tw.gray700 : Tw.gray200)),
        boxShadow: _focus.hasFocus ? const [BoxShadow(color: Tw.primary500, spreadRadius: 2)] : null,
      ),
      child: Row(children: [
        const Icon(LucideIcons.search, size: 16, color: Tw.gray400),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: widget.controller,
            focusNode: _focus,
            onChanged: widget.onChanged,
            style: twText(14, color: dark ? Tw.gray100 : Tw.gray800),
            cursorColor: dark ? Tw.white : Tw.gray900,
            decoration: InputDecoration(
              isCollapsed: true, contentPadding: EdgeInsets.zero,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              hintText: 'Search templates...'.tr,
              hintStyle: twText(14, color: Tw.gray400),
            ),
          ),
        ),
      ]),
    );
  }
}

/// TypeFilterDropdown: "All types" / the one type / "N selected", a
/// checkbox list that stays open while toggling.
class _TypeFilterDropdown extends StatefulWidget {
  const _TypeFilterDropdown({required this.selected, required this.onChanged});

  final List<String> selected;
  final ValueChanged<List<String>> onChanged;

  @override
  State<_TypeFilterDropdown> createState() => _TypeFilterDropdownState();
}

class _TypeFilterDropdownState extends State<_TypeFilterDropdown> {
  final _popover = GlobalKey<PopoverState>();
  bool _open = false;

  void _toggle(String type) => widget.onChanged(
      widget.selected.contains(type) ? widget.selected.where((t) => t != type).toList() : [...widget.selected, type]);

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final sel = widget.selected;
    final label = sel.isEmpty ? 'All types'.tr : (sel.length == 1 ? sel.first.tr : '{count} selected'.trf({'count': sel.length}));
    return Popover(
      key: _popover,
      onOpenChanged: (o) => setState(() => _open = o),
      anchor: (context, toggle, open) => Hoverable(
        onTap: toggle,
        builder: (hover) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: dark ? Tw.gray800 : Tw.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: hover ? Tw.primary400 : (dark ? Tw.gray700 : Tw.gray200)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.primary400 : Tw.primary600)),
            const SizedBox(width: 8),
            Icon(_open ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                size: 16, color: dark ? Tw.primary400 : Tw.primary600),
          ]),
        ),
      ),
      panel: (context, close) => PopoverCard(
        width: 208,
        padding: EdgeInsets.zero,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final type in templateEmailTypes)
            Hoverable(
              onTap: () => _toggle(type),
              builder: (hover) {
                final checked = sel.contains(type);
                return Container(
                  color: hover ? (dark ? Tw.gray800 : Tw.gray50) : null,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(children: [
                    Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: checked ? Tw.primary600 : null,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: checked ? Tw.primary600 : (dark ? Tw.gray600 : Tw.gray300)),
                      ),
                      child: checked ? const Icon(LucideIcons.check, size: 12, color: Tw.white) : null,
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text(type.tr, style: twText(14, color: dark ? Tw.gray200 : Tw.gray700))),
                  ]),
                );
              },
            ),
        ]),
      ),
    );
  }
}

class _TemplateGroup extends StatefulWidget {
  const _TemplateGroup({
    super.key,
    required this.title,
    required this.templates,
    required this.onPreview,
    required this.onUse,
    required this.usingId,
  });

  final String title;
  final List<EmailTemplate> templates;
  final ValueChanged<EmailTemplate> onPreview;
  final ValueChanged<EmailTemplate> onUse;
  final String? usingId;

  @override
  State<_TemplateGroup> createState() => _TemplateGroupState();
}

class _TemplateGroupState extends State<_TemplateGroup> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final all = widget.templates;
    final visible = _expanded ? all : all.take(_itemsPerGroup).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 48),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text(widget.title, style: twText(20, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
          ),
          if (all.length > _itemsPerGroup)
            Hoverable(
              onTap: () => setState(() => _expanded = !_expanded),
              builder: (hover) => Text(_expanded ? 'Show less'.tr : 'See all ({count})'.trf({'count': all.length}),
                  style: twText(14,
                      weight: FontWeight.w600,
                      color: dark ? Tw.primary400 : Tw.primary600,
                      decoration: hover ? TextDecoration.underline : null)),
            ),
        ]),
        const SizedBox(height: 20),
        LayoutBuilder(builder: (context, box) {
          final cols = box.maxWidth >= 1024 ? 4 : (box.maxWidth >= 640 ? 2 : 1);
          final rows = <Widget>[];
          for (var i = 0; i < visible.length; i += cols) {
            if (rows.isNotEmpty) rows.add(const SizedBox(height: 24));
            rows.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (var c = 0; c < cols; c++) ...[
                if (c > 0) const SizedBox(width: 24),
                Expanded(
                  child: i + c < visible.length
                      ? _TemplateCard(
                          template: visible[i + c],
                          onPreview: widget.onPreview,
                          onUse: widget.onUse,
                          using: widget.usingId == visible[i + c].id,
                        )
                      : const SizedBox(),
                ),
              ],
            ]));
          }
          return Column(children: rows);
        }),
      ]),
    );
  }
}

class _TemplateCard extends StatefulWidget {
  const _TemplateCard({required this.template, required this.onPreview, required this.onUse, required this.using});

  final EmailTemplate template;
  final ValueChanged<EmailTemplate> onPreview;
  final ValueChanged<EmailTemplate> onUse;
  final bool using;

  @override
  State<_TemplateCard> createState() => _TemplateCardState();
}

class _TemplateCardState extends State<_TemplateCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final t = widget.template;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: dark ? Tw.gray900 : Tw.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
              color: _hover ? (dark ? Tw.gray600 : Tw.gray300) : (dark ? Tw.gray700 : Tw.gray200)),
          boxShadow: _hover ? Tw.shadowXl : null,
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AspectRatio(
            aspectRatio: 1,
            child: Stack(fit: StackFit.expand, children: [
              ColoredBox(
                color: dark ? Tw.gray800 : Tw.gray50,
                child: t.image != null
                    ? AnimatedScale(
                        duration: const Duration(milliseconds: 500),
                        scale: _hover ? 1.05 : 1,
                        child: Image.network(t.image!,
                            fit: BoxFit.cover,
                            alignment: Alignment.topCenter,
                            errorBuilder: (_, _, _) => const SizedBox()),
                      )
                    : t.htmlContent.isEmpty
                        ? Center(child: Icon(LucideIcons.monitor, size: 40, color: dark ? Tw.gray600 : Tw.gray300))
                        : EmailHtmlThumbnail(html: t.htmlContent),
              ),
              Positioned(
                top: 12,
                right: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: tw(Tw.emerald500, .9),
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: Tw.shadow,
                  ),
                  child: Text('FREE'.tr,
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Tw.white)),
                ),
              ),
              AnimatedOpacity(
                duration: const Duration(milliseconds: 300),
                opacity: _hover || kTouchUi ? 1 : 0,
                child: ColoredBox(
                  color: const Color(0x66000000),
                  child: Center(
                    child: Hoverable(
                      onTap: () => widget.onPreview(t),
                      builder: (hover) => AnimatedScale(
                        duration: const Duration(milliseconds: 150),
                        scale: hover ? 1.05 : 1,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                          decoration: BoxDecoration(
                            color: hover ? Tw.gray100 : Tw.white,
                            borderRadius: BorderRadius.circular(8),
                            boxShadow: Tw.shadowLg,
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            const Icon(LucideIcons.eye, size: 16, color: Tw.gray900),
                            const SizedBox(width: 8),
                            Text('Preview'.tr, style: twText(14, weight: FontWeight.w600, color: Tw.gray900)),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(children: [
              Expanded(
                child: Text(t.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: twText(14, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
              ),
              const SizedBox(width: 12),
              Opacity(
                opacity: widget.using ? .5 : 1,
                child: Hoverable(
                  tooltip: 'Use {name}'.trf({'name': t.name}),
                  onTap: widget.using ? null : () => widget.onUse(t),
                  builder: (hover) => AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: hover && !widget.using ? Tw.primary700 : Tw.primary600,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (widget.using)
                        const SpinIcon(size: 12, color: Tw.white)
                      else
                        const Icon(LucideIcons.arrowRight, size: 12, color: Tw.white),
                      const SizedBox(width: 6),
                      Text('Use'.tr, style: twText(12, weight: FontWeight.w600, color: Tw.white)),
                    ]),
                  ),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
