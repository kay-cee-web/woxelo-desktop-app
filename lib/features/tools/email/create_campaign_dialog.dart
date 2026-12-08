import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/navigation/app_links.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/hoverable.dart';
import '../../projects/widgets/react_project_card.dart' show SpinIcon, Tw, twText;
import 'email_api.dart';
import 'email_widgets.dart';

/// email-campaigns/CreateCampaignModal.jsx — "How do you want to design your
/// email?" with three cards. "From scratch" creates a blank campaign and opens
/// its editor; the other two go to their pages (EmailEditorScreen,
/// EmailCampaignTemplatesScreen, CreateEmailCampaignScreen), opened through
/// [AppLinks] so they are in-app once their routes are registered.
Future<void> showCreateCampaignDialog(BuildContext context) =>
    showEmailDialog<void>(context, builder: (_) => const CreateCampaignDialog());

enum _Design { scratch, template, noEditor }

class CreateCampaignDialog extends ConsumerStatefulWidget {
  const CreateCampaignDialog({super.key});

  @override
  ConsumerState<CreateCampaignDialog> createState() => _CreateCampaignDialogState();
}

class _CreateCampaignDialogState extends ConsumerState<CreateCampaignDialog> {
  _Design? _loadingId;
  String? _error;

  Future<void> _select(_Design opt) async {
    if (_loadingId != null) return;
    final nav = Navigator.of(context);
    // Opened against the page underneath, which outlives this dialog.
    final pageContext = nav.context;
    if (opt != _Design.scratch) {
      nav.pop();
      AppLinks.open(pageContext, opt == _Design.template ? '/email-campaign-templates' : '/create-email-campaign');
      return;
    }
    setState(() {
      _error = null;
      _loadingId = _Design.scratch;
    });
    try {
      final slug = await ref.read(emailApiProvider).createCampaignFromScratch();
      if (!mounted) return;
      nav.pop();
      if (pageContext.mounted) AppLinks.open(pageContext, '/email-editor/$slug');
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message.isNotEmpty ? e.message : 'Failed to create campaign. Please try again.'.tr);
    } finally {
      if (mounted) setState(() => _loadingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    // One sentence with {link} where the "saved template" link goes.
    final lead = 'Choose a selection below or start with a {link}.'.tr.split('{link}');
    return EmailModalCard(
      width: 1024,
      height: 600,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
          child: Align(alignment: Alignment.centerRight, child: EmailCloseButton(onTap: () => Navigator.of(context).maybePop())),
        ),
        Expanded(
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(32, 8, 32, 64),
                child: Column(children: [
                  Text('How do you want to design your email?'.tr,
                      textAlign: TextAlign.center,
                      style: twText(30, lineHeight: 36, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
                  const SizedBox(height: 8),
                  Text.rich(
                    TextSpan(style: twText(16, color: dark ? Tw.gray400 : Tw.gray500), children: [
                      TextSpan(text: lead.first),
                      // cursor-pointer hover:underline, but no handler on the web.
                      WidgetSpan(
                        alignment: PlaceholderAlignment.baseline,
                        baseline: TextBaseline.alphabetic,
                        child: Hoverable(
                          onTap: () {},
                          builder: (hover) => Text('saved template'.tr,
                              style: twText(16,
                                  color: dark ? Ec.blue400 : Ec.blue600,
                                  decoration: hover ? TextDecoration.underline : null)),
                        ),
                      ),
                      TextSpan(text: lead.length > 1 ? lead.sublist(1).join() : ''),
                    ]),
                    textAlign: TextAlign.center,
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(_error!,
                          textAlign: TextAlign.center, style: twText(14, color: dark ? Tw.red400 : Tw.red500)),
                    ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
                child: IntrinsicHeight(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    for (final (i, o) in _options.indexed) ...[
                      if (i > 0) const SizedBox(width: 20),
                      Expanded(
                        child: _DesignCard(
                          option: o,
                          loading: _loadingId == o.id,
                          disabled: _loadingId != null,
                          onTap: () => _select(o.id),
                        ),
                      ),
                    ],
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _DesignOption {
  const _DesignOption(this.id, this.title, this.description, this.badge);

  final _Design id;
  final String title;
  final String description;
  final String? badge;
}

/// Copy marked for translation; [_DesignCard] translates it where drawn.
const _options = [
  _DesignOption(_Design.scratch, /*tr*/ 'From scratch',
      /*tr*/ "Begin with a blank canvas to fully customize your email's design and content.", null),
  _DesignOption(_Design.template, /*tr*/ 'Fully designed template',
      /*tr*/ 'Choose a professionally designed template and adjust it to your needs with ease.', null),
  _DesignOption(_Design.noEditor, /*tr*/ 'Create without editor',
      /*tr*/ 'Send plain text emails quickly without any visual editor - perfect for simple messages.', /*tr*/ 'FREE'),
];

class _DesignCard extends StatelessWidget {
  const _DesignCard({required this.option, required this.loading, required this.disabled, required this.onTap});

  final _DesignOption option;
  final bool loading;
  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Opacity(
      opacity: disabled ? .6 : 1,
      child: Hoverable(
        onTap: disabled ? null : onTap,
        builder: (h) {
          final hover = h && !disabled;
          return AnimatedScale(
            scale: hover ? 1.05 : 1,
            duration: const Duration(milliseconds: 200),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                // border + the group-hover:border-2 overlay.
                border: Border.all(
                    color: hover ? Tw.primary400 : (dark ? Tw.gray700 : Tw.gray200), width: hover ? 2 : 1),
                boxShadow: hover
                    ? [
                        BoxShadow(color: tw(Tw.primary100, 1), blurRadius: 15, offset: const Offset(0, 10), spreadRadius: -3),
                        BoxShadow(color: tw(Tw.primary100, 1), blurRadius: 6, offset: const Offset(0, 4), spreadRadius: -4),
                      ]
                    : null,
              ),
              child: Stack(clipBehavior: Clip.none, children: [
                Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SizedBox(
                    height: 192,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Stack(fit: StackFit.expand, children: [
                        switch (option.id) {
                          _Design.scratch => const _ScratchThumbnail(),
                          _Design.template => const _TemplateThumbnail(),
                          _Design.noEditor => const _NoEditorThumbnail(),
                        },
                        if (loading)
                          ColoredBox(
                            color: dark ? tw(Tw.gray900, .7) : tw(Tw.white, .7),
                            child: const Center(child: SpinIcon(size: 32, color: Tw.primary600)),
                          ),
                      ]),
                    ),
                  ),
                  Container(
                    color: dark ? Tw.darkCard : Tw.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(option.title.tr, style: twText(16, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
                      const SizedBox(height: 6),
                      Text(option.description.tr,
                          style: twText(14, lineHeight: 14 * 1.625, color: dark ? Tw.gray400 : Tw.gray500)),
                    ]),
                  ),
                ]),
                if (option.badge != null)
                  Positioned(
                    top: -4,
                    right: -12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: Tw.emerald500, borderRadius: BorderRadius.circular(999)),
                      child: Text(option.badge!.tr, style: twText(10, lineHeight: 15, weight: FontWeight.w700, color: Tw.white)),
                    ),
                  ),
              ]),
            ),
          );
        },
      ),
    );
  }
}

class _ScratchThumbnail extends StatelessWidget {
  const _ScratchThumbnail();

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return ColoredBox(
      color: dark ? Tw.gray700 : Tw.gray100,
      child: Center(
        child: CustomPaint(
          painter: _DashedCircle(color: dark ? Tw.gray500 : Tw.gray300),
          child: const SizedBox(
            width: 80,
            height: 80,
            child: Center(child: CustomPaint(size: Size(32, 32), painter: _Plus())),
          ),
        ),
      ),
    );
  }
}

/// `border-2 border-dashed rounded-full`.
class _DashedCircle extends CustomPainter {
  const _DashedCircle({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final path = Path()..addOval(Rect.fromLTWH(1, 1, size.width - 2, size.height - 2));
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 12) {
        canvas.drawPath(m.extractPath(d, d + 6), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedCircle old) => old.color != color;
}

/// The inline `<svg>` plus: two #9CA3AF 2.5px round-capped lines.
class _Plus extends CustomPainter {
  const _Plus();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Tw.gray400
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(16, 6), const Offset(16, 26), paint);
    canvas.drawLine(const Offset(6, 16), const Offset(26, 16), paint);
  }

