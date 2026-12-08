import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/i18n.dart';
import '../../core/navigation/app_links.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/hoverable.dart';
import '../../core/widgets/tw_breakpoints.dart';
import '../../core/widgets/ui_kit.dart';
import '../content/widgets/content_collection.dart' show Pulse;
import '../projects/widgets/react_project_card.dart' show Tw, twText;
import '../shell/page_frame.dart';
import 'tutorial_videos_api.dart';

String _messageOf(Object e, String fallback) => e is ApiException ? e.message : fallback;

// ── /tutorial-videos ─────────────────────────────────────────────────────────

/// (SidebarPages)/tutorial-videos/page.jsx.
class TutorialVideosScreen extends ConsumerStatefulWidget {
  const TutorialVideosScreen({super.key});

  @override
  ConsumerState<TutorialVideosScreen> createState() => _TutorialVideosScreenState();
}

class _TutorialVideosScreenState extends ConsumerState<TutorialVideosScreen> {
  List<TutorialVideo> _videos = const [];
  bool _loading = true;
  String? _error;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final videos = await ref.read(tutorialVideosApiProvider).fetchAll();
      if (mounted) setState(() => _videos = videos);
    } catch (e) {
      if (mounted) setState(() => _error = _messageOf(e, 'Failed to load tutorial videos.'.tr));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<TutorialVideo> get _filtered {
    final q = _search.trim().toLowerCase();
    if (q.isEmpty) return _videos;
    return _videos.where((v) => v.title.toLowerCase().contains(q) || v.description.toLowerCase().contains(q)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final filtered = _filtered;
    final wide = MediaQuery.sizeOf(context).width >= 768;

    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Tutorial Videos'.tr,
          style: twText(30, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900, lineHeight: 36),
        ),
        const SizedBox(height: 4),
        Text(
          'Explore Detailed Guides and Step-by-Step Lessons to Enhance Your Understanding and Proficiency in Using Our Tools'.tr,
          style: twText(14, color: dark ? Tw.gray400 : Tw.gray500),
        ),
      ],
    );
    final search = _SearchBox(value: _search, onChanged: (v) => setState(() => _search = v));

    final count = _search.isNotEmpty
        ? (filtered.length == 1
            ? '1 result for "{query}"'.trf({'query': _search})
            : '{count} results for "{query}"'.trf({'count': filtered.length, 'query': _search}))
        : (_videos.length == 1
            ? '1 tutorial available'.tr
            : '{count} tutorials available'.trf({'count': _videos.length}));

    return PageFrame(
      children: [
        Breadcrumb(items: [Crumb('Tutorial Videos'.tr)]),
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: heading),
              const SizedBox(width: 16),
              SizedBox(width: 288, child: search),
            ],
          )
        else ...[
          heading,
          const SizedBox(height: 16),
          search,
        ],
        const SizedBox(height: 32),
        if (_error != null) ...[_ErrorBox(message: _error!), const SizedBox(height: 24)],
        if (!_loading && _error == null) ...[
          Text(count, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
          const SizedBox(height: 24),
        ],
        if (_loading)
          _Grid(children: [for (var i = 0; i < 6; i++) const _SkeletonCard()])
        else if (filtered.isEmpty)
          const _NoResults()
        else
          _Grid(
            children: [
              for (final v in filtered) _VideoCard(video: v, onTap: () => context.go('/tutorial-videos/${v.id}')),
            ],
          ),
        const SizedBox(height: 32),
      ],
    );
  }
}

/// grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-6, rows stretched like CSS grid.
class _Grid extends StatelessWidget {
  const _Grid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final cols = twColumns(context, base: 1, sm: 2, lg: 3);
    const gap = 24.0;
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

class _SearchBox extends StatefulWidget {
  const _SearchBox({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  State<_SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<_SearchBox> {
  late final _controller = TextEditingController(text: widget.value);
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final focused = _focus.hasFocus;
    // rounded-lg border py-2.5 pl-9 pr-4 text-sm; focus: ring-2 primary-500.
    return Container(
      height: 42,
      decoration: BoxDecoration(
        color: dark ? AppColors.darkPage : Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: focused ? AppColors.primary500 : (dark ? AppColors.darkBorder : AppColors.gray200),
          width: focused ? 2 : 1,
        ),
      ),
      child: Row(
        children: [
          const SizedBox(width: 12),
          const Icon(LucideIcons.search, size: 16, color: AppColors.gray400),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _controller,
              focusNode: _focus,
              onChanged: widget.onChanged,
              style: twText(14, color: dark ? Tw.white : Tw.gray900),
              decoration: InputDecoration(
                isCollapsed: true, contentPadding: EdgeInsets.zero,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hintText: 'Search...'.tr,
                hintStyle: twText(14, color: Tw.gray400),
              ),
            ),
          ),
          if (widget.value.isNotEmpty)
            Hoverable(
              tooltip: 'Clear search'.tr,
              onTap: () {
                _controller.clear();
                widget.onChanged('');
              },
              builder: (hover) => Icon(LucideIcons.x, size: 16, color: hover ? Tw.gray600 : Tw.gray400),
            ),
          const SizedBox(width: 12),
        ],
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: dark ? Tw.red900.withValues(alpha: .2) : Tw.red50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? Tw.red800 : Tw.red200),
      ),
      child: Text(message, style: twText(14, color: dark ? Tw.red400 : Tw.red600)),
    );
  }
}

