import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/tw_breakpoints.dart';
import 'audit_api.dart';
import 'audit_report.dart';
import 'audit_widgets.dart';

/// modals/SeoAuditModal.jsx, PerformanceAuditModal.jsx and
/// AccessibilityAuditModal.jsx: one widget, three configurations.

class _Spec {
  const _Spec({
    required this.title,
    required this.reportName,
    required this.emptySubtitle,
    required this.phases,
    required this.thresholds,
    required this.step,
    required this.tickMs,
    required this.autoStartMs,
    required this.cards,
    required this.readyTitle,
    required this.readyText,
    required this.startLabel,
    required this.loadingLabel,
    required this.errorFallback,
    required this.green,
    this.icon = false,
    this.phaseCard = true,
    this.progressBar = false,
    this.cardGrid = false,
    this.shimmerStep = .2,
    this.scanVia = .2,
  });

  final String title;

  /// The title without " Report", for "The full … report opens in your browser".
  final String reportName;
  final String emptySubtitle;
  final List<String> phases;

  /// Progress at which phase i advances to i+1.
  final List<double> thresholds;
  final double step;
  final int tickMs;
  final int autoStartMs;
  final List<(int, String)> cards;
  final String readyTitle;
  final String readyText;
  final String startLabel;
  final String loadingLabel;
  final String errorFallback;

  /// The performance modal is green, the other two blue.
  final bool green;

  /// The Accessibility icon in the title, badge and ready state.
  final bool icon;

  /// The big card with the preview and the phase list (not on performance).
  final bool phaseCard;
  final bool progressBar;
  final bool cardGrid;
  final double shimmerStep;
  final double scanVia;
}

const _specs = {
  AuditKind.seo: _Spec(
    title: /*tr*/ 'SEO Audit Report',
    reportName: /*tr*/ 'SEO Audit',
    emptySubtitle: /*tr*/ 'Enter URL to start audit',
    phases: [
      /*tr*/ 'Scanning your website...',
      /*tr*/ 'Evaluating accessibility requirements...',
      /*tr*/ 'Evaluating Clickables...',
      /*tr*/ 'Evaluating Titles...',
      /*tr*/ 'Evaluating Content...',
      /*tr*/ 'Compiling recommendations...',
    ],
    thresholds: [20, 40, 60, 80, 95],
    step: 1.2,
    tickMs: 60,
    autoStartMs: 70,
    cards: [(2, /*tr*/ 'Evaluating Clickables...'), (3, /*tr*/ 'Evaluating Titles...'), (4, /*tr*/ 'Evaluating Content...')],
    readyTitle: /*tr*/ 'Ready to Audit',
    readyText: /*tr*/ 'Enter a website URL below and click "Start SEO Audit" to get a full analysis.',
    startLabel: /*tr*/ 'Start SEO Audit',
    loadingLabel: /*tr*/ 'Auditing...',
    errorFallback: /*tr*/ 'Audit failed. Please try again.',
    green: false,
  ),
  AuditKind.performance: _Spec(
    title: /*tr*/ 'Performance Optimization Audit',
    reportName: /*tr*/ 'Performance Optimization Audit',
    emptySubtitle: /*tr*/ 'Enter URL to start audit',
    phases: [
      /*tr*/ 'Scanning your website...',
      /*tr*/ 'Measuring page load speed...',
      /*tr*/ 'Analyzing resource optimization...',
      /*tr*/ 'Evaluating caching strategies...',
      /*tr*/ 'Checking image compression...',
      /*tr*/ 'Compiling performance report...',
    ],
    thresholds: [20, 40, 60, 80, 95],
    step: 1.2,
    tickMs: 60,
    autoStartMs: 50,
    cards: [
      (1, /*tr*/ 'Measuring page load speed...'),
      (2, /*tr*/ 'Analyzing resource optimization...'),
      (3, /*tr*/ 'Evaluating caching strategies...'),
    ],
    readyTitle: /*tr*/ 'Ready to Analyze',
    readyText:
        /*tr*/ 'Enter a website URL below and click "Start Performance Audit" to analyze loading speed and optimization.',
    startLabel: /*tr*/ 'Start Performance Audit',
    loadingLabel: /*tr*/ 'Analyzing...',
    errorFallback: /*tr*/ 'Audit failed. Please try again.',
    green: true,
    phaseCard: false,
  ),
  AuditKind.accessibility: _Spec(
    title: /*tr*/ 'Web Accessibility Audit Report',
    reportName: /*tr*/ 'Web Accessibility Audit',
    emptySubtitle: /*tr*/ 'Enter URL to start accessibility audit',
    phases: [
      /*tr*/ 'Preparing accessibility scan...',
      /*tr*/ 'Analyzing page structure...',
      /*tr*/ 'Evaluating ARIA landmarks...',
      /*tr*/ 'Testing keyboard navigation...',
      /*tr*/ 'Checking color contrast ratios...',
      /*tr*/ 'Validating screen reader compatibility...',
      /*tr*/ 'Compiling WCAG compliance report...',
    ],
    thresholds: [15, 30, 45, 60, 75, 90],
    step: 1.0,
    tickMs: 70,
    autoStartMs: 70,
    cards: [
      (2, /*tr*/ 'Evaluating ARIA Landmarks'),
      (3, /*tr*/ 'Testing Keyboard Navigation'),
      (4, /*tr*/ 'Checking Color Contrast'),
      (5, /*tr*/ 'Validating Screen Readers'),
    ],
    readyTitle: /*tr*/ 'Ready to Audit Accessibility',
    readyText:
        /*tr*/ 'Enter a website URL to check WCAG compliance, keyboard navigation, screen reader compatibility, and more.',
    startLabel: /*tr*/ 'Start Accessibility Audit',
    loadingLabel: /*tr*/ 'Auditing...',
    errorFallback: /*tr*/ 'Accessibility audit failed. Please try again.',
    green: false,
    icon: true,
    progressBar: true,
    cardGrid: true,
    shimmerStep: .15,
    scanVia: .3,
  ),
};

