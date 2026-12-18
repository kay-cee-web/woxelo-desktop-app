// (pages)/gallery/page.jsx + MediaTile.jsx — the Media Library page at
// /gallery: Pexels search with four filters, the Image / Video / Docs shelves
// of the user's library (paged), uploads, and a lightbox.
import 'dart:async';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/navigation/app_links.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/form_widgets.dart' show showToast;
import '../../core/widgets/hoverable.dart';
import '../../core/widgets/popover.dart';
import '../projects/widgets/react_project_card.dart' show Tw, twText, SpinIcon;
import '../shell/page_frame.dart';
import 'gallery_api.dart';
import 'gallery_ui.dart';
import 'image_gallery.dart' show GallerySearchInput;

// Values double as logic keys (English); translated where drawn.
const _mediaKinds = [/*tr*/ 'Photos', /*tr*/ 'Videos'];
const _orientations = [/*tr*/ 'All Orientations', /*tr*/ 'Horizontal', /*tr*/ 'Vertical', /*tr*/ 'Square'];
const _sizes = [/*tr*/ 'All Sizes', /*tr*/ 'Large (24MP)', /*tr*/ 'Medium (12MP)', /*tr*/ 'Small (4MP)'];
const _sizeShort = {'Large (24MP)': /*tr*/ 'Large', 'Medium (12MP)': /*tr*/ 'Medium', 'Small (4MP)': /*tr*/ 'Small'};
const _colors = [
  /*tr*/ 'All Colors', /*tr*/ 'Red', /*tr*/ 'Orange', /*tr*/ 'Yellow', /*tr*/ 'Green', /*tr*/ 'Turquoise', /*tr*/ 'Blue',
  /*tr*/ 'Violet', /*tr*/ 'Pink', /*tr*/ 'Brown', /*tr*/ 'Black', /*tr*/ 'Gray', /*tr*/ 'White', //
];
const _colorValues = {
  'Red': Color(0xFFEF4444), 'Orange': Color(0xFFF97316), 'Yellow': Color(0xFFEAB308), 'Green': Color(0xFF22C55E),
  'Turquoise': Color(0xFF14B8A6), 'Blue': Color(0xFF3B82F6), 'Violet': Color(0xFFA855F7), 'Pink': Color(0xFFEC4899),
  'Brown': Color(0xFF92400E), 'Black': Color(0xFF000000), 'Gray': Color(0xFF6B7280), 'White': Color(0xFFFFFFFF),
};
const _pexelsOrientation = {'Horizontal': 'landscape', 'Vertical': 'portrait', 'Square': 'square'};
const _pexelsSize = {'Large (24MP)': 'large', 'Medium (12MP)': 'medium', 'Small (4MP)': 'small'};
const _sizeLimitMb = {'image': 5, 'document': 10, 'video': 100};

IconData _tabIcon(String key) => switch (key) {
      'video' => LucideIcons.video,
      'document' => LucideIcons.fileText,
      'audio' => LucideIcons.music,
      _ => LucideIcons.image,
    };

class GalleryScreen extends ConsumerStatefulWidget {
  const GalleryScreen({super.key});

