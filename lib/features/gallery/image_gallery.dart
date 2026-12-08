// (components)/ImageGallery.jsx — ImageUploadModal, the "Image Library"
// overlay the content forms open to pick, upload or edit an image.
import 'dart:async';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_exception.dart';
import '../../core/widgets/form_widgets.dart' show showToast;
import '../../core/widgets/hoverable.dart';
import '../../core/widgets/pagination.dart';
import '../../core/widgets/popover.dart';
import '../projects/widgets/react_project_card.dart' show Tw, twText, SpinIcon;
import 'gallery_api.dart';
import 'gallery_ui.dart';
import 'image_editors.dart';

export 'image_editors.dart' show ImageProperties;

/// What ImageUploadModal hands to `onUpload`: `{ url, alt, source }`.
class GalleryImage {
  const GalleryImage({required this.url, this.alt = '', this.source = 'gallery'});

  final String url;
  final String alt;

  /// 'gallery' | 'pexels' | 'upload' | 'url'.
  final String source;
}

/// The full-editor result: the Image Properties step's settings ride along
/// (`{ url, alt, width, height, align, objectFit, borderRadius, caption,
/// linkUrl, lazy }` on the web). Still a [GalleryImage].
class GalleryImageWithProperties extends GalleryImage {
  const GalleryImageWithProperties({
    required super.url,
    super.alt,
    super.source,
    required this.properties,
  });

  final ImageProperties properties;
}

/// Opens the media library. Resolves to the chosen image, or null if closed.
///
/// [directSelect] skips the Image Properties step and resolves with the
/// picked (or freshly uploaded) image straight away — for callers that only
/// need the hosted URL. [currentProperties] pre-fills that step (the web's
/// `editMode` + `currentImageData`).
Future<GalleryImage?> showImageGallery(
  BuildContext context, {
  bool directSelect = false,
  ImageProperties? currentProperties,
}) =>
    showGalleryOverlay<GalleryImage>(
      context,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      builder: (_) => ImageUploadModal(directSelect: directSelect, currentProperties: currentProperties),
    );

const _myImagesPerPage = 20;
// Values double as logic keys (English); translated where drawn.
const _mediaTypes = [/*tr*/ 'Photos', /*tr*/ 'Videos'];
const _orientations = [/*tr*/ 'All Orientations', /*tr*/ 'Horizontal', /*tr*/ 'Vertical', /*tr*/ 'Square'];
const _pexelsOrientation = {'Horizontal': 'landscape', 'Vertical': 'portrait', 'Square': 'square'};

bool _isUrl(String v) => RegExp(r'^https?:\/\/.+', caseSensitive: false).hasMatch(v.trim());

class ImageUploadModal extends ConsumerStatefulWidget {
  const ImageUploadModal({super.key, this.directSelect = false, this.currentProperties});

  final bool directSelect;
  final ImageProperties? currentProperties;

  @override
  ConsumerState<ImageUploadModal> createState() => _ImageUploadModalState();
}

class _ImageUploadModalState extends ConsumerState<ImageUploadModal> with AspectAware {
  String _tab = 'search';
  final _query = TextEditingController();
  String _mediaType = 'Photos';
  String _orientation = 'All Orientations';
  List<MediaItem> _myImages = const [];
  GalleryPagination _pagination = const GalleryPagination(perPage: _myImagesPerPage);
  bool _loadingMy = false;
  List<MediaItem> _results = const [];
  bool _searching = false;
  String? _searchError;
  bool _dragActive = false;
  int? _progress;
  final List<MediaItem> _pasted = [];
  int _pasteSeq = 0;

  GalleryApi get _api => ref.read(galleryApiProvider);