class _NoResults extends StatelessWidget {
  const _NoResults();

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 80),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(shape: BoxShape.circle, color: dark ? AppColors.darkCard : Tw.gray100),
            child: const Icon(LucideIcons.video, size: 32, color: Tw.gray400),
          ),
          const SizedBox(height: 16),
          Text(
            'No tutorials found'.tr,
            style: twText(16, weight: FontWeight.w500, color: dark ? Tw.gray400 : Tw.gray600),
          ),
          const SizedBox(height: 4),
          Text('Try a different search term'.tr, style: twText(14, color: dark ? Tw.gray500 : Tw.gray400)),
        ],
      ),
    );
  }
}

class _SkeletonCard extends StatelessWidget {
  const _SkeletonCard();

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final bar = dark ? Tw.gray700 : Tw.gray200;
    Widget line(double f, double h) => FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: f,
      child: Container(
        height: h,
        decoration: BoxDecoration(color: bar, borderRadius: BorderRadius.circular(4)),
      ),
    );
    return Pulse(
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: dark ? AppColors.darkCard : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray100),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: ColoredBox(color: bar),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  line(.75, 16),
                  const SizedBox(height: 8),
                  line(1, 12),
                  const SizedBox(height: 8),
                  line(5 / 6, 12),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A YouTube thumbnail that falls back to hqdefault, then to the black box
/// behind it, as the web `onError` swap does.
class YoutubeThumb extends StatelessWidget {
  const YoutubeThumb({super.key, required this.video, required this.quality});

  final TutorialVideo video;
  final String quality;

  @override
  Widget build(BuildContext context) => Image.network(
    video.thumbnail(quality),
    fit: BoxFit.cover,
    semanticLabel: video.title,
    errorBuilder: (_, _, _) => Image.network(
      video.thumbnail('hqdefault'),
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => const ColoredBox(color: Colors.black),
    ),
  );
}

class _PlayDot extends StatelessWidget {
  const _PlayDot({super.key, required this.size, required this.icon, this.alpha = 1, this.shadow = Tw.shadow});

  final double size;
  final double icon;
  final double alpha;
  final List<BoxShadow> shadow;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: Tw.red600.withValues(alpha: alpha),
      boxShadow: shadow,
    ),
    // ml-1 nudge so the triangle looks centred.
    padding: EdgeInsets.only(left: icon / 8),
    child: Icon(Icons.play_arrow_rounded, size: icon * 1.4, color: Colors.white),
  );
}

class _FreeBadge extends StatelessWidget {
  const _FreeBadge({this.large = false});

  final bool large;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(horizontal: large ? 12 : 8, vertical: large ? 4 : 2),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: .9), borderRadius: BorderRadius.circular(4)),
    child: Text(
      'FREE'.tr,
      style: twText(large ? 12 : 10, weight: FontWeight.w700, color: Tw.gray800),
    ),
  );
}

class _VideoCard extends StatelessWidget {
  const _VideoCard({required this.video, required this.onTap});