  @override
  ConsumerState<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends ConsumerState<GalleryScreen> with AspectAware {
  String _tab = 'search';
  final _query = TextEditingController();
  String _mediaKind = 'Photos';
  String _orientation = 'All Orientations';
  String _size = 'All Sizes';
  String _color = 'All Colors';
  List<MediaItem> _library = const [];
  List<MediaItem> _results = const [];
  bool _searching = false;
  String? _searchError;
  bool _dragActive = false;
  int? _progress;
  int _perPage = 20;
  bool _loadingLibrary = false;
  GalleryPagination _pagination = const GalleryPagination();
  int _fetchSeq = 0;

  GalleryApi get _api => ref.read(galleryApiProvider);

  @override
  void initState() {
    super.initState();
    _search('high resolution landscape');
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _fetchLibrary(String type, int page, int perPage) async {
    if (!isMediaType(type)) return;
    final seq = ++_fetchSeq;
    setState(() => _loadingLibrary = true);
    try {
      final result = await _api.fetchGallery(type: type, page: page, perPage: perPage);
      if (!mounted || seq != _fetchSeq) return;
      setState(() {
        _library = result.items;
        _pagination = result.pagination;
      });
    } catch (e) {
      if (mounted && seq == _fetchSeq) {
        showToast(context, e is ApiException ? e.message : 'Failed to load your media. Please try again.'.tr, error: true);
      }
    } finally {
      if (mounted && seq == _fetchSeq) setState(() => _loadingLibrary = false);
    }
  }

  void _openTab(String key) {
    if (key == _tab) return;
    setState(() => _tab = key);
    if (isMediaType(key)) {
      setState(() => _library = const []);
      _fetchLibrary(key, 1, _perPage);
    }
  }

  void _goToPage(int page) {
    if (page < 1 || page > _pagination.lastPage || page == _pagination.currentPage) return;
    _fetchLibrary(_tab, page, _perPage);
  }

  void _setPerPage(int perPage) {
    setState(() => _perPage = perPage);
    _fetchLibrary(_tab, 1, perPage);
  }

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
      final photos = _mediaKind == 'Photos';
      final results = await _api.searchPexels(
        query: query,
        videos: !photos,
        perPage: 30,
        orientation: _pexelsOrientation[_orientation],
        size: _pexelsSize[_size],
        color: photos && _color != 'All Colors' ? _color.toLowerCase() : null,
        explainUnauthorized: true,
      );
      if (!mounted) return;
      setState(() {
        _results = results;
        if (results.isEmpty) _searchError = 'No results found. Try different search terms or filters.'.tr;
      });
    } catch (e) {
      if (mounted) setState(() => _searchError = e is GalleryError ? e.message : 'Failed to search. Please try again.'.tr);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _browse() async {
    final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: libraryExtensions);
    if (file?.path == null) return;
    await _handleFile(file!.path!, file.name, await file.length());
  }

  Future<void> _handleFile(String path, String name, int? size) async {
    final type = libraryTypeOf(name);
    if (type == null) {
      showToast(context, 'Audio files are not supported yet. Images, video and documents only.'.tr, error: true);
      return;
    }
    final limit = _sizeLimitMb[type]!;
    if ((size ?? 0) > limit * 1024 * 1024) {
      final message = switch (type) {
        'video' => 'Video must be under {limit}MB.'.trf({'limit': limit}),
        'document' => 'Docs must be under {limit}MB.'.trf({'limit': limit}),
        _ => 'Image must be under {limit}MB.'.trf({'limit': limit}),
      };
      showToast(context, message, error: true);
      return;
    }
    setState(() => _progress = 0);
    try {
      await _api.upload(UploadSource.path(path, name, size: size), type: type, onProgress: (p) {
        if (mounted) setState(() => _progress = p);
      });
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (!mounted) return;
      setState(() {
        _progress = null;
        _tab = type;
      });
      _fetchLibrary(type, 1, _perPage);
    } catch (e) {
      if (!mounted) return;
      setState(() => _progress = null);
      showToast(context, e is ApiException ? e.message : 'Failed to upload file'.tr, error: true);
    }
  }

  Future<void> _delete(MediaItem item) async {
    try {
      await _api.delete(item.id);
      final remaining = _library.length - 1;
      final next = remaining == 0 && _pagination.currentPage > 1 ? _pagination.currentPage - 1 : _pagination.currentPage;
      _fetchLibrary(_tab, next, _perPage);
    } catch (e) {
      if (mounted) {
        showToast(context, e is ApiException ? e.message : 'Failed to delete this item. Please try again.'.tr, error: true);
      }
    }
  }

  Future<void> _download(String url, String name, {bool video = false}) async {
    final fileName = name.isNotEmpty ? name : (video ? 'video.mp4' : 'image.jpg');
    try {
      final bytes = await _api.fetchBytes(url);
      final mime = mimeOf(fileName);
      await FilePicker.saveFile(
        fileName: fileName,
        bytes: bytes,
        mimeType: mime.isEmpty ? 'application/octet-stream' : mime,
      );
    } catch (_) {
      await AppLinks.openExternal(url);
    }
  }

  Future<void> _copyLink(String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) showToast(context, 'Link copied to clipboard!'.tr);
  }

  Future<void> _openLightbox(MediaItem item) async {
    final deleted = await showGalleryOverlay<bool>(
      context,
      barrierColor: Colors.black.withValues(alpha: .85),
      dismissOnBarrier: true,
      lift: 0,
      builder: (_) => _Lightbox(
        item: item,
        onDownload: () => _download(
          item.downloadUrl ?? item.url,
          item.name.isNotEmpty ? item.name : 'pexels-${item.id}${item.isVideo ? '.mp4' : '.jpg'}',
          video: item.isVideo,
        ),
        onCopyLink: () => _copyLink(item.downloadUrl ?? item.url),
      ),
    );
    if (deleted == true) _delete(item);
  }

