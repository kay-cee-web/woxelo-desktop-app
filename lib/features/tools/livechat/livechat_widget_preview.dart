import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

/// The settings page's live preview. The web renders `buildIframeSrcdoc()`
/// — the widget's home slide styled by livechat/custom/style.css — in an
/// iframe. The desktop has no web view, so this draws the same markup
/// natively with the stylesheet's sizes and colours. Like the srcdoc, only
/// the colour and the property image affect it.
class LiveChatWidgetPreview extends StatefulWidget {
  const LiveChatWidgetPreview({super.key, required this.color, required this.image, this.height = 700});

  /// `--primary-color`; null when the typed value is not a CSS colour (the
  /// browser then drops the declaration and the coloured parts go clear).
  final Color? color;

  /// `imagePreview`: a data URL from the file input, a stored URL, or ''.
  final String image;
  final double height;

  @override
  State<LiveChatWidgetPreview> createState() => _LiveChatWidgetPreviewState();
}

class _LiveChatWidgetPreviewState extends State<LiveChatWidgetPreview> with SingleTickerProviderStateMixin {
  late final _blink = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))..repeat();

  @override
  void dispose() {
    _blink.dispose();
    super.dispose();
  }

  Widget _logo({required bool white, double height = 40}) {
    final img = widget.image;
    Widget child;
    if (img.isEmpty) {
      child = Image.asset('assets/images/favicon.png', height: height, fit: BoxFit.contain);
    } else {
      final bytes = _dataUrlBytes(img);
      child = bytes != null
          ? Image.memory(bytes, height: height, fit: BoxFit.contain, errorBuilder: (_, _, _) => SizedBox(height: height))
          : Image.network(img, height: height, fit: BoxFit.contain, errorBuilder: (_, _, _) => SizedBox(height: height));
      // A user image fills its box (`width:100%;height:100%;object-fit:contain`).
    }
    // `.woxelolivechat_logo img { filter: brightness(9.5) }` turns it white.
    if (white) child = ColorFiltered(colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn), child: child);
    return child;
  }

  static const _agents = [
    'https://images.pexels.com/photos/35537/child-children-girl-happy.jpg?auto=compress&cs=tinysrgb&w=1200',
    'https://images.pexels.com/photos/1288182/pexels-photo-1288182.jpeg?auto=compress&cs=tinysrgb&w=1200',
    'https://images.pexels.com/photos/977796/pexels-photo-977796.jpeg?auto=compress&cs=tinysrgb&w=1200',
  ];

  @override
  Widget build(BuildContext context) {
    final primary = widget.color ?? Colors.transparent;
    const base = TextStyle(fontFamily: 'sans-serif', color: Color(0xFF212529), height: 1.2);

    final header = Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 50),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, .5, 1],
          colors: [primary, primary, const Color(0x00007BFF)],
        ),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: Colors.white),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            ConstrainedBox(constraints: const BoxConstraints(maxWidth: 200), child: _logo(white: true)),
            SizedBox(
              width: 52 * 3 - 40,
              height: 52,
              child: Stack(clipBehavior: Clip.none, children: [
                for (var i = 2; i >= 0; i--)
                  Positioned(left: i * 32.0, top: 0, child: _AgentAvatar(url: _agents[i])),
                Positioned(
                  left: 5,
                  bottom: -10,
                  child: AnimatedBuilder(
                    animation: _blink,
                    builder: (context, child) => Opacity(
                      opacity: .6 + .4 * (1 - (2 * _blink.value - 1).abs()),
                      child: child,
                    ),
                    child: const CustomPaint(size: Size.square(20), painter: _CursorPainter()),
                  ),
                ),
              ]),
            ),
          ]),
          const SizedBox(height: 15),
          Text('Hi there', style: base.copyWith(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w700)),
          const SizedBox(height: 15),
          Text('Need help? Search our help center for answers or start a conversation:',
              style: base.copyWith(color: Colors.white, fontSize: 16.7, height: 1.4)),
          const SizedBox(height: 10),
        ]),
      ),
    );

    final recent = Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        boxShadow: const [BoxShadow(color: Color(0x17000000), blurRadius: 5, offset: Offset(0, 2))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.all(15),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFF0F0F0)))),
          child: Text('Recent Messages', style: base.copyWith(fontSize: 16)),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFF5F5F5)))),
          child: Row(children: [
            Container(
              width: 48,
              height: 48,
              clipBehavior: Clip.antiAlias,
              decoration: const BoxDecoration(color: Color(0xFFE1E1E1), shape: BoxShape.circle),
              child: _logo(white: false, height: 48),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Customer Support', style: base.copyWith(fontSize: 15, color: const Color(0xFF555555))),
                const SizedBox(height: 4),
                Row(children: [
                  Text('👋', style: base.copyWith(fontSize: 13.5)),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text('Hi! How can we help?',
                        overflow: TextOverflow.ellipsis,
                        style: base.copyWith(fontSize: 13.5, color: const Color(0xFF888888))),
                  ),
                ]),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              const SizedBox(height: 10),
              Text('Just Now', style: base.copyWith(fontSize: 14, color: const Color(0xFFAAAAAA))),
              const Icon(Icons.chevron_right, size: 24, color: Color(0xFFCCCCCC)),
            ]),
          ]),
        ),
      ]),
    );

    final search = Container(
      padding: const EdgeInsets.fromLTRB(15, 15, 15, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 20, offset: Offset(0, 2))],
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
        decoration: BoxDecoration(
          color: const Color(0xFFF8F8F8),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE0E0E0)),
        ),
        child: Row(children: [
          Expanded(child: Text('Search for help', style: base.copyWith(fontSize: 16, color: const Color(0xFF777777)))),
          Icon(Icons.search, size: 24, color: primary),
        ]),
      ),
    );

    final newConversation = Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: primary, borderRadius: BorderRadius.circular(5)),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.send, size: 20, color: Colors.white),
        const SizedBox(width: 10),
        Text('New Conversation', style: base.copyWith(fontSize: 16, color: Colors.white)),
      ]),
    );

    Widget nav(IconData icon, String label, {bool active = false, bool badge = false}) => SizedBox(
          width: 64,
          child: Transform.translate(
            offset: Offset(0, active ? 1 : 0),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Stack(clipBehavior: Clip.none, children: [
                Icon(icon, size: 24, color: active ? primary : const Color(0xFF333333)),
                if (badge)
                  Positioned(
                    top: -4.5,
                    right: -4.5,
                    child: Container(
                      width: 18,
                      height: 18,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFF4D4F),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: Text('1', style: base.copyWith(fontSize: 10, height: 1, fontWeight: FontWeight.w600, color: Colors.white)),
                    ),
                  ),
              ]),
              const SizedBox(height: 1),
              Text(label,
                  style: base.copyWith(
                    fontSize: 14,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                    color: active ? primary : const Color(0xFF333333),
                  )),
            ]),
          ),
        );

    final footer = Container(
      padding: const EdgeInsets.all(5),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFF0F0F0))),
        boxShadow: [BoxShadow(color: Color(0x0D000000), blurRadius: 10, offset: Offset(0, -2))],
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          nav(Icons.home, 'Home', active: true),
          nav(Icons.chat_bubble_outline, 'Messages', badge: true),
          nav(Icons.help_outline, 'Help'),
        ]),
        const SizedBox(height: 5),
        Container(
          padding: const EdgeInsets.only(top: 10),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFEEEEEE)))),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 80),
              child: Image.asset('assets/images/logo-light.png', height: 20, fit: BoxFit.contain),
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text('Deploy AI that builds your — entire business online',
                  style: base.copyWith(fontSize: 13, color: const Color(0xFF666666))),
            ),
          ]),
        ),
      ]),
    );

    return SizedBox(
      height: widget.height,
      child: ClipRect(
        child: ColoredBox(
          color: const Color(0xFFF3F4F6),
          child: LayoutBuilder(builder: (context, box) {
            const wrapperH = 650.0;
            final top = (widget.height - wrapperH - 20) / 2 + 20;
            return Stack(children: [
              Positioned(
                top: top,
                left: box.maxWidth * .025,
                width: box.maxWidth * .95,
                height: wrapperH,
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white),
                    boxShadow: const [BoxShadow(color: Color(0x2E000000), blurRadius: 48, offset: Offset(0, 12))],
                  ),
                  child: Stack(children: [
                    SizedBox(
                      height: wrapperH * .875,
                      child: ScrollConfiguration(
                        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.only(bottom: 20),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            header,
                            Transform.translate(
                              offset: const Offset(0, -45),
                              child: FractionallySizedBox(
                                widthFactor: .92,
                                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                  const SizedBox(height: 15),
                                  recent,
                                  const SizedBox(height: 20),
                                  search,
                                  const SizedBox(height: 30),
                                  newConversation,
                                ]),
                              ),
                            ),
                          ]),
                        ),
                      ),
                    ),
                    Positioned(left: 0, right: 0, bottom: 0, child: footer),
                  ]),
                ),
              ),
            ]);
          }),
        ),
      ),
    );
  }
}

