import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/tw_breakpoints.dart';
import 'audit_widgets.dart';

/// The static showcase under the URL box: tabs/SeoAuditTab.jsx,
/// AccessibilityAuditTab.jsx and PerformanceAuditTab.jsx. All figures are the
/// web's hard-coded sample numbers.

const _g = AppColors.gray50;

// ══ SEO ══════════════════════════════════════════════════════════════════════

class _Idea {
  const _Idea(this.label, this.count, this.color, this.abbr);

  final String label;
  final int count;
  final Color color;
  final String abbr;
}

const _ideas = [
  _Idea(/*tr*/ 'Strategy Ideas', 9, Color(0xFF3B82F6), 'St'),
  _Idea(/*tr*/ 'SERP Features Ideas', 8, Color(0xFFEF4444), 'Sf'),
  _Idea(/*tr*/ 'Backlinks Ideas', 24, Color(0xFF84CC16), 'Ba'),
  _Idea(/*tr*/ 'Semantic Ideas', 21, Color(0xFF38BDF8), 'Se'),
  _Idea(/*tr*/ 'Technical SEO Ideas', 39, Color(0xFFF97316), 'Te'),
  _Idea(/*tr*/ 'Content Ideas', 142, Color(0xFF16A34A), 'Co'),
  _Idea(/*tr*/ 'User Experience Ideas', 12, Color(0xFF6088EC), 'Ux'),
];

const _seoFeatures = [
  (/*tr*/ 'Keyword Optimization Insights', /*tr*/ 'Get suggestions for improving keyword density, relevance, and placement on your pages'),
  (/*tr*/ 'Meta Tag Evaluation', /*tr*/ 'Ensure your meta titles and descriptions are optimized to attract more clicks from search results.'),
  (/*tr*/ 'Content Quality and Readability', /*tr*/ 'Receive feedback on content readability, length, structure, and how well it serves your target audience.'),
  (/*tr*/ 'Internal Linking Analysis', /*tr*/ 'Analyze the effectiveness of your internal linking strategy to enhance page authority and user experience.'),
  (/*tr*/ 'Mobile Friendliness Check', /*tr*/ 'Get insights into how well your page performs on mobile devices and improve your mobile SEO score.'),
  (/*tr*/ 'Page Speed and Performance', /*tr*/ 'Check your page loading speed and receive recommendations to improve user experience and ranking potential.'),
  (/*tr*/ 'Alt Text and Image Optimization', /*tr*/ 'Make sure your images have appropriate alt text, proper file names, and are optimized for SEO.'),
  (/*tr*/ 'Structured Data Implementation', /*tr*/ 'Ensure you are using structured data (schema markup) to boost your search appearance and qualify for rich snippets.'),
  (/*tr*/ 'Heading and Subheading Structure', /*tr*/ 'Evaluate how well your H1, H2, and H3 tags are used to improve structure and keyword relevance.'),
  (/*tr*/ 'Content Duplication Check', /*tr*/ 'Identify and eliminate duplicate content to avoid penalties and improve ranking.'),
  (/*tr*/ 'URL Structure Optimization', /*tr*/ 'Get recommendations on optimizing URL slugs for readability, keyword relevance, and better crawling.'),
  (/*tr*/ 'Competitor Comparison', /*tr*/ 'Compare your on-page SEO efforts to your competitors and see what adjustments can give you an edge.'),
  (/*tr*/ 'Broken Links and Redirects', /*tr*/ 'Find and fix broken links and redirects that can negatively impact your SEO.'),
  (/*tr*/ 'SEO Score and Health Report', /*tr*/ "Receive an overall score based on your page's SEO, along with specific action points to improve it."),
];