/// Opens the audit modal for [kind]; it starts auditing [websiteUrl] at once.
Future<void> showAuditModal(BuildContext context, {required AuditKind kind, required String websiteUrl}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.transparent,
    barrierLabel: 'Audit'.tr,
    transitionDuration: const Duration(milliseconds: 120),
    pageBuilder: (context, _, _) => SafeArea(child: AuditModal(kind: kind, websiteUrl: websiteUrl)),
    transitionBuilder: (context, animation, _, child) => FadeTransition(opacity: animation, child: child),
  );
}

class AuditModal extends ConsumerStatefulWidget {
  const AuditModal({super.key, required this.kind, required this.websiteUrl});

  final AuditKind kind;
  final String websiteUrl;

  @override
  ConsumerState<AuditModal> createState() => _AuditModalState();
}

class _AuditModalState extends ConsumerState<AuditModal> with TickerProviderStateMixin {
  late final _Spec _spec = _specs[widget.kind]!;
  late final _url = TextEditingController(text: widget.websiteUrl);
  final _focus = FocusNode(debugLabel: 'audit modal');

  bool _scanning = false;
  AuditReport? _result;
  String? _error;
  int _phase = 0;
  double _progress = 0;

  Timer? _autoStart;
  Timer? _ticker;
  int _run = 0;

  /// Elapsed seconds for the shimmer bars (60s loop, a multiple of 2s).
  late final _clock = AnimationController(vsync: this, lowerBound: 0, upperBound: 60, duration: const Duration(seconds: 60))
    ..repeat();

  @override
  void initState() {
    super.initState();
    final initial = widget.websiteUrl.trim();
    if (initial.isNotEmpty) {
      _url.text = initial;
      _autoStart = Timer(Duration(milliseconds: _spec.autoStartMs), () => _start(initial));
    }
    _url.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_focus.hasFocus) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _autoStart?.cancel();
    _ticker?.cancel();
    _clock.dispose();
    _url.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _tick() {
    setState(() {
      final next = math.min(100.0, _progress + _spec.step);
      if (_phase < _spec.thresholds.length && next >= _spec.thresholds[_phase]) _phase++;
      _progress = next;
    });
  }