  @override
  void initState() {
    super.initState();
    _fetchMyImages();
    _search('high resolution landscape');
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  // ── My Images ─────────────────────────────────────────────
  Future<List<MediaItem>> _fetchMyImages([int page = 1]) async {
    setState(() => _loadingMy = true);
    try {
      final result = await _api.fetchGallery(type: 'image', page: page, perPage: _myImagesPerPage);
      final mapped = [for (final i in result.items) i.copyWith(alt: i.name, source: 'gallery')];
      if (mounted) {
        setState(() {
          _myImages = mapped;
          _pagination = result.pagination;
        });
      }
      return mapped;
    } catch (e) {
      if (mounted) showToast(context, e is ApiException ? e.message : 'Could not load your images'.tr, error: true);
    } finally {
      if (mounted) setState(() => _loadingMy = false);
    }
    return const [];
  }

  // ── Pexels search ─────────────────────────────────────────
  Future<void> _search([String? q]) async {
    final query = q ?? _query.text;
    if (query.trim().isEmpty) {
      setState(() => _searchError = 'Please enter a search term'.tr);
      return;
    }
    setState(() {
      _searching = true;
      _searchError = null;
      _tab = 'search';
    });
    try {
      final results = await _api.searchPexels(
        query: query,
        videos: _mediaType == 'Videos',
        perPage: 100,
        orientation: _pexelsOrientation[_orientation],
      );
      if (!mounted) return;
      setState(() {
        _results = results;
        if (results.isEmpty) _searchError = 'No results found. Try different search terms.'.tr;
      });
    } catch (e) {
      if (mounted) setState(() => _searchError = e is GalleryError ? e.message : 'Failed to search. Please try again.'.tr);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _commitInput() {
    final value = _query.text.trim();
    if (value.isEmpty) return;
    if (_isUrl(value)) {
      setState(() {
        _pasted.insert(
          0,
          MediaItem(
            id: 'pasted-${DateTime.now().millisecondsSinceEpoch}-${_pasteSeq++}',
            url: value,
            thumbnail: value,
            alt: 'Pasted image',
            source: 'url',
            isPasted: true,
          ),
        );
        _query.clear();
        _tab = 'search';
      });
    } else {
      _search(value);
    }
  }

  // ── File upload ───────────────────────────────────────────
  Future<void> _browse() async {
    final file = await FilePicker.pickFile(type: FileType.image);
    if (file == null) return;
    final path = file.path;
    if (path == null) return;
    await _handleFile(path, file.name, await file.length());
  }

  Future<void> _handleFile(String path, String name, int? size) async {
    if (!isImageFile(name)) {
      showToast(context, 'Please upload images only (JPG, PNG, GIF)'.tr, error: true);
      return;
    }
    if ((size ?? 0) > 5 * 1024 * 1024) {
      showToast(context, 'File size must be less than 5MB'.tr, error: true);
      return;
    }
    setState(() => _progress = 0);
    try {
      final data = await _api.upload(
        UploadSource.path(path, name, size: size),
        type: 'image',
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );
      if (!mounted) return;
      if (data is Map && data['success'] == false) {
        setState(() => _progress = null);
        final failed = 'Failed to upload file'.tr;
        showToast(context, '${data['message'] ?? failed}', error: true);
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (!mounted) return;
      setState(() => _progress = null);
      final images = await _fetchMyImages();
      if (!mounted) return;
      setState(() => _tab = 'my-images');
      if (!widget.directSelect) return;
      MediaItem? uploaded;
      for (final img in images) {
        if (img.name == name) {
          uploaded = img;
          break;
        }
      }
      uploaded ??= images.isEmpty
          ? null
          : images.reduce((a, b) => (num.tryParse('${b.id}') ?? 0) > (num.tryParse('${a.id}') ?? 0) ? b : a);
      if (uploaded != null && uploaded.url.isNotEmpty) {
        Navigator.of(context).pop(GalleryImage(url: uploaded.url, alt: uploaded.alt, source: 'gallery'));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _progress = null);
      showToast(context, e is ApiException ? e.message : 'Failed to upload file'.tr, error: true);
    }
  }

  // ── Select / edit / delete ────────────────────────────────
  Future<void> _select(MediaItem image) async {
    final source = image.source ?? 'gallery';
    if (widget.directSelect) {
      Navigator.of(context).pop(GalleryImage(url: image.url, alt: image.alt, source: source));
      return;
    }
    final props = await showImageProperties(context, image, existing: widget.currentProperties);
    if (props == null || !mounted) return;
    Navigator.of(context).pop(GalleryImageWithProperties(url: props.url, alt: props.alt, source: source, properties: props));
  }

  Future<void> _delete(MediaItem image) async {
    try {
      await _api.delete(image.id);
    } catch (_) {}
    final wasLast = _myImages.length == 1;
    final current = _pagination.currentPage;
    _fetchMyImages(wasLast && current > 1 ? current - 1 : current);
  }

  Future<void> _copyLink(String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) showToast(context, 'Link copied!'.tr);
  }

  Future<void> _edited(bool saved) async {
    if (!saved || !mounted) return;
    _fetchMyImages();
    setState(() => _tab = 'my-images');
  }

  // ── Build ─────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final g = G.of(context);
    final size = MediaQuery.sizeOf(context);
    return Container(
      constraints: const BoxConstraints(maxWidth: 1280),
      height: size.height * .9,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: g.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: g.border),
        boxShadow: Tw.shadow2xl,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        GradientHeader(
          icon: LucideIcons.image,
          iconSize: 24,
          iconBox: true,
          iconBoxAlpha: .2,
          iconBoxPadding: 8,
          title: 'Image Library'.tr,
          titleSize: 24,
          subtitle: 'Click any image to configure and insert'.tr,
          subtitleSize: 14,
          subtitleOpacity: .9,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          closeSize: 24,
          closePadding: 8,
          onClose: () => Navigator.of(context).pop(),
        ),
        _searchBar(g),
        _tabs(g),
        Expanded(
          child: Container(
            color: g.bg,
            child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: _content(g)),
          ),
        ),
      ]),
    );
  }

  Widget _searchBar(G g) {
    final isUrl = _isUrl(_query.text);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      decoration: BoxDecoration(color: g.bg, border: Border(bottom: BorderSide(color: g.border))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: GallerySearchInput(
              controller: _query,
              hint: 'Search photos or paste an image URL…'.tr,
              icon: isUrl ? LucideIcons.link : LucideIcons.search,
              iconColor: isUrl ? Tw.primary500 : g.text,
              textColor: G.darkBold,
              fill: g.card,
              ring: Tw.primary400,
              onChanged: (_) => setState(() {}),
              onSubmitted: _commitInput,
              trailing: isUrl
                  ? Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: g.primaryTint, borderRadius: BorderRadius.circular(999)),
                      child: Text('URL detected'.tr, style: twText(12, weight: FontWeight.w500, color: Tw.primary600)),
                    )
                  : null,
            ),
          ),
          const SizedBox(width: 12),
          PrimaryButton(
            label: isUrl ? 'Add URL'.tr : 'Search'.tr,
            leading: _searching
                ? const SpinIcon(size: 20, color: Colors.white)
                : Icon(isUrl ? LucideIcons.link : LucideIcons.search, size: 20, color: Colors.white),
            fontSize: 16,
            weight: FontWeight.w500,
            disabledOpacity: .5,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 11),
            onTap: _searching ? null : _commitInput,
          ),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Filters:'.tr, style: twText(14, weight: FontWeight.w500, color: g.text)),
          _ModalFilter(
            value: _mediaType,
            options: _mediaTypes,
            minWidth: 150,
            onChanged: (v) => setState(() => _mediaType = v),
          ),
          _ModalFilter(
            value: _orientation,
            options: _orientations,
            minWidth: 180,
            onChanged: (v) => setState(() => _orientation = v),
          ),
        ]),
        if (_searchError != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
                color: g.bg, borderRadius: BorderRadius.circular(8), border: Border.all(color: g.border)),
            child: Text(_searchError!, style: twText(14, color: G.accentPink)),
          ),
        ],
      ]),
    );
  }

  List<MediaItem> get _allResults => [..._pasted, ..._results];

  Widget _tabs(G g) {
    final tabs = [
      ('search', LucideIcons.search, 'Search Results'.tr, _allResults.length),
      ('my-images', LucideIcons.image, 'My Images'.tr, _pagination.total),
      ('upload', LucideIcons.upload, 'Upload'.tr, 0),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(color: g.card, border: Border(bottom: BorderSide(color: g.border))),
      child: Row(children: [
        for (final (id, icon, label, count) in tabs) ...[
          if (id != 'search') const SizedBox(width: 24),
          Hoverable(
            onTap: () => setState(() => _tab = id),
            builder: (hover) {
              final active = _tab == id;
              final fg = active ? Tw.primary600 : (hover ? G.darkBold : g.text);
              return AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: active ? Tw.primary600 : Colors.transparent, width: 2)),
                ),
                child: Row(children: [
                  Icon(icon, size: 16, color: fg),
                  const SizedBox(width: 8),
                  Text(label, style: twText(14, weight: FontWeight.w500, color: fg)),
                  if (count > 0) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: g.primaryTint, borderRadius: BorderRadius.circular(999)),
                      child: Text('$count', style: twText(12, color: Tw.primary600)),
                    ),
                  ],
                ]),
              );
            },
          ),
        ],
      ]),
    );
  }

  Widget _empty(G g, IconData icon, String title, String body, {Widget? action}) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 400),
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 64, color: g.border),
            const SizedBox(height: 16),
            Text(title, style: twText(20, weight: FontWeight.w600, color: G.darkBold)),
            const SizedBox(height: 8),
            Text(body, style: twText(16, color: g.text)),
            if (action != null) ...[const SizedBox(height: 24), action],
          ]),
        ),
      );

  ImageCard _card(MediaItem item, {bool deletable = false}) => ImageCard(
        key: ValueKey('${item.source}-${item.id}'),
        image: item,
        onSelect: _select,
        onCrop: (i) async => _edited(await showCrop(context, i)),
        onBgRemove: (i) async => _edited(await showBgRemoval(context, i)),
        onCopyLink: _copyLink,
        onDelete: deletable ? _delete : null,
      );

  Widget _content(G g) {
    switch (_tab) {
      case 'search':
        if (_searching) return CenteredSpinner(size: 48, label: 'Searching…'.tr, labelColor: g.text);
        final all = _allResults;
        if (all.isEmpty) {
          return _empty(g, LucideIcons.search, 'Start Your Search'.tr, 'Search photos or paste an image URL'.tr);
        }
        return MasonryColumns(
          count: all.length,
          columns: responsiveColumns(context, md: 3, lg: 4),
          extra: 2,
          heightOf: (i, w) => w / aspectFor(all[i].thumbnail.isNotEmpty ? all[i].thumbnail : all[i].url, known: all[i].aspect),
          itemBuilder: (_, i) => _card(all[i]),
        );
      case 'my-images':
        if (_loadingMy) return const CenteredSpinner();
        if (_myImages.isEmpty) {
          return _empty(
            g,
            LucideIcons.image,
            'No Images Yet'.tr,
            'Upload your first image to get started'.tr,
            action: PrimaryButton(
              label: 'Upload Images'.tr,
              icon: LucideIcons.upload,
              iconSize: 20,
              fontSize: 16,
              weight: FontWeight.w500,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              onTap: () => setState(() => _tab = 'upload'),
            ),
          );
        }
        final cols = responsiveColumns(context, md: 3, lg: 4);
        return Column(children: [
          for (var r = 0; r < _myImages.length; r += cols) ...[
            if (r > 0) const SizedBox(height: 16),
            Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              for (var c = 0; c < cols; c++) ...[
                if (c > 0) const SizedBox(width: 16),
                Expanded(child: r + c < _myImages.length ? _card(_myImages[r + c], deletable: true) : const SizedBox()),
              ],
            ]),
          ],
          Pagination(
            page: _pagination.currentPage,
            lastPage: _pagination.lastPage,
            onChange: _fetchMyImages,
            disabled: _loadingMy,
            primaryAccent: true,
            topMargin: 32,
          ),
        ]);
      default:
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 672),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (_progress != null) ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                      color: g.card, borderRadius: BorderRadius.circular(8), border: Border.all(color: g.border)),
                  child: Column(children: [
                    Row(children: [
                      Expanded(child: Text('Uploading…'.tr, style: twText(14, color: g.text))),
                      Text('$_progress%', style: twText(14, weight: FontWeight.w600, color: Tw.primary600)),
                    ]),
                    const SizedBox(height: 8),
                    ProgressBar(percent: _progress!, track: g.border),
                  ]),
                ),
                const SizedBox(height: 24),
              ],
              DropTarget(
                enable: ModalRoute.isCurrentOf(context) ?? true,
                onDragEntered: (_) => setState(() => _dragActive = true),
                onDragExited: (_) => setState(() => _dragActive = false),
                onDragDone: (detail) async {
                  setState(() => _dragActive = false);
                  if (detail.files.isEmpty) return;
                  final f = detail.files.first;
                  await _handleFile(f.path, f.name, await f.length());
                },
                child: UploadDropZone(
                  active: _dragActive,
                  onTap: _browse,
                  title: 'Drop image here or click to upload'.tr,
                  subtitle: 'JPG, PNG, GIF • Max 5MB'.tr,
                ),
              ),
            ]),
          ),
        );
    }
  }
}