  // ── Build ─────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final g = G.of(context);
    return ColoredBox(
      color: g.bg,
      child: PageFrame(padded: false, children: [
        _header(),
        _searchBar(g),
        _tabsBar(g),
        _centered(Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: _content(g),
        )),
        const SizedBox(height: 24),
      ]),
    );
  }

  Widget _centered(Widget child) => Center(
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1280), child: child),
      );

  Widget _header() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [Tw.primary600, Tw.primary700]),
          boxShadow: Tw.shadowLg,
        ),
        child: _centered(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: .2), borderRadius: BorderRadius.circular(8)),
              child: const Icon(LucideIcons.image, size: 28, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Flexible(child: Text('Image Library'.tr, style: twText(30, weight: FontWeight.w700, color: Colors.white, lineHeight: 36))),
          ]),
          const SizedBox(height: 12),
          Text('Search Pexels for free photos and videos'.tr, style: twText(16, color: AppColors.primary200)),
        ])),
      );

  Widget _searchBar(G g) {
    final photos = _mediaKind == 'Photos';
    final activeFilters = <(String, Color?, VoidCallback)>[
      if (_orientation != 'All Orientations') (_orientation, null, () => setState(() => _orientation = 'All Orientations')),
      if (_size != 'All Sizes') (_sizeShort[_size] ?? _size, null, () => setState(() => _size = 'All Sizes')),
      if (_color != 'All Colors' && photos) (_color, _colorValues[_color], () => setState(() => _color = 'All Colors')),
    ];
    return Container(
      decoration: BoxDecoration(color: g.card, border: Border(bottom: BorderSide(color: g.border)), boxShadow: Tw.shadowSm),
      child: _centered(Padding(
        padding: EdgeInsets.all(isPhone(context) ? 16 : 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PhoneStack(phoneStretch: true, gap: 12, children: [
            Expanded(
              child: GallerySearchInput(
                controller: _query,
                hint: 'Search for free photos...'.tr,
                icon: LucideIcons.search,
                iconColor: g.dark ? G.darkText : Tw.gray400,
                textColor: g.bold,
                hintColor: g.dark ? G.darkText : Tw.gray400,
                fill: g.dark ? G.darkBg : Colors.white,
                ring: Tw.primary500,
                height: 54,
                iconLeft: 16,
                textLeft: 48,
                shadow: Tw.shadowSm,
                onSubmitted: _search,
              ),
            ),
            const SizedBox(width: 16),
            PrimaryButton(
              label: _searching ? 'Searching...'.tr : 'Search'.tr,
              leading: _searching
                  ? const SpinIcon(size: 20, color: Colors.white)
                  : const Icon(LucideIcons.search, size: 20, color: Colors.white),
              fontSize: 16,
              weight: FontWeight.w500,
              disabledOpacity: .5,
              shadow: Tw.shadowSm,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 15),
              onTap: _searching ? null : () => _search(),
            ),
          ]),
          const SizedBox(height: 16),
          Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('Filters:'.tr, style: twText(14, weight: FontWeight.w500, color: g.dark ? G.darkText : Tw.gray700)),
            _PageFilter(
              value: _mediaKind,
              options: _mediaKinds,
              onChanged: (v) => setState(() {
                _mediaKind = v;
                if (v == 'Videos') {
                  _size = 'All Sizes';
                  _color = 'All Colors';
                }
              }),
            ),
            _PageFilter(value: _orientation, options: _orientations, onChanged: (v) => setState(() => _orientation = v)),
            if (photos) _PageFilter(value: _size, options: _sizes, onChanged: (v) => setState(() => _size = v)),
            if (photos)
              _PageFilter(
                value: _color,
                options: _colors,
                swatches: _colorValues,
                onChanged: (v) => setState(() => _color = v),
              ),
            for (final (label, swatch, reset) in activeFilters)
              Container(
                padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
                decoration: BoxDecoration(color: g.primaryTint, borderRadius: BorderRadius.circular(999)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (swatch != null) ...[
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                          color: swatch, shape: BoxShape.circle, border: Border.all(color: AppColors.primary200)),
                    ),
                    const SizedBox(width: 4),
                  ],
                  Text(label.tr, style: twText(14, color: Tw.primary600)),
                  const SizedBox(width: 6),
                  Hoverable(
                    onTap: reset,
                    tooltip: 'Remove filter'.tr,
                    builder: (hover) => Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: hover ? (g.dark ? Tw.primary900 : Tw.primary100) : Colors.transparent,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(LucideIcons.x, size: 12, color: Tw.primary600),
                    ),
                  ),
                ]),
              ),
          ]),
          if (_searchError != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: g.dark ? const Color(0xFF450A0A).withValues(alpha: .3) : Tw.red50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: g.dark ? Tw.red800 : Tw.red200),
              ),
              child: Text(_searchError!, style: twText(14, color: g.dark ? Tw.red400 : Tw.red700)),
            ),
          ],
        ]),
      )),
    );
  }

  Widget _tabsBar(G g) {
    final tabs = <(String, IconData, String, int?)>[
      ('search', LucideIcons.search, 'Search Results'.tr, _results.length),
      for (final m in mediaTypes) (m.key, _tabIcon(m.key), m.label.tr, _tab == m.key ? _pagination.total : null),
      ('upload', LucideIcons.upload, 'Upload'.tr, null),
    ];
    return Container(
      decoration: BoxDecoration(color: g.card, border: Border(bottom: BorderSide(color: g.border))),
      child: _centered(Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final (key, icon, label, count) in tabs) ...[
              if (key != 'search') const SizedBox(width: 24),
              Hoverable(
                onTap: () => _openTab(key),
                builder: (hover) {
                  final active = _tab == key;
                  final fg = active
                      ? Tw.primary600
                      : hover
                          ? (g.dark ? G.darkBold : Tw.gray900)
                          : (g.dark ? G.darkText : Tw.gray600);
                  final line = active ? Tw.primary600 : (hover ? g.border : Colors.transparent);
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: line, width: 2))),
                    child: Row(children: [
                      Icon(icon, size: 20, color: fg),
                      const SizedBox(width: 8),
                      Text(label, style: twText(16, weight: FontWeight.w500, color: fg)),
                      if ((count ?? 0) > 0) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(color: g.primaryTint, borderRadius: BorderRadius.circular(999)),
                          child: Text('$count', style: twText(12, weight: FontWeight.w600, color: Tw.primary600)),
                        ),
                      ],
                    ]),
                  );
                },
              ),
            ],
          ]),
        ),
      )),
    );
  }

  Widget _emptyState(G g, {required Widget badge, required String title, required String body, Widget? action}) =>
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 500),
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            badge,
            const SizedBox(height: 16),
            Text(title, style: twText(20, weight: FontWeight.w600, color: g.bold)),
            const SizedBox(height: 8),
            Text(body, style: twText(16, color: g.dark ? G.darkText : Tw.gray500)),
            if (action != null) ...[const SizedBox(height: 24), action],
          ]),
        ),
      );

  Widget _circle(Color bg, IconData icon, Color fg) => Container(
        width: 80,
        height: 80,
        decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
        child: Icon(icon, size: 40, color: fg),
      );

  Widget _content(G g) {
    final columns = responsiveColumns(context, sm: 3);
    if (_tab == 'search') {
      if (_searching) {
        return CenteredSpinner(
            minHeight: 500, size: 48, label: 'Searching Pexels...'.tr, labelColor: g.dark ? G.darkText : Tw.gray600);
      }
      if (_results.isEmpty) {
        return _emptyState(
          g,
          badge: _circle(g.primaryTint, LucideIcons.search, Tw.primary600),
          title: 'Start Your Search'.tr,
          body: 'Search for images or videos from Pexels'.tr,
        );
      }
      return MasonryColumns(
        count: _results.length,
        columns: columns,
        extra: 2,
        heightOf: (i, w) => w / aspectFor(_results[i].thumbnail, known: _results[i].aspect),
        itemBuilder: (_, i) {
          final r = _results[i];
          return _PageTile(
            key: ValueKey('pexels-${r.id}'),
            item: r,
            label: 'By {name}'.trf({'name': r.photographer ?? ''}),
            aspect: aspectFor(r.thumbnail, known: r.aspect),
            playOverlay: r.isVideo,
            onOpen: () => _openLightbox(r),
            actions: [
              _TileAction(LucideIcons.download, 'Download'.tr, () => _download(
                    r.downloadUrl ?? r.url,
                    'pexels-${r.id}${r.isVideo ? '.mp4' : '.jpg'}',
                    video: r.isVideo,
                  )),
              _TileAction(LucideIcons.copy, 'Copy Link'.tr, () => _copyLink(r.downloadUrl ?? r.url)),
            ],
          );
        },
      );
    }

    if (isMediaType(_tab)) {
      if (_library.isEmpty && !_loadingLibrary) {
        return _emptyState(
          g,
          badge: _circle(g.dark ? G.darkBorder : Tw.gray100, _tabIcon(_tab), g.dark ? G.darkText : Tw.gray400),
          title: switch (_tab) {
            'video' => 'No Video Yet'.tr,
            'document' => 'No Docs Yet'.tr,
            _ => 'No Image Yet'.tr,
          },
          body: switch (_tab) {
            'video' => 'Upload your first video to get started'.tr,
            'document' => 'Upload your first docs to get started'.tr,
            _ => 'Upload your first image to get started'.tr,
          },
          action: PrimaryButton(
            label: 'Upload'.tr,
            icon: LucideIcons.upload,
            iconSize: 20,
            fontSize: 16,
            weight: FontWeight.w500,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            onTap: () => _openTab('upload'),
          ),
        );
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_loadingLibrary)
          const CenteredSpinner(minHeight: 300)
        else
          MasonryColumns(
            count: _library.length,
            columns: columns,
            extra: 2,
            heightOf: (i, w) {
              final item = _library[i];
              if (!_hasPreview(item)) return 156;
              return w / aspectFor(item.thumbnail);
            },
            itemBuilder: (_, i) {
              final item = _library[i];
              return _PageTile(
                key: ValueKey('lib-${item.id}'),
                item: item,
                label: item.name,
                aspect: _hasPreview(item) ? aspectFor(item.thumbnail) : null,
                playOverlay: false,
                videoBadge: item.type == 'video',
                onOpen: () => _openLightbox(item),
                actions: [
                  _TileAction(LucideIcons.download, 'Download'.tr,
                      () => _download(item.url, item.name, video: item.type == 'video')),
                  _TileAction(LucideIcons.copy, 'Copy Link'.tr, () => _copyLink(item.url)),
                  _TileAction(LucideIcons.trash2, 'Delete'.tr, () => _delete(item), danger: true),
                ],
              );
            },
          ),
        _LibraryPagination(
          pagination: _pagination,
          loading: _loadingLibrary,
          onPage: _goToPage,
          onPerPage: _setPerPage,
        ),
      ]);
    }

    // Upload
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_progress != null) ...[
        Text('Uploading...'.tr, style: twText(16, weight: FontWeight.w600, color: g.bold)),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: g.card, borderRadius: BorderRadius.circular(8), border: Border.all(color: g.border)),
          child: Column(children: [
            Row(children: [
              Expanded(child: Text('Uploading image'.tr, style: twText(14, color: g.dark ? G.darkText : Tw.gray600))),
              Text('$_progress%', style: twText(14, weight: FontWeight.w600, color: Tw.primary600)),
            ]),
            const SizedBox(height: 8),
            ProgressBar(percent: _progress!, track: g.dark ? G.darkBorder : Tw.gray200),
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
          if (detail.files.length > 1) {
            showToast(context, 'Please upload one file at a time'.tr, error: true);
            return;
          }
          final f = detail.files.first;
          await _handleFile(f.path, f.name, await f.length());
        },
        child: Hoverable(
          onTap: _browse,
          builder: (hover) {
            final active = _dragActive;
            final border = active
                ? Tw.primary500
                : hover
                    ? (g.dark ? Tw.primary700 : Tw.primary400)
                    : g.border;
            final fill = active
                ? (g.dark ? G.primary950.withValues(alpha: .3) : Tw.primary50)
                : hover
                    ? (g.dark ? G.primary950.withValues(alpha: .1) : Tw.primary50.withValues(alpha: .5))
                    : g.card;
            return AnimatedScale(
              scale: active ? 1.02 : 1,
              duration: const Duration(milliseconds: 200),
              child: DashedBox(
                color: border,
                fill: Color.alphaBlend(fill, g.card),
                child: Padding(
                  padding: const EdgeInsets.all(64),
                  child: Column(children: [
                    _circle(g.primaryTint, LucideIcons.upload, Tw.primary600),
                    const SizedBox(height: 24),
                    Text('Drop a file here or click to upload'.tr,
                        textAlign: TextAlign.center,
                        style: twText(24, weight: FontWeight.w700, color: g.bold, lineHeight: 32)),
                    const SizedBox(height: 8),
                    Text('Images 5MB · Docs 10MB · Video 100MB'.tr,
                        style: twText(16, color: g.dark ? G.darkText : Tw.gray500)),
                    const SizedBox(height: 24),
                    PrimaryButton(
                      label: 'Browse File'.tr,
                      icon: LucideIcons.upload,
                      iconSize: 20,
                      fontSize: 16,
                      weight: FontWeight.w500,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      onTap: _browse,
                    ),
                  ]),
                ),
              ),
            );
          },
        ),
      ),
    ]);
  }

  bool _hasPreview(MediaItem item) => item.thumbnail.isNotEmpty && (item.type == 'image' || item.type == 'video');
}