  Future<void> _start([String? override]) async {
    final url = ((override != null && override.isNotEmpty) ? override : _url.text).trim();
    if (url.isEmpty) {
      setState(() => _error = 'Please enter a valid website URL'.tr);
      return;
    }
    final run = ++_run;
    setState(() {
      _error = null;
      _result = null;
      _scanning = true;
      _progress = 0;
      _phase = 0;
    });
    _ticker?.cancel();
    _ticker = Timer.periodic(Duration(milliseconds: _spec.tickMs), (_) => _tick());

    AuditReport? report;
    String? failure;
    try {
      report = await ref.read(auditApiProvider).runAudit(widget.kind, url);
    } on AuditFailure catch (e) {
      failure = e.message;
    } catch (e) {
      failure = '$e';
    }
    if (!mounted || run != _run) return;
    _ticker?.cancel();
    setState(() {
      _scanning = false;
      _progress = 100;
      if (report != null) {
        _result = report;
      } else {
        _error = (failure == null || failure.isEmpty) ? _spec.errorFallback.tr : failure;
      }
    });
  }

  void _close() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final size = MediaQuery.sizeOf(context);

    final Widget body;
    if (_scanning) {
      body = _ScanView(spec: _spec, url: _url.text, phase: _phase, progress: _progress);
    } else if (_error != null) {
      body = _ErrorView(spec: _spec, message: _error!, onRetry: () => _start());
    } else if (_result == null) {
      body = _ReadyView(spec: _spec, controller: _url, loading: _scanning, onStart: () => _start());
    } else {
      body = _ReportView(kind: widget.kind, spec: _spec, report: _result!, url: _url.text);
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (!_scanning) Navigator.of(context).maybePop();
        },
      },
      child: Focus(
        focusNode: _focus,
        child: ScaffoldMessenger(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: Stack(children: [
              // fixed inset-0 bg-black/65 backdrop-blur-sm (no click-to-close).
              Positioned.fill(
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                  child: const ColoredBox(color: Color(0xA6000000)),
                ),
              ),
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: ShimmerClock(
                    notifier: _clock,
                    child: Container(
                      width: math.min(1280, size.width - 32),
                      height: size.height * .94,
                      decoration: BoxDecoration(
                        color: dark ? AppColors.gray900 : Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: dark ? AppColors.gray700 : AppColors.gray200),
                        boxShadow: AuditColors.shadow2xl,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(15),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          _Header(spec: _spec, url: _url.text, onClose: _close),
                          Expanded(child: body),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.spec, required this.url, required this.onClose});

  final _Spec spec;
  final String url;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final title = Text(spec.title.tr, style: tw(24, 32, weight: FontWeight.w700, color: dark ? Colors.white : AppColors.gray900));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: dark ? AppColors.gray700 : AppColors.gray200))),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (spec.icon)
              Row(children: [
                Icon(LucideIcons.accessibility, size: 28, color: dark ? AuditColors.blue400 : AuditColors.blue600),
                const SizedBox(width: 12),
                Flexible(child: title),
              ])
            else
              title,
            const SizedBox(height: 4),
            Text(url.isNotEmpty ? url : spec.emptySubtitle.tr,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tw(14, 20, weight: FontWeight.w500, color: dark ? AppColors.gray400 : AppColors.gray500)),
          ]),
        ),
        const SizedBox(width: 16),
        IconHoverButton(
          icon: LucideIcons.x,
          tooltip: 'Close'.tr,
          onTap: onClose,
          size: 24,
          padding: 10,
          color: dark ? AppColors.gray300 : AppColors.gray600,
          hoverBg: dark ? AppColors.gray800 : AppColors.gray100,
        ),
      ]),
    );
  }
}

/// `h-full flex items-center justify-center overflow-y-auto` around [child].
class _CenteredScroll extends StatelessWidget {
  const _CenteredScroll({required this.child, required this.padding, this.decoration});

  final Widget child;
  final EdgeInsets padding;
  final Decoration? decoration;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: decoration ?? const BoxDecoration(),
        child: LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight, minWidth: c.maxWidth),
              child: Padding(padding: padding, child: Center(child: child)),
            ),
          ),
        ),
      );
}

// ── Scanning ─────────────────────────────────────────────────────────────────

class _ScanView extends StatelessWidget {
  const _ScanView({required this.spec, required this.url, required this.phase, required this.progress});

  final _Spec spec;
  final String url;
  final int phase;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final lg = MediaQuery.sizeOf(context).width >= 1024;
    final preview = _ScanPreview(url: url, green: spec.green, via: spec.scanVia);