class SeoAuditTab extends StatelessWidget {
  const SeoAuditTab({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final total = _ideas.fold<int>(0, (s, c) => s + c.count);
    final wide = MediaQuery.sizeOf(context).width >= 1024;
    final sm = MediaQuery.sizeOf(context).width >= 640;

    final donut = _GlassCard(
      padding: const EdgeInsets.all(24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('TOTAL IDEAS'.tr,
            style: tw(14, 20, weight: FontWeight.w600, spacing: .7, color: dark ? AppColors.gray400 : AppColors.gray500)),
        const SizedBox(height: 24),
        Center(
          child: SizedBox(
            width: 240,
            height: 240,
            child: Stack(alignment: Alignment.center, children: [
              Positioned.fill(child: CustomPaint(painter: _DonutPainter(dark: dark))),
              Column(mainAxisSize: MainAxisSize.min, children: [
                ShaderMask(
                  shaderCallback: (r) => const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.primary, AppColors.primary500],
                  ).createShader(r),
                  child: Text('$total',
                      style: tw(48, 48, weight: FontWeight.w700, color: Colors.white)
                          .copyWith(fontFeatures: const [ui.FontFeature.tabularFigures()])),
                ),
                const SizedBox(height: 4),
                Text('for 24 pages'.tr,
                    style: tw(12, 16, weight: FontWeight.w500, color: dark ? AppColors.gray400 : AppColors.gray500)),
              ]),
            ]),
          ),
        ),
      ]),
    );

    final list = _GlassCard(
      padding: EdgeInsets.all(sm ? 16 : 12),
      child: GridRows(
        columns: twColumns(context, md: 2),
        gap: 6,
        children: [for (final c in _ideas) _IdeaRow(idea: c)],
      ),
    );

    final traffic = _TrafficCard(dark: dark);
    final right = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [list, const SizedBox(height: 24), traffic]);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text("The ideas you'll get".tr,
          textAlign: TextAlign.center,
          style: tw(30, 36, weight: FontWeight.w700, spacing: -.75, color: dark ? Colors.white : AppColors.gray900)),
      const SizedBox(height: 12),
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 672),
          child: Text(
            'Get an exhaustive list of ideas based on competitive analysis that can improve the organic performance of your website.'.tr,
            textAlign: TextAlign.center,
            style: tw(16, 24, color: dark ? AppColors.gray400 : AppColors.gray600),
          ),
        ),
      ),
      const SizedBox(height: 32),
      // rounded-3xl gradient panel with two blurred glows.
      Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          boxShadow: AuditColors.shadowSm,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                  color: dark ? AppColors.gray700.withValues(alpha: .6) : AppColors.gray200.withValues(alpha: .8)),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: dark
                    ? const [AppColors.gray900, AppColors.gray900, AppColors.gray800]
                    : const [Colors.white, _g, AppColors.gray100],
              ),
            ),
            child: Stack(clipBehavior: Clip.hardEdge, children: [
              Positioned(
                top: -96,
                right: -64,
                child: _Glow(size: 256, color: AppColors.primary500.withValues(alpha: .1), blur: 64),
              ),
              Positioned(
                bottom: -112,
                left: -80,
                child: _Glow(size: 256, color: AuditColors.teal400.withValues(alpha: .1), blur: 64),
              ),
              Padding(
                padding: EdgeInsets.all(sm ? 32 : 24),
                child: wide
                    ? IntrinsicHeight(
                        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          SizedBox(width: 340, child: donut),
                          const SizedBox(width: 24),
                          Expanded(child: right),
                        ]),
                      )
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [donut, const SizedBox(height: 24), right]),
              ),
            ]),
          ),
        ),
      ),
      const SizedBox(height: 48),
      GridRows(
        columns: twColumns(context, md: 2),
        gap: 16,
        children: [for (final (t, d) in _seoFeatures) _SeoFeatureCard(title: t.tr, description: d.tr)],
      ),
    ]);
  }
}

/// `rounded-full blur-3xl` decoration.
class _Glow extends StatelessWidget {
  const _Glow({required this.size, required this.color, required this.blur});

  final double size;
  final Color color;
  final double blur;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur, tileMode: TileMode.decal),
          child: Container(width: size, height: size, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        ),
      );
}

/// `rounded-2xl border border-gray-200/70 bg-white/80 backdrop-blur-sm shadow-sm`.
class _GlassCard extends StatelessWidget {
  const _GlassCard({required this.child, required this.padding});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: dark ? AppColors.gray900.withValues(alpha: .7) : Colors.white.withValues(alpha: .8),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dark ? AppColors.gray700.withValues(alpha: .6) : AppColors.gray200.withValues(alpha: .7)),
        boxShadow: AuditColors.shadowSm,
      ),
      child: child,
    );
  }
}