class _TileAction {
  const _TileAction(this.icon, this.label, this.onTap, {this.danger = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;
}

/// MediaTile (and the page's Pexels result card): preview, hover gradient
/// with a caption and a ⋮ menu that opens upward.
class _PageTile extends StatefulWidget {
  const _PageTile({
    super.key,
    required this.item,
    required this.label,
    required this.aspect,
    required this.onOpen,
    required this.actions,
    this.playOverlay = false,
    this.videoBadge = false,
  });

  final MediaItem item;
  final String label;

  /// null → the icon plate (no preview).
  final double? aspect;
  final VoidCallback onOpen;
  final List<_TileAction> actions;

  /// Pexels video: a Play icon inside the hover overlay.
  final bool playOverlay;

  /// Library video: the always-on round play badge.
  final bool videoBadge;

  @override
  State<_PageTile> createState() => _PageTileState();
}

class _PageTileState extends State<_PageTile> {
  bool _hover = false;
  bool _menuOpen = false;

  @override
  Widget build(BuildContext context) {
    final g = G.of(context);
    final item = widget.item;
    final show = _hover || _menuOpen;
    const fade = Duration(milliseconds: 150);

    Widget preview;
    if (widget.aspect != null) {
      preview = AspectRatio(
        aspectRatio: widget.aspect!,
        child: ClipRect(
          child: AnimatedScale(
            scale: show ? 1.1 : 1,
            duration: const Duration(milliseconds: 300),
            child: Stack(fit: StackFit.expand, children: [
              NetImage(item.thumbnail, fit: BoxFit.contain),
              if (widget.videoBadge)
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Colors.black.withValues(alpha: .5), shape: BoxShape.circle),
                    child: const Icon(LucideIcons.play, size: 24, color: Colors.white),
                  ),
                ),
            ]),
          ),
        ),
      );
    } else {
      final (icon, bg, fg) = switch (item.type) {
        'video' => (LucideIcons.play, Tw.gray900, Colors.white),
        'audio' => (
            LucideIcons.music,
            g.dark ? const Color(0xFF2E1065) : const Color(0xFFF5F3FF),
            g.dark ? const Color(0xFFC4B5FD) : Tw.violet600,
          ),
        'document' => (
            LucideIcons.fileText,
            g.dark ? const Color(0xFF451A03) : Tw.amber50,
            g.dark ? Tw.amber300 : Tw.amber600,
          ),
        _ => (LucideIcons.image, g.dark ? G.darkBorder : Tw.gray100, g.dark ? G.darkText : Tw.gray400),
      };
      preview = Container(
        height: 156,
        color: bg,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 40),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 36, color: fg),
          const SizedBox(height: 8),
          Opacity(
            opacity: .8,
            child: Text(item.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: twText(12, weight: FontWeight.w500, color: fg)),
          ),
        ]),
      );
    }

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Hoverable(
        onTap: widget.onOpen,
        builder: (_) => AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          decoration: BoxDecoration(
            color: g.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: g.border),
            boxShadow: show ? Tw.shadowXl : Tw.shadowSm,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(11),
            child: Stack(children: [
              ColoredBox(color: g.dark ? G.darkBorder : Tw.gray100, child: preview),
              Positioned.fill(
                child: AnimatedOpacity(
                  opacity: show ? 1 : 0,
                  duration: fade,
                  child: IgnorePointer(
                    ignoring: !show,
                    child: Stack(children: [
                      Positioned.fill(
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.bottomCenter,
                                end: Alignment.topCenter,
                                colors: [
                                  Colors.black.withValues(alpha: .8),
                                  Colors.black.withValues(alpha: .2),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (widget.playOverlay)
                        const Center(child: IgnorePointer(child: Icon(LucideIcons.play, size: 48, color: Colors.white))),
                      Positioned(
                        left: 12,
                        right: 12,
                        bottom: 12,
                        child: Row(children: [
                          Expanded(
                            child: Text(widget.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: twText(14, weight: FontWeight.w500, color: Colors.white)),
                          ),
                          const SizedBox(width: 8),
                          _menu(g),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _menu(G g) => Popover(
        targetAnchor: Alignment.topRight,
        followerAnchor: Alignment.bottomRight,
        offset: const Offset(0, -8),
        onOpenChanged: (open) => setState(() => _menuOpen = open),
        anchor: (context, toggle, open) => Hoverable(
          onTap: toggle,
          tooltip: 'Actions for {name}'.trf({'name': widget.item.name.isNotEmpty ? widget.item.name : widget.label}),
          builder: (hover) => AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: hover ? .3 : .2),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(LucideIcons.ellipsisVertical, size: 16, color: Colors.white),
          ),
        ),
        panel: (context, close) => PopoverCard(
          width: 176,
          radius: 8,
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final a in widget.actions) ...[
              if (a.danger)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Divider(height: 1, thickness: 1, color: g.border),
                ),
              Hoverable(
                onTap: () {
                  close();
                  a.onTap();
                },
                builder: (hover) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  color: hover
                      ? (a.danger
                          ? (g.dark ? const Color(0xFF450A0A).withValues(alpha: .3) : Tw.red50)
                          : (g.dark ? G.darkBorder : Tw.gray50))
                      : Colors.transparent,
                  child: Row(children: [
                    Icon(a.icon, size: 16, color: a.danger ? Tw.red600 : Tw.primary600),
                    const SizedBox(width: 12),
                    Text(a.label,
                        style: twText(14, color: a.danger ? Tw.red600 : (g.dark ? G.darkText : Tw.gray700))),
                  ]),
                ),
              ),
            ],
          ]),
        ),
      );
}

/// The page's own FilterDropdown.
class _PageFilter extends StatelessWidget {
  const _PageFilter({required this.value, required this.options, required this.onChanged, this.swatches = const {}});

  final String value;
  final List<String> options;
  final ValueChanged<String> onChanged;
  final Map<String, Color> swatches;

  @override
  Widget build(BuildContext context) {
    final g = G.of(context);
    final text = g.dark ? G.darkText : Tw.gray700;
    return Popover(
      offset: const Offset(0, 8),
      anchor: (context, toggle, open) => Hoverable(
        onTap: toggle,
        builder: (hover) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: hover ? (g.dark ? G.darkBorder : Tw.gray50) : g.card,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: g.border),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(value.tr, style: twText(14, weight: FontWeight.w500, color: text)),
            const SizedBox(width: 8),
            AnimatedRotation(
              turns: open ? .5 : 0,
              duration: const Duration(milliseconds: 150),
              child: Icon(LucideIcons.chevronDown, size: 16, color: text),
            ),
          ]),
        ),
      ),
      panel: (context, close) => ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 200, maxHeight: 350),
        child: IntrinsicWidth(
          child: PopoverCard(
            radius: 8,
            padding: const EdgeInsets.all(8),
            child: SingleChildScrollView(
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
                        decoration: BoxDecoration(
                          color: selected ? g.primaryTint : (hover ? (g.dark ? G.darkBorder : Tw.gray50) : null),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(children: [
                          if (swatches[o] != null) ...[
                            Container(
                              width: 16,
                              height: 16,
                              decoration: BoxDecoration(
                                  color: swatches[o], shape: BoxShape.circle, border: Border.all(color: g.border)),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: Text(o.tr,
                                style: twText(14,
                                    weight: selected ? FontWeight.w500 : null,
                                    color: selected ? Tw.primary600 : text)),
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
      ),
    );
  }
}

/// The page's Laravel-style pager: "Showing a-b of n", per-page, Prev/Next.
class _LibraryPagination extends StatelessWidget {
  const _LibraryPagination({required this.pagination, required this.loading, required this.onPage, required this.onPerPage});

  final GalleryPagination pagination;
  final bool loading;
  final ValueChanged<int> onPage;
  final ValueChanged<int> onPerPage;

  @override
  Widget build(BuildContext context) {
    final p = pagination;
    if (p.total == 0) return const SizedBox.shrink();
    final g = G.of(context);
    final start = (p.currentPage - 1) * p.perPage + 1;
    final end = (p.currentPage * p.perPage).clamp(0, p.total);
    var first = (p.currentPage - 2).clamp(1, p.lastPage);
    final last = (first + 4).clamp(1, p.lastPage);
    if (last - first + 1 < 5) first = (last - 4).clamp(1, p.lastPage);
    final pages = [for (var i = first; i <= last; i++) i];
    final muted = g.dark ? G.darkText : Tw.gray600;
    final strong = g.bold;
    final hoverBg = g.dark ? G.darkBorder : Tw.gray50;
    final text = g.dark ? G.darkText : Tw.gray700;

    Widget pageButton(String label, VoidCallback? onTap, {bool active = false, bool bordered = false}) => TwButtonLite(
          onTap: onTap,
          active: active,
          bordered: bordered,
          border: g.border,
          hover: hoverBg,
          child: Text(label, style: twText(14, weight: FontWeight.w500, color: active ? Colors.white : text)),
        );

    final ellipsis = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text('...', style: twText(14, color: Tw.gray400)),
    );

    return Container(
      margin: const EdgeInsets.only(top: 32),
      padding: const EdgeInsets.only(top: 24),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: g.border))),
      child: Row(children: [
        Text.rich(TextSpan(style: twText(14, color: muted), children: [
          // One sentence for translators; the numbers keep their bold weight.
          for (final part in RegExp(r'\{range\}|\{total\}|[^{]+|\{').allMatches('Showing {range} of {total}'.tr))
            switch (part[0]!) {
              '{range}' => TextSpan(text: '$start-$end', style: TextStyle(fontWeight: FontWeight.w500, color: strong)),
              '{total}' => TextSpan(text: '${p.total}', style: TextStyle(fontWeight: FontWeight.w500, color: strong)),
              final text => TextSpan(text: text),
            },
        ])),
        const SizedBox(width: 20),
        Opacity(
          opacity: loading ? .5 : 1,
          child: Popover(
            offset: const Offset(0, 4),
            anchor: (context, toggle, open) => Hoverable(
              onTap: loading ? null : toggle,
              builder: (_) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                    color: g.card, borderRadius: BorderRadius.circular(8), border: Border.all(color: g.border)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('{n} / page'.trf({'n': p.perPage}), style: twText(14, color: text)),
                  const SizedBox(width: 4),
                  Icon(LucideIcons.chevronDown, size: 14, color: text),
                ]),
              ),
            ),
            panel: (context, close) => PopoverCard(
              width: 120,
              radius: 8,
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final n in [10, 20, 30, 50])
                  Hoverable(
                    onTap: () {
                      close();
                      onPerPage(n);
                    },
                    builder: (hover) => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      color: n == p.perPage || hover ? hoverBg : null,
                      child: Text('{n} / page'.trf({'n': n}), style: twText(14, color: text)),
                    ),
                  ),
              ]),
            ),
          ),
        ),
        const Spacer(),
        pageButton('Prev'.tr, p.currentPage == 1 || loading ? null : () => onPage(p.currentPage - 1), bordered: true),
        const SizedBox(width: 4),
        if (pages.first > 1) ...[
          pageButton('1', () => onPage(1)),
          if (pages.first > 2) ellipsis,
          const SizedBox(width: 4),
        ],
        for (final n in pages) ...[
          pageButton('$n', loading ? null : () => onPage(n), active: n == p.currentPage),
          const SizedBox(width: 4),
        ],
        if (pages.last < p.lastPage) ...[
          if (pages.last < p.lastPage - 1) ellipsis,
          pageButton('${p.lastPage}', () => onPage(p.lastPage)),
          const SizedBox(width: 4),
        ],
        pageButton('Next'.tr, p.currentPage == p.lastPage || loading ? null : () => onPage(p.currentPage + 1),
            bordered: true),
      ]),
    );
  }
}