    Widget phaseInfo() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Text(spec.phases[phase].tr,
                  style: tw(20, 28, weight: FontWeight.w700, color: dark ? AppColors.gray100 : AppColors.gray800)),
            ),
            Text('${progress.round()}%',
                style: tw(14, 20, weight: FontWeight.w600, color: dark ? AppColors.gray400 : AppColors.gray600)),
          ]),
          if (spec.progressBar) ...[
            const SizedBox(height: 12),
            Container(
              height: 12,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: dark ? AppColors.gray700 : AppColors.gray200,
                borderRadius: BorderRadius.circular(999),
              ),
              child: LayoutBuilder(
                builder: (context, c) => Align(
                  alignment: Alignment.centerLeft,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    width: c.maxWidth * progress / 100,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      gradient: const LinearGradient(colors: [AuditColors.blue600, AuditColors.indigo500]),
                    ),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          for (var i = 0; i < 11; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            ShimmerBar(height: 12, delay: i * spec.shimmerStep),
          ],
        ]);

    final cards = [for (final (threshold, label) in spec.cards) _EvalCard(label: label.tr, active: phase >= threshold, green: spec.green)];

    return _CenteredScroll(
      padding: const EdgeInsets.symmetric(vertical: 24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? const [AppColors.gray900, AppColors.gray900]
              : [spec.green ? AuditColors.green50 : AuditColors.blue50, Colors.white],
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1152),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (spec.phaseCard)
              Container(
                decoration: BoxDecoration(
                  color: dark ? AppColors.gray800 : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: dark ? AppColors.gray700 : AppColors.gray200, width: 2),
                  boxShadow: AuditColors.shadowXl,
                ),
                child: Stack(children: [
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: lg
                        ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Expanded(child: preview),
                            const SizedBox(width: 16),
                            Expanded(child: phaseInfo()),
                          ])
                        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            preview,
                            const SizedBox(height: 16),
                            phaseInfo(),
                          ]),
                  ),
                  Positioned(top: 16, right: 16, child: _ScanningBadge(icon: spec.icon)),
                ]),
              )
            else
              preview,
            const SizedBox(height: 24),
            if (spec.cardGrid)
              GridRows(columns: twColumns(context, md: 2), gap: 16, children: cards)
            else
              for (final (i, c) in cards.indexed) ...[if (i > 0) const SizedBox(height: 16), c],
          ]),
        ),
      ),
    );
  }
}

/// `animate-pulse` "SCANNING" pill.
class _ScanningBadge extends StatefulWidget {
  const _ScanningBadge({required this.icon});

  final bool icon;

  @override
  State<_ScanningBadge> createState() => _ScanningBadgeState();
}

class _ScanningBadgeState extends State<_ScanningBadge> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        // keyframes 50% { opacity: .5 }, cubic-bezier(.4,0,.6,1).
        final t = _c.value < .5 ? _c.value * 2 : (1 - _c.value) * 2;
        final eased = const Cubic(.4, 0, .6, 1).transform(t);
        return Opacity(opacity: 1 - .5 * eased, child: child);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          color: AuditColors.blue600,
          borderRadius: BorderRadius.circular(999),
          boxShadow: AuditColors.shadowLg,
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (widget.icon) ...[
            const Icon(LucideIcons.accessibility, size: 12, color: Colors.white),
            const SizedBox(width: 8),
          ],
          Text('SCANNING'.tr, style: tw(12, 16, weight: FontWeight.w700, color: Colors.white)),
        ]),
      ),
    );
  }
}

/// The 350px "live website" box with its scan overlay. The web loads the
/// site in an iframe; the desktop app has no web view, so a page skeleton
/// stands in under the same overlay.
class _ScanPreview extends StatefulWidget {
  const _ScanPreview({required this.url, required this.green, required this.via});

  final String url;
  final bool green;
  final double via;

  @override
  State<_ScanPreview> createState() => _ScanPreviewState();
}

class _ScanPreviewState extends State<_ScanPreview> with SingleTickerProviderStateMixin {
  late final _line = AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();