/// The SVG donut: viewBox 200, r=70, stroke 26, round caps, 3px gaps,
/// rotated so it starts at 12 o'clock. Drawn at 240px.
class _DonutPainter extends CustomPainter {
  const _DonutPainter({required this.dark});

  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 200;
    canvas.save();
    canvas.scale(scale);
    const center = Offset(100, 100);
    const r = 70.0;
    const c = 2 * math.pi * r;
    const gap = 3.0;
    final total = _ideas.fold<int>(0, (s, i) => s + i.count);
    final rect = Rect.fromCircle(center: center, radius: r);

    canvas.drawCircle(
      center,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 26
        ..color = dark ? AppColors.gray800 : AppColors.gray100,
    );

    var prev = 0;
    for (final idea in _ideas) {
      final offset = prev / total * c;
      final length = math.max(idea.count / total * c - gap, 1.0);
      prev += idea.count;
      canvas.drawArc(
        rect,
        -math.pi / 2 + offset / r,
        length / r,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 26
          ..strokeCap = StrokeCap.round
          ..color = idea.color,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DonutPainter old) => old.dark != dark;
}

class _IdeaRow extends StatelessWidget {
  const _IdeaRow({required this.idea});

  final _Idea idea;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: hover ? (dark ? AppColors.gray800.withValues(alpha: .6) : _g) : null,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(children: [
          AnimatedScale(
            scale: hover ? 1.05 : 1,
            duration: const Duration(milliseconds: 150),
            child: Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: idea.color,
                borderRadius: BorderRadius.circular(8),
                boxShadow: AuditColors.shadowSm,
              ),
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white.withValues(alpha: .2)),
              ),
              child: Text(idea.abbr, style: tw(12, 16, weight: FontWeight.w700, color: Colors.white)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(idea.label.tr,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tw(14, 20, weight: FontWeight.w500, color: dark ? AppColors.gray300 : AppColors.gray700)),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: dark ? AppColors.gray800 : AppColors.gray100,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text('${idea.count}',
                style: tw(14, 20, weight: FontWeight.w600, color: dark ? AppColors.gray100 : AppColors.gray900)
                    .copyWith(fontFeatures: const [ui.FontFeature.tabularFigures()])),
          ),
        ]),
      ),
    );
  }
}

class _TrafficCard extends StatelessWidget {
  const _TrafficCard({required this.dark});

  final bool dark;