  final TutorialVideo video;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: onTap,
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        transform: Matrix4.translationValues(0, hover ? -2 : 0, 0),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: dark ? AppColors.darkCard : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
          boxShadow: hover ? Tw.shadowLg : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: ColoredBox(
                color: Colors.black,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRect(
                      child: AnimatedScale(
                        scale: hover ? 1.05 : 1,
                        duration: const Duration(milliseconds: 300),
                        child: YoutubeThumb(video: video, quality: 'mqdefault'),
                      ),
                    ),
                    const Positioned(top: 12, right: 12, child: _FreeBadge()),
                    Center(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: hover
                            ? const _PlayDot(key: ValueKey('big'), size: 56, icon: 24, shadow: Tw.shadowXl)
                            : const _PlayDot(key: ValueKey('small'), size: 40, icon: 16, alpha: .8),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Expanded: the grid row stretches every card to the tallest, and
            // the footer line sits at the bottom like the web's flex layout.
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      video.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: twText(
                        14,
                        weight: FontWeight.w700,
                        color: hover ? Tw.primary600 : (dark ? Tw.white : Tw.gray900),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      video.description.replaceAll('\r\n', ' '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: twText(12, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 19.5),
                    ),
                    const Spacer(),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            tutorialTimeAgo(video.createdAt),
                            style: twText(10, color: dark ? Tw.gray500 : Tw.gray400),
                          ),
                        ),
                        Text(
                          'WATCH NOW →'.tr,
                          style: twText(10, weight: FontWeight.w500, color: Tw.primary600).copyWith(letterSpacing: .25),
                        ),
                      ],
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

// ── /tutorial-videos/:id ─────────────────────────────────────────────────────

/// (SidebarPages)/tutorial-videos/[id]/page.jsx.
///
/// The web plays the video in a YouTube iframe. The desktop app has no
/// embedded browser, so the play button opens the video on YouTube instead.
class TutorialVideoScreen extends ConsumerStatefulWidget {
  const TutorialVideoScreen({super.key, required this.id});

  final String id;

  @override
  ConsumerState<TutorialVideoScreen> createState() => _TutorialVideoScreenState();
}

class _TutorialVideoScreenState extends ConsumerState<TutorialVideoScreen> {
  TutorialVideo? _video;
  List<TutorialVideo> _related = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(TutorialVideoScreen old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = ref.read(tutorialVideosApiProvider);
    final id = widget.id;
    final results = await Future.wait<Object?>([
      api.fetchById(id).then<Object?>((v) => v, onError: (Object e) => e),
      api.fetchAll().then<Object?>((v) => v, onError: (Object e) => e),
    ]);
    if (!mounted || id != widget.id) return;
    setState(() {
      final video = results[0];
      if (video is TutorialVideo) {
        _video = video;
      } else {
        _error = _messageOf(video!, 'Failed to load tutorial video.'.tr);
      }
      final all = results[1];
      if (all is List<TutorialVideo>) {
        _related = all.where((v) => '${v.id}' != id).take(5).toList();
      }
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    if (_error != null) return _errorView(dark);
    final video = _video;
    if (_loading && video == null) return const Center(child: CircularProgressIndicator());
    if (video == null) return const SizedBox();

    final wide = MediaQuery.sizeOf(context).width >= 1024;
    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Player(video: video),
        const SizedBox(height: 24),
        _About(video: video),
      ],
    );
    final side = _Related(videos: _related);

    return PageFrame(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
          color: Tw.primary600,
          child: Text(
            video.title,
            textAlign: TextAlign.center,
            style: twText(wide ? 30 : 24, weight: FontWeight.w700, color: Colors.white, lineHeight: wide ? 36 : 32),
          ),
        ),
        const SizedBox(height: 32),
        Align(
          alignment: Alignment.centerLeft,
          child: Hoverable(
            onTap: () => context.go('/tutorial-videos'),
            builder: (hover) {
              final color = hover ? (dark ? Tw.gray200 : Tw.primary700) : (dark ? Tw.gray400 : Tw.gray500);
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.chevronLeft, size: 16, color: color),
                  const SizedBox(width: 4),
                  Text(
                    'Back to all tutorials'.tr,
                    style: twText(14, color: color, decoration: hover ? TextDecoration.underline : null),
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 24),
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 2, child: main),
              const SizedBox(width: 32),
              Expanded(child: side),
            ],
          )
        else ...[
          main,
          const SizedBox(height: 32),
          side,
        ],
        const SizedBox(height: 32),
      ],
    );
  }

  Widget _errorView(bool dark) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(shape: BoxShape.circle, color: dark ? Tw.red900.withValues(alpha: .2) : Tw.red50),
          child: const Icon(LucideIcons.circleAlert, size: 32, color: Tw.red500),
        ),
        const SizedBox(height: 16),
        Text(
          _error!,
          style: twText(16, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700),
        ),
        const SizedBox(height: 16),
        Hoverable(
          onTap: () => context.go('/tutorial-videos'),
          builder: (hover) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: hover ? Tw.primary700 : Tw.primary600,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text('Back to Tutorials'.tr, style: twText(14, color: Colors.white)),
          ),
        ),
      ],
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.child, this.radius = 16, this.padding = EdgeInsets.zero});

  final Widget child;
  final double radius;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      padding: padding,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark ? AppColors.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray100),
        boxShadow: Tw.shadowSm,
      ),
      child: child,
    );
  }
}