  @override
  bool shouldRepaint(_Plus old) => false;
}

class _TemplateThumbnail extends StatelessWidget {
  const _TemplateThumbnail();

  @override
  Widget build(BuildContext context) {
    Widget tile(Color c) => Expanded(
        child: DecoratedBox(decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(8))));
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Ec.indigo500, Ec.purple600, Ec.indigo700],
        ),
      ),
      child: Column(children: [
        Expanded(child: Row(children: [tile(Ec.orange400), const SizedBox(width: 8), tile(Ec.teal400)])),
        const SizedBox(height: 8),
        Expanded(child: Row(children: [tile(Ec.teal300), const SizedBox(width: 8), tile(Ec.orange300)])),
      ]),
    );
  }
}

class _NoEditorThumbnail extends StatelessWidget {
  const _NoEditorThumbnail();

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final bar = dark ? Tw.gray600 : Tw.gray200;
    Widget line(double f) => FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: f,
          child: Container(height: 8, decoration: BoxDecoration(color: bar, borderRadius: BorderRadius.circular(999))),
        );
    return Container(
      color: dark ? Tw.gray700 : Tw.gray50,
      padding: const EdgeInsets.all(24),
      alignment: Alignment.center,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        line(1),
        const SizedBox(height: 10),
        line(.8),
        const SizedBox(height: 10),
        line(1),
        const SizedBox(height: 22),
        Align(
          alignment: Alignment.centerRight,
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(shape: BoxShape.circle, color: bar),
            child: const Icon(LucideIcons.mail, size: 14, color: Tw.gray400),
          ),
        ),
      ]),
    );
  }
}