  @override
  Widget build(BuildContext context) {
    Widget bar(String label, String value, double fraction, List<Color> colors) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(child: Text(label, style: tw(14, 20, color: dark ? AppColors.gray400 : AppColors.gray600))),
              Text(value,
                  style: tw(14, 20, weight: FontWeight.w600, color: dark ? Colors.white : AppColors.gray900)
                      .copyWith(fontFeatures: const [ui.FontFeature.tabularFigures()])),
            ]),
            const SizedBox(height: 8),
            Container(
              height: 10,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: dark ? AppColors.gray700.withValues(alpha: .7) : AppColors.gray200.withValues(alpha: .8),
                borderRadius: BorderRadius.circular(999),
              ),
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: fraction,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    gradient: LinearGradient(colors: colors),
                  ),
                ),
              ),
            ),
          ],
        );

    return Container(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), boxShadow: AuditColors.shadowSm),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: dark ? AuditColors.teal800.withValues(alpha: .6) : AuditColors.teal200.withValues(alpha: .7)),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: dark
                  ? [AuditColors.teal900.withValues(alpha: .25), AuditColors.emerald900.withValues(alpha: .1)]
                  : [AuditColors.teal50, AuditColors.emerald50.withValues(alpha: .6)],
            ),
          ),
          child: Stack(children: [
            Positioned(
              top: -64,
              right: -40,
              child: _Glow(size: 160, color: AuditColors.teal400.withValues(alpha: .15), blur: 40),
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Our ideas may help you increase your organic traffic'.tr,
                    style: tw(14, 20, color: dark ? AppColors.gray300 : AppColors.gray700)),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ShaderMask(
                    shaderCallback: (r) => LinearGradient(
                      colors: dark
                          ? const [AuditColors.teal300, AuditColors.emerald300]
                          : const [AuditColors.teal600, AuditColors.emerald500],
                    ).createShader(r),
                    child: Text('Over 240%'.tr, style: tw(36, 40, weight: FontWeight.w700, color: Colors.white)),
                  ),
                ),
                const SizedBox(height: 20),
                bar('Current'.tr, '300K', .42, const [AppColors.primary500, AppColors.primary]),
                const SizedBox(height: 16),
                bar('Potential'.tr, '720K', 1, const [AuditColors.teal500, AuditColors.emerald500]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _SeoFeatureCard extends StatelessWidget {
  const _SeoFeatureCard({required this.title, required this.description});

  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    // cursor-pointer with no click handler, like the web.
    return Hoverable(
      onTap: () {},
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        transform: Matrix4.translationValues(0, hover ? -2 : 0, 0),
        decoration: BoxDecoration(
          color: dark ? AppColors.gray900.withValues(alpha: .6) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: hover
                ? AppColors.primary500.withValues(alpha: .5)
                : (dark ? AppColors.gray700.withValues(alpha: .6) : AppColors.gray200.withValues(alpha: .8)),
          ),
          boxShadow: hover
              ? [
                  BoxShadow(color: AppColors.primary.withValues(alpha: .05), blurRadius: 15, offset: const Offset(0, 10), spreadRadius: -3),
                  BoxShadow(color: AppColors.primary.withValues(alpha: .05), blurRadius: 6, offset: const Offset(0, 4), spreadRadius: -4),
                ]
              : AuditColors.shadowSm,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: Stack(children: [
            Positioned.fill(
              child: AnimatedOpacity(
                opacity: hover || kTouchUi ? 1 : 0,
                duration: const Duration(milliseconds: 300),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [AppColors.primary500.withValues(alpha: .06), AppColors.primary500.withValues(alpha: 0)],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              top: 20,
              bottom: 20,
              child: AnimatedOpacity(
                opacity: hover || kTouchUi ? 1 : 0,
                duration: const Duration(milliseconds: 300),
                child: Container(
                  width: 2,
                  decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(999)),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: hover ? AppColors.primary : AppColors.primary.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(LucideIcons.circleCheck,
                      size: 18, color: hover ? Colors.white : (dark ? AppColors.primary500 : AppColors.primary)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title,
                        style: tw(16, 24,
                            weight: FontWeight.w600,
                            spacing: -.4,
                            color: hover
                                ? (dark ? AppColors.primary500 : AppColors.primary)
                                : (dark ? Colors.white : AppColors.gray900))),
                    const SizedBox(height: 6),
                    Text(description, style: tw(12, 19.5, color: dark ? AppColors.gray400 : AppColors.gray600)),
                  ]),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

// ══ Shared: the plain feature cards on the other two tabs ════════════════════

/// `bg-gray-100 dark:bg-gray-800 rounded-xl py-6 px-3 cursor-pointer`.
class _PlainFeatureCard extends StatelessWidget {
  const _PlainFeatureCard({required this.title, required this.description});

  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Hoverable(
      onTap: () {},
      builder: (_) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
        decoration: BoxDecoration(
          color: dark ? AppColors.gray800 : AppColors.gray100,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(padding: EdgeInsets.only(top: 2), child: FilledCheckCircle()),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: tw(16, 24, weight: FontWeight.w600, color: dark ? Colors.white : AppColors.gray900)),
              const SizedBox(height: 8),
              Text(description, style: tw(12, 16, color: dark ? AppColors.gray400 : AppColors.gray600)),
            ]),
          ),
        ]),
      ),
    );
  }
}

Widget _intro(BuildContext context, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 48),
      child: Text(text,
          textAlign: TextAlign.center,
          style: tw(16, 24, color: context.isDark ? AppColors.gray400 : AppColors.gray600)),
    );

/// `bg-gray-100 dark:bg-gray-800 rounded-2xl p-8 mb-12 border`.
Widget _panel(BuildContext context, Widget child) {
  final dark = context.isDark;
  return Container(
    margin: const EdgeInsets.only(bottom: 48),
    padding: const EdgeInsets.all(32),
    decoration: BoxDecoration(
      color: dark ? AppColors.gray800 : AppColors.gray100,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: dark ? AppColors.gray700 : AppColors.gray200),
    ),
    child: child,
  );
}