/// A `px-3 py-1.5 rounded-lg text-sm` pager button.
class TwButtonLite extends StatelessWidget {
  const TwButtonLite({
    super.key,
    required this.child,
    required this.onTap,
    required this.active,
    required this.bordered,
    required this.border,
    required this.hover,
  });

  final Widget child;
  final VoidCallback? onTap;
  final bool active;
  final bool bordered;
  final Color border;
  final Color hover;

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: onTap == null && bordered ? .4 : 1,
        child: Hoverable(
          onTap: onTap,
          builder: (h) => AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: active ? Tw.primary600 : (h && onTap != null ? hover : null),
              borderRadius: BorderRadius.circular(8),
              border: bordered ? Border.all(color: border) : null,
            ),
            child: child,
          ),
        ),
      );
}

/// The page's lightbox. Pops `true` when Delete was pressed.
class _Lightbox extends StatelessWidget {
  const _Lightbox({required this.item, required this.onDownload, required this.onCopyLink});

  final MediaItem item;
  final VoidCallback onDownload;
  final VoidCallback onCopyLink;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final isVideo = item.isVideo || item.type == 'video';
    final title = item.name.isNotEmpty ? item.name : item.alt;

    Widget plate(IconData icon, Color color, String action) => Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 64),
          decoration: BoxDecoration(color: G.darkCard, borderRadius: BorderRadius.circular(12)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 64, color: color),
            const SizedBox(height: 24),
            Text(item.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: twText(18, weight: FontWeight.w600, color: Colors.white)),
            const SizedBox(height: 24),
            PrimaryButton(
              label: action,
              fontSize: 16,
              weight: FontWeight.w500,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              onTap: () => AppLinks.openExternal(item.url),
            ),
          ]),
        );

    Widget body;
    if (item.type == 'document') {
      body = plate(LucideIcons.fileText, Tw.amber300, 'Open document'.tr);
    } else if (item.type == 'audio') {
      body = plate(LucideIcons.music, const Color(0xFFC4B5FD), 'Play audio'.tr);
    } else if (isVideo) {
      // No embedded player in the desktop app: the poster, and Play opens
      // the file in the system player / browser.
      body = ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Container(
          color: Colors.black,
          constraints: BoxConstraints(maxHeight: size.height * .85, minHeight: 320),
          child: Stack(alignment: Alignment.center, children: [
            if (item.thumbnail.isNotEmpty) NetImage(item.thumbnail, fit: BoxFit.contain),
            HoverScale(
              onTap: () => AppLinks.openExternal(item.url),
              tooltip: 'Play video'.tr,
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(color: Colors.black.withValues(alpha: .5), shape: BoxShape.circle),
                child: const Icon(LucideIcons.play, size: 40, color: Colors.white),
              ),
            ),
          ]),
        ),
      );
    } else {
      body = ConstrainedBox(
        constraints: BoxConstraints(maxHeight: size.height * .85),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: NetImage(item.url, fit: BoxFit.contain),
        ),
      );
    }

    Widget roundButton(IconData icon, String tooltip, VoidCallback onTap, {bool danger = false}) => Hoverable(
          onTap: onTap,
          tooltip: tooltip,
          builder: (hover) => AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: danger
                  ? (hover ? Tw.red600 : Tw.red500.withValues(alpha: .8))
                  : Colors.white.withValues(alpha: hover ? .3 : .2),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 20, color: Colors.white),
          ),
        );

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1152),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
        Hoverable(
          onTap: () => Navigator.of(context).pop(),
          tooltip: 'Close'.tr,
          builder: (hover) => AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: hover ? Colors.white.withValues(alpha: .1) : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(LucideIcons.x, size: 32, color: hover ? Tw.gray300 : Colors.white),
          ),
        ),
        const SizedBox(height: 8),
        GestureDetector(
          onTap: () {}, // clicks on the media don't close the lightbox
          child: Stack(children: [
            body,
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(12)),
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Colors.black.withValues(alpha: .8), Colors.transparent],
                  ),
                ),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: twText(18, weight: FontWeight.w600, color: Colors.white)),
                      if ((item.photographer ?? '').isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text('By {name}'.trf({'name': item.photographer}), style: twText(14, color: Tw.gray300)),
                      ],
                    ]),
                  ),
                  const SizedBox(width: 12),
                  roundButton(LucideIcons.download, 'Download'.tr, onDownload),
                  const SizedBox(width: 8),
                  roundButton(LucideIcons.copy, 'Copy Link'.tr, onCopyLink),
                  if (item.source == null) ...[
                    const SizedBox(width: 8),
                    roundButton(LucideIcons.trash2, 'Delete'.tr, () => Navigator.of(context).pop(true), danger: true),
                  ],
                ]),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 56),
      ]),
    );
  }
}