  @override
  void dispose() {
    _line.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final accent = widget.green ? AuditColors.green400 : AuditColors.blue400;
    final corner = accent.withValues(alpha: .7);
    final block = dark ? AppColors.gray800 : AppColors.gray100;

    Widget bracket({required bool top, required bool left}) {
      final side = BorderSide(color: corner, width: 4);
      return Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          border: Border(
            top: top ? side : BorderSide.none,
            bottom: top ? BorderSide.none : side,
            left: left ? side : BorderSide.none,
            right: left ? BorderSide.none : side,
          ),
        ),
      );
    }

    Widget bar(double w, double h) => Container(
          width: w,
          height: h,
          decoration: BoxDecoration(color: block, borderRadius: BorderRadius.circular(4)),
        );

    return Container(
      height: 350,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dark ? AppColors.gray600 : AppColors.gray300, width: 2),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Stack(children: [
          // Page skeleton.
          Positioned.fill(
            child: ColoredBox(
              color: dark ? AppColors.gray900 : Colors.white,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [bar(72, 14), const Spacer(), bar(40, 10), const SizedBox(width: 12), bar(40, 10), const SizedBox(width: 12), bar(40, 10)]),
                  const SizedBox(height: 40),
                  bar(220, 22),
                  const SizedBox(height: 12),
                  bar(300, 12),
                  const SizedBox(height: 8),
                  bar(260, 12),
                  const SizedBox(height: 24),
                  bar(110, 32),
                  const SizedBox(height: 32),
                  Expanded(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      for (var i = 0; i < 3; i++) ...[
                        if (i > 0) const SizedBox(width: 12),
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(color: block, borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      ],
                    ]),
                  ),
                ]),
              ),
            ),
          ),
          // animate-scan-line: h-24, translateY(-100%) → translateY(600%).
          AnimatedBuilder(
            animation: _line,
            builder: (context, _) {
              final t = Curves.easeInOut.transform(_line.value);
              return Positioned(
                left: 0,
                right: 0,
                top: -96 + 672 * t,
                height: 96,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [accent.withValues(alpha: 0), accent.withValues(alpha: widget.via), accent.withValues(alpha: 0)],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          Positioned(top: 16, left: 16, child: bracket(top: true, left: true)),
          Positioned(top: 16, right: 16, child: bracket(top: true, left: false)),
          Positioned(bottom: 16, left: 16, child: bracket(top: false, left: true)),
          Positioned(bottom: 16, right: 16, child: bracket(top: false, left: false)),
          Positioned(
            left: 0,
            right: 0,
            bottom: 12,
            child: Center(
              child: FractionallySizedBox(
                widthFactor: .8,
                child: Align(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: BackdropFilter(
                      filter: ui.ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        color: Colors.black.withValues(alpha: .5),
                        child: Text(widget.url,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tw(12, 16, color: Colors.white)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _EvalCard extends StatelessWidget {
  const _EvalCard({required this.label, required this.active, required this.green});

  final String label;
  final bool active;
  final bool green;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final Color activeBorder = green
        ? (dark ? AuditColors.green600 : AuditColors.green500)
        : (dark ? AuditColors.blue600 : AuditColors.blue500);
    final fill = green ? AuditColors.green600 : AuditColors.blue600;
    final activeText = green
        ? (dark ? AuditColors.green400 : AuditColors.green600)
        : (dark ? AuditColors.blue400 : AuditColors.blue600);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 500),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: dark ? AppColors.gray800 : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: active ? activeBorder : (dark ? AppColors.gray700 : AppColors.gray200), width: 2),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          active
              ? _SpinSlow(
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
                    alignment: Alignment.center,
                    child: const SizedBox(width: 12, height: 12, child: CustomPaint(painter: _OpenRingPainter())),
                  ),
                )
              : Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(color: dark ? AppColors.gray600 : AppColors.gray300, shape: BoxShape.circle),
                ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(label,
                style: tw(16, 24, weight: FontWeight.w700, color: dark ? AppColors.gray100 : AppColors.gray800)),
          ),
          if (active) ...[
            const Spacer(),
            Text('Active'.tr, style: tw(12, 16, weight: FontWeight.w500, color: activeText)),
          ],
        ]),
        const SizedBox(height: 12),
        const ShimmerBar(height: 8),
        const SizedBox(height: 8),
        const ShimmerBar(height: 8, delay: .2, widthFactor: .8),
      ]),
    );
  }
}