/// `bg-white dark:bg-gray-900 rounded-xl p-6`.
Widget _whiteBox(BuildContext context, Widget child) => Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: context.isDark ? AppColors.gray900 : Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: child,
    );

// ══ Performance ══════════════════════════════════════════════════════════════

const _performanceScore = 58;

const _metrics = [
  (/*tr*/ 'First Contentful Paint', '7.1 s', false),
  (/*tr*/ 'Largest Contentful Paint', '12.0 s', false),
  (/*tr*/ 'Total Blocking Time', '0 ms', true),
  (/*tr*/ 'Cumulative Layout Shift', '0.004', true),
  (/*tr*/ 'Speed Index', '7.1 s', false),
];

const _performanceFeatures = [
  (/*tr*/ 'Page Load Time Analysis', /*tr*/ "Measure and analyze your website's load time to identify bottlenecks and improve user experience."),
  (/*tr*/ 'Core Web Vitals Audit', /*tr*/ "Evaluate your site's performance across Core Web Vitals: Largest Contentful Paint (LCP), First Input Delay (FID), and Cumulative Layout Shift (CLS)."),
  (/*tr*/ 'Server Response Time (TTFB)', /*tr*/ 'Check Time to First Byte (TTFB) to see how quickly your server responds to user requests and optimize for faster delivery.'),
  (/*tr*/ 'JavaScript and CSS Minification', /*tr*/ 'Audit your site for unnecessary JavaScript and CSS bloat, and minify these resources to improve load times and performance.'),
  (/*tr*/ 'Image Optimization', /*tr*/ 'Analyze image file sizes and formats to ensure they are compressed and optimized for faster loading without sacrificing quality.'),
  (/*tr*/ 'Render-Blocking Resources', /*tr*/ 'Identify and eliminate render-blocking JavaScript and CSS that delay your page from rendering quickly.'),
  (/*tr*/ 'Lazy Loading of Images and Videos', /*tr*/ 'Ensure that off-screen images and videos load only when necessary to reduce initial page load time.'),
  (/*tr*/ 'Caching Strategy Review', /*tr*/ 'Review your caching strategy to ensure assets like images, scripts, and stylesheets are properly cached for faster return visits.'),
  (/*tr*/ 'Content Delivery Network (CDN) Integration', /*tr*/ 'Check whether your site is leveraging a CDN to deliver content more quickly to users faster, regardless of their geographic location.'),
  (/*tr*/ 'Third-Party Script Management', /*tr*/ 'Audit third-party scripts (such as ads, analytics, social plugins) and assess their impact on performance, Remove or optimize where necessary.'),
  (/*tr*/ 'Mobile Performance Optimization', /*tr*/ 'Test and optimize your website for mobile performance, ensuring quick load times and responsiveness across all devices.'),
  (/*tr*/ 'HTTP Requests Minimization', /*tr*/ 'Reduce the number of HTTP requests made to your website by combining files and optimizing resource loading.'),
  (/*tr*/ 'Database Query Optimization', /*tr*/ 'Analyze and optimize database queries to prevent slow delays and reduce server load times.'),
  (/*tr*/ 'DNS Lookup Speed', /*tr*/ 'Measure DNS lookup times and optimize your DNS settings for faster response times across the globe.'),
  (/*tr*/ 'Font Optimization', /*tr*/ 'Review your use of web fonts and ensure they are loaded efficiently by reducing font sizes and delivering pre-critical fonts.'),
  (/*tr*/ 'Compression (GZIP and Brotli)', /*tr*/ 'Check if GZIP or Brotli compression is enabled on your site to reduce the size of text-based files and accelerate delivery.'),
  (/*tr*/ 'Time to Interactive (TTI)', /*tr*/ 'Measure Time to Interactive (TTI) to assess how quickly users can interact with your page, and reduce unnecessary delays.'),
  (/*tr*/ 'Third-Party API Response Time', /*tr*/ 'Monitor third-party API response times and ensure their response times are optimized to avoid delays in loading important content.'),
  (/*tr*/ 'Comprehensive Performance Report', /*tr*/ 'Receive a detailed audit report with actionable steps to improve speed, efficiency, and user experience across your entire site.'),
  (/*tr*/ 'Monitoring and Alerts Setup', /*tr*/ 'Set up continuous performance monitoring and alerts to detect and address performance issues as soon as they occur.'),
];