class _AgentAvatar extends StatelessWidget {
  const _AgentAvatar({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) => Container(
        width: 52,
        height: 52,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFFE1E1E1),
          border: Border.all(color: Colors.white, width: 2),
        ),
        child: Image.network(url, fit: BoxFit.fill, errorBuilder: (_, _, _) => const SizedBox()),
      );
}

/// The white arrow cursor svg drawn over the agents.
class _CursorPainter extends CustomPainter {
  const _CursorPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final p = Path()
      ..moveTo(13.64, 21.97)
      ..cubicTo(13.14, 22.21, 12.54, 22, 12.31, 21.5)
      ..lineTo(10.13, 16.76)
      ..lineTo(7.62, 18.78)
      ..cubicTo(7.45, 18.92, 7.24, 19, 7, 19)
      ..arcToPoint(const Offset(6, 18), radius: const Radius.circular(1))
      ..lineTo(6, 3)
      ..arcToPoint(const Offset(7, 2), radius: const Radius.circular(1))
      ..cubicTo(7.24, 2, 7.47, 2.09, 7.64, 2.23)
      ..lineTo(19.14, 11.86)
      ..cubicTo(19.57, 12.22, 19.62, 12.85, 19.27, 13.27)
      ..cubicTo(19.12, 13.45, 18.91, 13.57, 18.7, 13.61)
      ..lineTo(15.54, 14.23)
      ..lineTo(17.74, 18.96)
      ..cubicTo(18, 19.46, 17.76, 20.05, 17.26, 20.28)
      ..close();
    canvas.drawPath(p, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_CursorPainter old) => false;
}