/// `animate-spin-slow`: 2s linear rotation.
class _SpinSlow extends StatefulWidget {
  const _SpinSlow({required this.child});

  final Widget child;

  @override
  State<_SpinSlow> createState() => _SpinSlowState();
}

class _SpinSlowState extends State<_SpinSlow> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(turns: _c, child: widget.child);
}

/// `w-3 h-3 border-2 border-white border-t-transparent rounded-full`.
class _OpenRingPainter extends CustomPainter {
  const _OpenRingPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(1);
    canvas.drawArc(
      rect,
      -math.pi / 4,
      math.pi * 1.5,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_OpenRingPainter old) => false;
}

// ── Error / ready / report ───────────────────────────────────────────────────

Color _buttonColor(_Spec spec, bool hover) => spec.green
    ? (hover ? AuditColors.green700 : AuditColors.green600)
    : (hover ? AuditColors.blue700 : AuditColors.blue600);

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.spec, required this.message, required this.onRetry});

  final _Spec spec;
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return ColoredBox(
      color: dark ? AppColors.gray900 : Colors.white,
      child: _CenteredScroll(
        padding: const EdgeInsets.all(48),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(LucideIcons.circleAlert, size: 64, color: AuditColors.red500),
          const SizedBox(height: 24),
          Text('Audit Failed'.tr,
              style: tw(24, 32, weight: FontWeight.w700, color: dark ? AuditColors.red400 : AuditColors.red600)),
          const SizedBox(height: 16),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 576),
            child: Text(
              message.isNotEmpty ? message : 'An unexpected error occurred. Please check the URL and try again.'.tr,
              textAlign: TextAlign.center,
              style: tw(16, 24, color: dark ? AppColors.gray300 : AppColors.gray700),
            ),
          ),
          const SizedBox(height: 24),
          Hoverable(
            onTap: onRetry,
            builder: (hover) => AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
              decoration: BoxDecoration(color: _buttonColor(spec, hover), borderRadius: BorderRadius.circular(8)),
              child: Text('Try Again'.tr, style: tw(16, 24, weight: FontWeight.w500, color: Colors.white)),
            ),
          ),
        ]),
      ),
    );
  }
}

class _ReadyView extends StatefulWidget {
  const _ReadyView({required this.spec, required this.controller, required this.loading, required this.onStart});

  final _Spec spec;
  final TextEditingController controller;
  final bool loading;
  final VoidCallback onStart;

  @override
  State<_ReadyView> createState() => _ReadyViewState();
}

class _ReadyViewState extends State<_ReadyView> {
  final _focus = FocusNode(debugLabel: 'audit modal url');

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
    final spec = widget.spec;
    final enabled = !widget.loading && widget.controller.text.trim().isNotEmpty;
    final ring = spec.green ? AuditColors.green500 : AuditColors.blue500;
    final focused = _focus.hasFocus;