Color _scoreColor(int score) => score >= 90
    ? AuditColors.green600
    : score >= 50
        ? AuditColors.orange500
        : AuditColors.red600;

class PerformanceAuditTab extends StatelessWidget {
  const PerformanceAuditTab({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    const link = AuditColors.blue600;
    final muted = dark ? AppColors.gray400 : AppColors.gray600;

    Widget dot(Color c) => Container(width: 12, height: 12, decoration: BoxDecoration(color: c, shape: BoxShape.circle));
    Widget legend(Color c, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
          dot(c),
          const SizedBox(width: 8),
          Text(label, style: tw(14, 20, color: dark ? AppColors.gray300 : AppColors.gray700)),
        ]);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _intro(context,
          "Unlock detailed recommendations to enhance your website's speed, optimize responsiveness, and improve user engagement for a seamless browsing experience.".tr),
      _panel(
        context,
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 672),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Column(children: [
                SizedBox(
                  width: 160,
                  height: 160,
                  child: Stack(alignment: Alignment.center, children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: ScoreRingPainter(
                          score: _performanceScore,
                          track: dark ? AppColors.gray700 : AppColors.gray300,
                          color: _scoreColor(_performanceScore),
                        ),
                      ),
                    ),
                    Text('$_performanceScore',
                        style: tw(36, 40, weight: FontWeight.w700, color: _scoreColor(_performanceScore))),
                  ]),
                ),
                const SizedBox(height: 16),
                Text('Performance'.tr, style: tw(24, 32, weight: FontWeight.w700, color: dark ? Colors.white : AppColors.gray900)),
                const SizedBox(height: 8),
                Text.rich(
                  TextSpan(style: tw(14, 20, color: muted), children: [
                    // One whole sentence for translators; the links are placeholders.
                    for (final part in 'Values are estimated and may vary. The {score} directly from these metrics. {calculator}.'
                        .tr
                        .splitMapJoin(RegExp(r'\{(score|calculator)\}'), onMatch: (m) => '\u0000${m[0]}\u0000', onNonMatch: (t) => t)
                        .split('\u0000'))
                      if (part == '{score}')
                        _linkSpan('performance score is calculated'.tr, link)
                      else if (part == '{calculator}')
                        _linkSpan('See calculator'.tr, link)
                      else if (part.isNotEmpty)
                        TextSpan(text: part),
                  ]),
                  textAlign: TextAlign.center,
                ),
              ]),
              const SizedBox(height: 32),
              Wrap(alignment: WrapAlignment.center, spacing: 24, runSpacing: 8, children: [
                legend(AuditColors.red600, '0-49'),
                legend(AuditColors.orange500, '50-89'),
                legend(AuditColors.green600, '90-100'),
              ]),
              const SizedBox(height: 32),
              _whiteBox(
                context,
                Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('METRICS'.tr, style: tw(18, 28, weight: FontWeight.w700, color: dark ? Colors.white : AppColors.gray900)),
                  const SizedBox(height: 16),
                  GridRows(columns: 2, gap: 24, children: [
                    for (final (label, value, ok) in _metrics)
                      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          dot(ok ? AuditColors.green600 : AuditColors.red600),
                          const SizedBox(width: 8),
                          Flexible(child: Text(label.tr, style: tw(14, 20, color: dark ? AppColors.gray300 : AppColors.gray700))),
                        ]),
                        const SizedBox(height: 4),
                        Text(value,
                            style: tw(24, 32, weight: FontWeight.w700, color: ok ? AuditColors.green600 : AuditColors.red600)),
                      ]),
                  ]),
                ]),
              ),
            ]),
          ),
        ),
      ),
      GridRows(
        columns: twColumns(context, md: 2),
        gap: 24,
        children: [for (final (t, d) in _performanceFeatures) _PlainFeatureCard(title: t.tr, description: d.tr)],
      ),
    ]);
  }

  /// `<a href="#" className="text-blue-600 hover:underline">` — goes nowhere.
  static InlineSpan _linkSpan(String text, Color color) => WidgetSpan(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        child: Hoverable(
          onTap: () {},
          builder: (hover) =>
              Text(text, style: tw(14, 20, color: color, decoration: hover ? TextDecoration.underline : null)),
        ),
      );
}