/// Bytes of a `data:<mime>;base64,<...>` URL, else null.
Uint8List? _dataUrlBytes(String url) {
  if (!url.startsWith('data:')) return null;
  final comma = url.indexOf(',');
  if (comma < 0) return null;
  try {
    return base64Decode(url.substring(comma + 1));
  } catch (_) {
    return null;
  }
}

/// A CSS colour as the preview's `--primary-color` would read it: `#rgb`,
/// `#rgba`, `#rrggbb`, `#rrggbbaa`, `rgb()/rgba()` and a few names.
Color? parseCssColor(String? value) {
  if (value == null) return null;
  final v = value.trim().toLowerCase();
  const names = {
    'black': 0xFF000000,
    'white': 0xFFFFFFFF,
    'red': 0xFFFF0000,
    'green': 0xFF008000,
    'blue': 0xFF0000FF,
    'yellow': 0xFFFFFF00,
    'orange': 0xFFFFA500,
    'purple': 0xFF800080,
    'gray': 0xFF808080,
    'grey': 0xFF808080,
    'pink': 0xFFFFC0CB,
  };
  if (names.containsKey(v)) return Color(names[v]!);
  final hex = RegExp(r'^#([0-9a-f]{3,8})$').firstMatch(v)?.group(1);
  if (hex != null) {
    String h = hex;
    if (h.length == 3 || h.length == 4) h = h.split('').map((c) => '$c$c').join();
    if (h.length == 6) return Color(int.parse('ff$h', radix: 16));
    if (h.length == 8) return Color(int.parse('${h.substring(6)}${h.substring(0, 6)}', radix: 16));
    return null;
  }
  final rgb = RegExp(r'^rgba?\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*(?:,\s*([\d.]+)\s*)?\)$').firstMatch(v);
  if (rgb != null) {
    int c(int i) => int.parse(rgb.group(i)!).clamp(0, 255);
    final a = rgb.group(4) == null ? 1.0 : (double.tryParse(rgb.group(4)!) ?? 1).clamp(0.0, 1.0);
    return Color.fromARGB((a * 255).round(), c(1), c(2), c(3));
  }
  return null;
}

/// `#rrggbb` for a colour, as `<input type="color">` reports it.
String cssHex(Color c) {
  String two(double v) => (v * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
  return '#${two(c.r)}${two(c.g)}${two(c.b)}';
}