    return ColoredBox(
      color: dark ? AppColors.gray900 : Colors.white,
      child: _CenteredScroll(
        padding: const EdgeInsets.all(48),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (spec.icon) ...[
            Icon(LucideIcons.accessibility, size: 80, color: dark ? AuditColors.blue400 : AuditColors.blue600),
            const SizedBox(height: 24),
          ],
          Text(spec.readyTitle.tr,
              textAlign: TextAlign.center,
              style: tw(24, 32, weight: FontWeight.w700, color: dark ? AppColors.gray200 : AppColors.gray800)),
          SizedBox(height: spec.icon ? 16 : 24),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 448),
            child: Text(spec.readyText.tr,
                textAlign: TextAlign.center, style: tw(16, 24, color: dark ? AppColors.gray400 : AppColors.gray600)),
          ),
          const SizedBox(height: 32),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 672),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                  decoration: BoxDecoration(
                    color: dark ? AppColors.gray800 : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: dark ? AppColors.gray600 : AppColors.gray300),
                    boxShadow: focused ? [BoxShadow(color: ring, spreadRadius: 2)] : null,
                  ),
                  child: TextField(
                    controller: widget.controller,
                    focusNode: _focus,
                    onSubmitted: (_) => widget.onStart(),
                    style: tw(18, 28, color: dark ? Colors.white : AppColors.gray900),
                    decoration: InputDecoration(
                      isCollapsed: true, contentPadding: EdgeInsets.zero,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      hintText: 'https://example.com',
                      hintStyle: tw(18, 28, color: dark ? AppColors.gray500 : AppColors.gray400),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Opacity(
                  opacity: enabled ? 1 : .5,
                  child: Hoverable(
                    onTap: enabled ? widget.onStart : null,
                    builder: (hover) => AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 16),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _buttonColor(spec, hover && enabled),
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: AuditColors.shadowMd,
                      ),
                      child: Text(widget.loading ? spec.loadingLabel.tr : spec.startLabel.tr,
                          style: tw(18, 28, weight: FontWeight.w600, color: Colors.white)),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Stands in for the web's `<iframe srcDoc={getIframeContent()}>`.
class _ReportView extends StatefulWidget {
  const _ReportView({required this.kind, required this.spec, required this.report, required this.url});

  final AuditKind kind;
  final _Spec spec;
  final AuditReport report;
  final String url;

  @override
  State<_ReportView> createState() => _ReportViewState();
}

class _ReportViewState extends State<_ReportView> {
  bool _busy = false;

  String _document() => buildReportDocument(widget.kind, widget.report.reportHtml, widget.url, dark: context.isDark);

  Future<void> _open() async {
    setState(() => _busy = true);
    try {
      final ok = await openReportInBrowser(_document(), reportFileStem(widget.kind));
      if (!ok && mounted) showToast(context, 'Could not open the report in your browser.'.tr, error: true);
    } catch (_) {
      if (mounted) showToast(context, 'Could not open the report in your browser.'.tr, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    try {
      final saved = await saveReportHtml(_document(), '${reportFileStem(widget.kind)}.html');
      if (saved != null && mounted) showToast(context, 'Report saved'.tr);
    } catch (_) {
      if (mounted) showToast(context, 'Could not save the report.'.tr, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final spec = widget.spec;
    final accent = spec.green
        ? (dark ? AuditColors.green400 : AuditColors.green600)
        : (dark ? AuditColors.blue400 : AuditColors.blue600);

    return ColoredBox(
      color: dark ? AppColors.gray900 : Colors.white,
      child: _CenteredScroll(
        padding: const EdgeInsets.all(48),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: spec.green
                  ? (dark ? AuditColors.green900.withValues(alpha: .4) : AuditColors.green50)
                  : (dark ? AuditColors.blue900.withValues(alpha: .4) : AuditColors.blue50),
              shape: BoxShape.circle,
            ),
            child: Icon(LucideIcons.fileText, size: 36, color: accent),
          ),
          const SizedBox(height: 24),
          Text('Your report is ready'.tr,
              style: tw(24, 32, weight: FontWeight.w700, color: dark ? AppColors.gray200 : AppColors.gray800)),
          const SizedBox(height: 16),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 448),
            child: Text(
              'The full {name} report opens in your browser, where you can read, print or save it.'
                  .trf({'name': spec.reportName.tr}),
              textAlign: TextAlign.center,
              style: tw(16, 24, color: dark ? AppColors.gray400 : AppColors.gray600),
            ),
          ),
          const SizedBox(height: 32),
          Wrap(spacing: 12, runSpacing: 12, alignment: WrapAlignment.center, children: [
            Hoverable(
              onTap: _busy ? null : _open,
              builder: (hover) => AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
                decoration: BoxDecoration(color: _buttonColor(spec, hover), borderRadius: BorderRadius.circular(8)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(LucideIcons.externalLink, size: 20, color: Colors.white),
                  const SizedBox(width: 8),
                  Text('Open report'.tr, style: tw(16, 24, weight: FontWeight.w500, color: Colors.white)),
                ]),
              ),
            ),
            Hoverable(
              onTap: _save,
              builder: (hover) => AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
                decoration: BoxDecoration(
                  color: hover ? (dark ? AppColors.gray800 : AppColors.gray100) : null,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: dark ? AppColors.gray600 : AppColors.gray300),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(LucideIcons.download, size: 20, color: dark ? AppColors.gray200 : AppColors.gray700),
                  const SizedBox(width: 8),
                  Text('Save as HTML'.tr,
                      style: tw(16, 24, weight: FontWeight.w500, color: dark ? AppColors.gray200 : AppColors.gray700)),
                ]),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}