/// The 160px score ring: r=70, stroke 12, dasharray `score/100*440 440`,
/// round caps, starting at 12 o'clock.
class ScoreRingPainter extends CustomPainter {
  const ScoreRingPainter({required this.score, required this.track, required this.color});

  final int score;
  final Color track;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const center = Offset(80, 80);
    const r = 70.0;
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12;
    canvas.drawCircle(center, r, base..color = track);
    final length = math.min(score / 100 * 440, 2 * math.pi * r);
    if (length <= 0) return;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: r),
      -math.pi / 2,
      length / r,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 12
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(ScoreRingPainter old) => old.score != score || old.track != track || old.color != color;
}

// ══ Accessibility ════════════════════════════════════════════════════════════

const _issueCategories = [
  (/*tr*/ 'Readability', 231, AuditColors.blue600),
  (/*tr*/ 'Graphics', 80, AuditColors.blue500),
  (/*tr*/ 'Clickables', 37, AuditColors.blue400),
  (/*tr*/ 'General', 3, AuditColors.blue700),
  (/*tr*/ 'Titles', 1, AuditColors.blue500),
  (/*tr*/ 'Orientation', 1, AuditColors.blue400),
  (/*tr*/ 'Document', 1, AuditColors.blue600),
  (/*tr*/ 'Menus', 0, AuditColors.blue500),
  (/*tr*/ 'Forms', 0, AuditColors.blue400),
  (/*tr*/ 'Carousels', 0, AuditColors.blue600),
  (/*tr*/ 'Tables', 0, AuditColors.blue500),
];

const _accessibilityFeatures = [
  (/*tr*/ 'Compliance with WCAG Guidelines', /*tr*/ 'Get suggestions for improving keyword density, relevance, and placement on your pages'),
  (/*tr*/ 'Keyboard Navigation and Focus Management', /*tr*/ 'Check if all elements on your page can be accessed using only the keyboard, including proper focus management.'),
  (/*tr*/ 'Screen Reader Compatibility', /*tr*/ 'Ensure your content is readable and navigable by popular screen readers such as JAWS, NVDA, and VoiceOver.'),
  (/*tr*/ 'Alt Text and Non-Text Content', /*tr*/ 'Evaluate whether your images, videos, and other non-text content have proper alt text or transcripts for accessibility.'),
  (/*tr*/ 'Color Contrast and Visual Impairment', /*tr*/ "Test your site's color contrast ratios to ensure readability for users with visual impairments and color blindness."),
  (/*tr*/ 'Accessible Forms and Inputs', /*tr*/ "Audit form fields and input elements for labels, focus order, and error messages to ensure they're fully accessible."),
  (/*tr*/ 'Semantic HTML and ARIA Landmarks', /*tr*/ 'Ensure correct use of HTML5 elements and ARIA landmarks to enhance accessibility and improve screen reader experience.'),
  (/*tr*/ 'Text Resizing and Zoom', /*tr*/ 'Test if your content remains readable and functional when text is resized or zoomed in by users.'),
  (/*tr*/ 'Accessible Rich Media', /*tr*/ 'Check your videos, audio, and animations for captions, transcripts, and accessible player controls.'),
  (/*tr*/ 'Skip Links and Bypass Blocks', /*tr*/ 'Make sure users can skip repetitive content and navigate directly to main content or important sections.'),
  (/*tr*/ 'CAccessible Error Handling', /*tr*/ 'Review your forms and input validation for user-friendly error messages that are easily accessible.'),
  (/*tr*/ 'Mobile Accessibility Audit', /*tr*/ "Test your site's accessibility on mobile devices, ensuring it follows best practices for touchscreens and small screens."),
  (/*tr*/ 'Focus Indicators and Visible Navigation', /*tr*/ 'Ensure your website provides clear and visible focus indicators, so users can see where they are while navigating.'),
  (/*tr*/ 'Animations, Pop-Ups, and Motion Sensitivity', /*tr*/ 'Audit animations and interactive elements for users sensitive to motion, and ensure there are options to pause or disable them.'),
  (/*tr*/ 'Language and Readability', /*tr*/ "Review your site's language, ensuring it's clear and easy to understand, and includes accessible reading tags."),
  (/*tr*/ 'Accessible Tables and Data Representation', /*tr*/ 'Audit your table markup for appropriate headers, captions, and structure, ensuring they are well-structured and understandable for assistive technology.'),
  (/*tr*/ 'Accessible CAPTCHA Alternatives', /*tr*/ 'Evaluate the accessibility of CAPTCHA tests, ensuring users with disabilities can bypass or easily solve them.'),
  (/*tr*/ '1Live Chat and Customer Support Accessibility', /*tr*/ 'Ensure that live chat and customer support interfaces can be easily accessed and used, including those with assistive technology.'),
  (/*tr*/ 'Audit Report and Compliance Roadmap', /*tr*/ 'Receive a detailed audit report with actionable recommendations and a compliance roadmap, including actionable steps to achieve compliance with accessibility standards.'),
];