class _Player extends StatelessWidget {
  const _Player({required this.video});

  final TutorialVideo video;

  @override
  Widget build(BuildContext context) => _Card(
    radius: 8,
    child: AspectRatio(
      aspectRatio: 16 / 9,
      child: Hoverable(
        tooltip: 'Watch on YouTube'.tr,
        onTap: () => AppLinks.openExternal(video.watchUrl),
        builder: (hover) => Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: Colors.black,
              child: YoutubeThumb(video: video, quality: 'maxresdefault'),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              color: Colors.black.withValues(alpha: hover ? .3 : .2),
            ),
            const Positioned(top: 16, right: 16, child: _FreeBadge(large: true)),
            Center(
              child: AnimatedScale(
                scale: hover ? 1.1 : 1,
                duration: const Duration(milliseconds: 200),
                child: const _PlayDot(size: 80, icon: 36, shadow: Tw.shadow2xl),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _About extends StatelessWidget {
  const _About({required this.video});

  final TutorialVideo video;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final lines = video.description.split(RegExp(r'\r?\n')).where((l) => l.isNotEmpty);
    return _Card(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'About this tutorial'.tr,
                  style: twText(18, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900),
                ),
              ),
              Text(
                tutorialTimeAgo(video.createdAt, long: true),
                style: twText(12, color: dark ? Tw.gray500 : Tw.gray400),
              ),
            ],
          ),
          const SizedBox(height: 16),
          for (final (i, line) in lines.indexed) ...[
            if (i > 0) const SizedBox(height: 12),
            SelectableText(line, style: twText(14, color: dark ? Tw.gray400 : Tw.gray600, lineHeight: 22.75)),
          ],
          const SizedBox(height: 20),
          Hoverable(
            onTap: () => AppLinks.openExternal(video.watchUrl),
            builder: (hover) {
              final color = hover ? Tw.red700 : Tw.red600;
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Lucide has no brand marks; Material's smart_display is the YouTube glyph.
                  Icon(Icons.smart_display, size: 20, color: color),
                  const SizedBox(width: 8),
                  Text(
                    'Watch on YouTube'.tr,
                    style: twText(14, weight: FontWeight.w500, color: color),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _Related extends StatelessWidget {
  const _Related({required this.videos});

  final List<TutorialVideo> videos;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'More Tutorials'.tr,
          style: twText(16, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900),
        ),
        const SizedBox(height: 16),
        if (videos.isEmpty)
          Text('No other tutorials available.'.tr, style: twText(14, color: dark ? Tw.gray500 : Tw.gray400))
        else
          for (final (i, v) in videos.indexed) ...[if (i > 0) const SizedBox(height: 12), _RelatedRow(video: v)],
        const SizedBox(height: 16),
        Hoverable(
          onTap: () => context.go('/tutorial-videos'),
          builder: (hover) => Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: hover ? (dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50) : null,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: dark ? Tw.primary700 : AppColors.primary200),
            ),
            child: Text(
              'View All Tutorials'.tr,
              style: twText(14, weight: FontWeight.w500, color: dark ? Tw.primary400 : Tw.primary600),
            ),
          ),
        ),
      ],
    );
  }
}

class _RelatedRow extends StatelessWidget {
  const _RelatedRow({required this.video});

  final TutorialVideo video;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: () => context.go('/tutorial-videos/${video.id}'),
      builder: (hover) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: dark ? AppColors.darkCard : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: dark ? AppColors.darkBorder : (hover ? Tw.gray200 : Tw.gray100)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 112,
                height: 72,
                child: ColoredBox(
                  color: Colors.black,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      AnimatedScale(
                        scale: hover ? 1.05 : 1,
                        duration: const Duration(milliseconds: 200),
                        child: YoutubeThumb(video: video, quality: 'mqdefault'),
                      ),
                      const Center(child: _PlayDot(size: 28, icon: 12, alpha: .8, shadow: [])),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    video.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: twText(
                      12,
                      weight: FontWeight.w600,
                      lineHeight: 16.5,
                      color: hover ? Tw.primary600 : (dark ? Tw.white : Tw.gray900),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    tutorialTimeAgo(video.createdAt, long: true),
                    style: twText(10, color: dark ? Tw.gray500 : Tw.gray400),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