/// The modal's drop zone (`border-2 border-dashed rounded-2xl p-16`).
class UploadDropZone extends StatelessWidget {
  const UploadDropZone({
    super.key,
    required this.active,
    required this.onTap,
    required this.title,
    required this.subtitle,
  });

  final bool active;
  final VoidCallback onTap;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final g = G.of(context);
    return Hoverable(
      onTap: onTap,
      builder: (hover) => AnimatedScale(
        scale: active ? 1.05 : 1,
        duration: const Duration(milliseconds: 150),
        child: DashedBox(
          color: active ? Tw.primary600 : (hover ? Tw.primary400 : g.border),
          fill: active ? g.primaryTint : g.card,
          child: Padding(
            padding: const EdgeInsets.all(64),
            child: Column(children: [
              const Icon(LucideIcons.upload, size: 64, color: Tw.primary600),
              const SizedBox(height: 16),
              Text(title, textAlign: TextAlign.center, style: twText(20, weight: FontWeight.w700, color: G.darkBold)),
              const SizedBox(height: 8),
              Text(subtitle, textAlign: TextAlign.center, style: twText(16, color: g.text)),
              const SizedBox(height: 24),
              PrimaryButton(
                label: 'Browse File'.tr,
                icon: LucideIcons.upload,
                iconSize: 20,
                fontSize: 16,
                weight: FontWeight.w500,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                onTap: onTap,
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The modal search input: left icon, optional right badge, focus ring.
class GallerySearchInput extends StatefulWidget {
  const GallerySearchInput({
    super.key,
    required this.controller,
    required this.hint,
    required this.icon,
    required this.iconColor,
    required this.textColor,
    required this.fill,
    required this.ring,
    required this.onSubmitted,
    this.onChanged,
    this.trailing,
    this.height = 46,
    this.iconLeft = 12,
    this.textLeft = 40,
    this.hintColor,
    this.shadow,
  });

  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final Color iconColor;
  final Color textColor;
  final Color fill;
  final Color ring;
  final VoidCallback onSubmitted;
  final ValueChanged<String>? onChanged;
  final Widget? trailing;
  final double height;
  final double iconLeft;
  final double textLeft;
  final Color? hintColor;
  final List<BoxShadow>? shadow;

  @override
  State<GallerySearchInput> createState() => _GallerySearchInputState();
}

class _GallerySearchInputState extends State<GallerySearchInput> {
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
    final g = G.of(context);
    final focused = _focus.hasFocus;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      height: widget.height,
      decoration: BoxDecoration(
        color: widget.fill,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: g.border),
        boxShadow: [
          ...?widget.shadow,
          if (focused) BoxShadow(color: widget.ring, spreadRadius: 2),
        ],
      ),
      child: Row(children: [
        SizedBox(width: widget.iconLeft),
        Icon(widget.icon, size: 20, color: widget.iconColor),
        SizedBox(width: widget.textLeft - widget.iconLeft - 20),
        Expanded(
          child: TextField(
            controller: widget.controller,
            focusNode: _focus,
            onChanged: widget.onChanged,
            onSubmitted: (_) => widget.onSubmitted(),
            cursorColor: Tw.primary600,
            style: twText(16, color: widget.textColor),
            decoration: InputDecoration(
              isCollapsed: true, contentPadding: EdgeInsets.zero,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              hintText: widget.hint,
              hintStyle: twText(16, color: widget.hintColor ?? g.text),
            ),
          ),
        ),
        if (widget.trailing != null) ...[const SizedBox(width: 8), widget.trailing!],
        const SizedBox(width: 12),
      ]),
    );
  }
}

/// The modal's filter dropdowns (Photos/Videos, orientation).
class _ModalFilter extends StatelessWidget {
  const _ModalFilter({required this.value, required this.options, required this.onChanged, required this.minWidth});

  final String value;
  final List<String> options;
  final ValueChanged<String> onChanged;
  final double minWidth;

  @override
  Widget build(BuildContext context) {
    final g = G.of(context);
    return Popover(
      offset: const Offset(0, 4),
      anchor: (context, toggle, open) => Hoverable(
        onTap: toggle,
        builder: (hover) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: g.card,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: hover ? Tw.primary400 : g.border),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(value.tr, style: twText(14, color: G.darkBold)),
            const SizedBox(width: 8),
            AnimatedRotation(
              turns: open ? .5 : 0,
              duration: const Duration(milliseconds: 150),
              child: const Icon(LucideIcons.chevronDown, size: 16, color: G.darkBold),
            ),
          ]),
        ),
      ),
      panel: (context, close) => ConstrainedBox(
        constraints: BoxConstraints(minWidth: minWidth),
        child: IntrinsicWidth(
          child: PopoverCard(
            radius: 8,
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final o in options)
                Hoverable(
                  onTap: () {
                    onChanged(o);
                    close();
                  },
                  builder: (hover) {
                    final selected = o == value;
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      color: selected ? g.primaryTint : (hover ? g.bg : Colors.transparent),
                      child: Row(children: [
                        Expanded(
                          child: Text(o.tr,
                              style: twText(14,
                                  color: selected ? Tw.primary600 : (hover ? G.darkBold : g.text))),
                        ),
                        if (selected) ...[
                          const SizedBox(width: 12),
                          const Icon(LucideIcons.check, size: 16, color: Tw.primary600),
                        ],
                      ]),
                    );
                  },
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// One tile in the modal (ImageCard): click to select, hover for the
/// "Configure & Insert" hint and the ⋮ actions menu.
class ImageCard extends StatefulWidget {
  const ImageCard({
    super.key,
    required this.image,
    required this.onSelect,
    required this.onCrop,
    required this.onBgRemove,
    required this.onCopyLink,
    this.onDelete,
  });

  final MediaItem image;
  final ValueChanged<MediaItem> onSelect;
  final ValueChanged<MediaItem> onCrop;
  final ValueChanged<MediaItem> onBgRemove;
  final ValueChanged<String> onCopyLink;
  final ValueChanged<MediaItem>? onDelete;

  @override
  State<ImageCard> createState() => _ImageCardState();
}

class _ImageCardState extends State<ImageCard> with AspectAware {
  bool _hover = false;
  bool _menuOpen = false;

  @override
  Widget build(BuildContext context) {
    final g = G.of(context);
    final image = widget.image;
    final src = image.thumbnail.isNotEmpty ? image.thumbnail : image.url;
    final aspect = aspectFor(src, known: image.aspect);
    final show = _hover || _menuOpen;
    const fade = Duration(milliseconds: 150);

    Widget menuItem(IconData icon, Color iconColor, String label, VoidCallback onTap, {bool danger = false}) =>
        Hoverable(
          onTap: onTap,
          builder: (hover) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            color: hover ? g.bg : Colors.transparent,
            child: Row(children: [
              Icon(icon, size: 16, color: danger ? G.accentPink : iconColor),
              const SizedBox(width: 10),
              Text(label,
                  style: twText(14, color: danger ? G.accentPink : (hover ? G.darkBold : g.text))),
            ]),
          ),
        );

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          color: g.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: g.border),
          boxShadow: show ? Tw.shadowXl : Tw.shadowSm,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(11),
          child: Stack(children: [
            Hoverable(
              onTap: () => widget.onSelect(image),
              builder: (_) => ColoredBox(
                color: g.bg,
                child: AspectRatio(
                  aspectRatio: aspect,
                  child: ClipRect(
                    child: AnimatedScale(
                      scale: show ? 1.1 : 1,
                      duration: const Duration(milliseconds: 300),
                      child: Stack(fit: StackFit.expand, children: [
                        NetImage(src, fit: BoxFit.cover),
                        if (image.isVideo)
                          Center(
                            child: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: .8), shape: BoxShape.circle),
                              padding: const EdgeInsets.only(left: 2),
                              child: const Icon(LucideIcons.play, size: 20, color: G.darkBg),
                            ),
                          ),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedOpacity(
                  opacity: show ? 1 : 0,
                  duration: fade,
                  child: Stack(children: [
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [Colors.black.withValues(alpha: .7), Colors.transparent, Colors.transparent],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 12,
                      right: 12,
                      bottom: 12,
                      child: Text(
                        (image.photographer ?? '').isNotEmpty ? 'By {name}'.trf({'name': image.photographer}) : image.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: twText(12, weight: FontWeight.w500, color: Colors.white),
                      ),
                    ),
                    Positioned.fill(
                      bottom: 32,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: g.card.withValues(alpha: .95),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: g.border),
                            boxShadow: Tw.shadowLg,
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            const Icon(LucideIcons.settings2, size: 14, color: Tw.primary600),
                            const SizedBox(width: 6),
                            Text('Configure & Insert'.tr,
                                style: twText(12, weight: FontWeight.w600, color: Tw.primary600)),
                          ]),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: AnimatedOpacity(
                opacity: show ? 1 : 0,
                duration: fade,
                child: IgnorePointer(
                  ignoring: !show,
                  child: Popover(
                    targetAnchor: Alignment.bottomRight,
                    followerAnchor: Alignment.topRight,
                    offset: const Offset(0, 4),
                    onOpenChanged: (open) => setState(() => _menuOpen = open),
                    anchor: (context, toggle, open) => Hoverable(
                      onTap: toggle,
                      tooltip: 'Actions'.tr,
                      builder: (hover) => AnimatedContainer(
                        duration: fade,
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: hover ? g.bg : g.card,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: g.border),
                          boxShadow: Tw.shadowMd,
                        ),
                        child: Icon(LucideIcons.ellipsisVertical, size: 16, color: g.text),
                      ),
                    ),
                    panel: (context, close) => ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 175),
                      child: IntrinsicWidth(
                        child: PopoverCard(
                          radius: 12,
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (!image.isVideo) ...[
                                menuItem(LucideIcons.crop, Tw.primary500, 'Crop Image'.tr, () {
                                  close();
                                  widget.onCrop(image);
                                }),
                                menuItem(LucideIcons.wandSparkles, Tw.primary400, 'Remove Background'.tr, () {
                                  close();
                                  widget.onBgRemove(image);
                                }),
                              ],
                              menuItem(LucideIcons.copy, G.accentBlue, 'Copy Link'.tr, () {
                                close();
                                widget.onCopyLink(image.url);
                              }),
                              if (widget.onDelete != null) ...[
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 4),
                                  child: Divider(height: 1, thickness: 1, color: g.border),
                                ),
                                menuItem(LucideIcons.trash2, G.accentPink, 'Delete'.tr, () {
                                  close();
                                  widget.onDelete!(image);
                                }, danger: true),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