class AccessibilityAuditTab extends StatelessWidget {
  const AccessibilityAuditTab({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final heading = dark ? Colors.white : AppColors.gray900;

    Widget bubble(double size, Color color, String value, double valueSize, double valueLh, String label, double labelSize) =>
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(value, style: tw(valueSize, valueLh, weight: FontWeight.w700, color: Colors.white)),
            const SizedBox(height: 4),
            Text(label, style: tw(labelSize, labelSize == 14 ? 20 : 16, color: Colors.white)),
          ]),
        );

    final severity = _whiteBox(
      context,
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Issue severity'.tr, style: tw(20, 28, weight: FontWeight.w700, color: heading)),
        const SizedBox(height: 32),
        SizedBox(
          height: 256,
          child: LayoutBuilder(builder: (context, c) {
            final w = c.maxWidth;
            return Stack(clipBehavior: Clip.none, children: [
              Positioned(
                left: w * .30,
                top: 256 * .20,
                child: bubble(192, dark ? AuditColors.blue800 : AuditColors.blue900, '288', 48, 48, 'Severe'.tr, 14),
              ),
              Positioned(
                left: w * .15,
                bottom: 256 * .10,
                child: bubble(112, AuditColors.blue600, '65', 30, 36, 'Moderate'.tr, 12),
              ),
              Positioned(
                right: w * .25,
                bottom: 256 * .15,
                child: bubble(64, AuditColors.blue400, '1', 20, 28, 'Mild'.tr, 12),
              ),
            ]);
          }),
        ),
      ]),
    );

    final categories = _whiteBox(
      context,
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Issues detected by category'.tr, style: tw(20, 28, weight: FontWeight.w700, color: heading)),
        const SizedBox(height: 24),
        GridRows(columns: 2, gap: 16, children: [
          for (final (label, count, color) in _issueCategories)
            Row(children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
                child: Text('$count', style: tw(12, 16, weight: FontWeight.w700, color: Colors.white)),
              ),
              const SizedBox(width: 12),
              Flexible(child: Text(label.tr, style: tw(14, 20, color: dark ? AppColors.gray300 : AppColors.gray700))),
            ]),
        ]),
      ]),
    );

    final cols = twColumns(context, md: 2);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _intro(context,
          'Conduct a thorough web accessibility audit to ensure your website meets ADA and WCAG standards, providing a seamless and user-friendly experience for all visitors, regardless of their abilities.'.tr),
      _panel(
        context,
        cols == 2
            ? IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: severity),
                  const SizedBox(width: 48),
                  Expanded(child: categories),
                ]),
              )
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [severity, const SizedBox(height: 48), categories]),
      ),
      GridRows(
        columns: cols,
        gap: 24,
        children: [for (final (t, d) in _accessibilityFeatures) _PlainFeatureCard(title: t.tr, description: d.tr)],
      ),
    ]);
  }
}
