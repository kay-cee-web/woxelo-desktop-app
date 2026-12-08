import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../core/i18n/i18n.dart';

/// qrcode.react's `QRCodeSVG` (BuildCard's "Install on a phone"): a QR code
/// of a text in byte mode at error correction level L, its default. The
/// encoder follows Project Nayuki's QR Code generator (MIT).
class QrMatrix {
  QrMatrix._(this.size, this.modules);

  final int size;

  /// [y][x], true for dark.
  final List<List<bool>> modules;

  static const _eccPerBlock = [
    -1, 7, 10, 15, 20, 26, 18, 20, 24, 30, 18, 20, 24, 26, 30, 22, 24, 28, 30, 28, 28, //
    28, 28, 30, 30, 26, 28, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30,
  ];
  static const _blocks = [
    -1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 4, 4, 4, 4, 4, 6, 6, 6, 6, 7, 8, //
    8, 9, 9, 10, 12, 12, 12, 13, 14, 15, 16, 17, 18, 19, 19, 20, 21, 22, 24, 25,
  ];

  /// Level L's format bits.
  static const _formatEcl = 1;

  static int _rawModules(int ver) {
    var result = (16 * ver + 128) * ver + 64;
    if (ver >= 2) {
      final align = ver ~/ 7 + 2;
      result -= (25 * align - 10) * align - 55;
      if (ver >= 7) result -= 36;
    }
    return result;
  }

  static int _dataCodewords(int ver) => _rawModules(ver) ~/ 8 - _eccPerBlock[ver] * _blocks[ver];

  /// Throws [ArgumentError] when the text is too long for any version.
  factory QrMatrix.encode(String text) {
    final data = utf8.encode(text);
    var version = 1;
    late int countBits;
    for (;; version++) {
      if (version > 40) throw ArgumentError('Text too long for a QR code');
      countBits = version <= 9 ? 8 : 16;
      if (4 + countBits + data.length * 8 <= _dataCodewords(version) * 8) break;
    }

    final bits = <int>[];
    void append(int value, int length) {
      for (var i = length - 1; i >= 0; i--) {
        bits.add((value >> i) & 1);
      }
    }

    append(0x4, 4);
    append(data.length, countBits);
    for (final b in data) {
      append(b, 8);
    }
    final capacity = _dataCodewords(version) * 8;
    append(0, math.min(4, capacity - bits.length));
    append(0, (8 - bits.length % 8) % 8);
    for (var pad = 0xEC; bits.length < capacity; pad ^= 0xEC ^ 0x11) {
      append(pad, 8);
    }
    final codewords = <int>[
      for (var i = 0; i < bits.length; i += 8) bits.sublist(i, i + 8).fold<int>(0, (a, b) => (a << 1) | b),
    ];

    final qr = _Builder(version);
    qr.drawFunctionPatterns();
    qr.drawCodewords(_addEcc(codewords, version));

    var bestMask = 0;
    var bestPenalty = 1 << 30;
    for (var mask = 0; mask < 8; mask++) {
      qr.applyMask(mask);
      qr.drawFormatBits(mask);
      final penalty = qr.penalty();
      if (penalty < bestPenalty) {
        bestPenalty = penalty;
        bestMask = mask;
      }
      qr.applyMask(mask); // Undoes it (XOR).
    }
    qr.applyMask(bestMask);
    qr.drawFormatBits(bestMask);
    return QrMatrix._(qr.size, qr.modules);
  }

  static List<int> _addEcc(List<int> data, int ver) {
    final numBlocks = _blocks[ver];
    final eccLen = _eccPerBlock[ver];
    final raw = _rawModules(ver) ~/ 8;
    final numShort = numBlocks - raw % numBlocks;
    final shortLen = raw ~/ numBlocks;
    final divisor = _rsDivisor(eccLen);
    final blocks = <List<int>>[];
    var k = 0;
    for (var i = 0; i < numBlocks; i++) {
      final len = shortLen - eccLen + (i < numShort ? 0 : 1);
      final dat = data.sublist(k, k + len);
      k += len;
      final ecc = _rsRemainder(dat, divisor);
      blocks.add([...dat, if (i < numShort) 0, ...ecc]);
    }
    final result = <int>[];
    for (var i = 0; i < blocks[0].length; i++) {
      for (var j = 0; j < blocks.length; j++) {
        if (i != shortLen - eccLen || j >= numShort) result.add(blocks[j][i]);
      }
    }
    return result;
  }

  static int _mul(int x, int y) {
    var z = 0;
    for (var i = 7; i >= 0; i--) {
      z = ((z << 1) ^ ((z >> 7) * 0x11D)) & 0xFF;
      z ^= ((y >> i) & 1) * x;
    }
    return z;
  }

  static List<int> _rsDivisor(int degree) {
    final result = List<int>.filled(degree, 0);
    result[degree - 1] = 1;
    var root = 1;
    for (var i = 0; i < degree; i++) {
      for (var j = 0; j < result.length; j++) {
        result[j] = _mul(result[j], root);
        if (j + 1 < result.length) result[j] ^= result[j + 1];
      }
      root = _mul(root, 0x02);
    }
    return result;
  }

  static List<int> _rsRemainder(List<int> data, List<int> divisor) {
    final result = List<int>.filled(divisor.length, 0, growable: true);
    for (final b in data) {
      final factor = b ^ result.removeAt(0);
      result.add(0);
      for (var i = 0; i < result.length; i++) {
        result[i] ^= _mul(divisor[i], factor);
      }
    }
    return result;
  }
}

class _Builder {
  _Builder(this.version)
    : size = version * 4 + 17,
      modules = List.generate(version * 4 + 17, (_) => List.filled(version * 4 + 17, false)),
      isFunction = List.generate(version * 4 + 17, (_) => List.filled(version * 4 + 17, false));

  final int version;
  final int size;
  final List<List<bool>> modules;
  final List<List<bool>> isFunction;

  void _set(int x, int y, bool dark) {
    modules[y][x] = dark;
    isFunction[y][x] = true;
  }

  void drawFunctionPatterns() {
    for (var i = 0; i < size; i++) {
      _set(6, i, i % 2 == 0);
      _set(i, 6, i % 2 == 0);
    }
    _finder(3, 3);
    _finder(size - 4, 3);
    _finder(3, size - 4);
    final align = _alignmentPositions();
    final n = align.length;
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        if ((i == 0 && j == 0) || (i == 0 && j == n - 1) || (i == n - 1 && j == 0)) continue;
        for (var dy = -2; dy <= 2; dy++) {
          for (var dx = -2; dx <= 2; dx++) {
            _set(align[i] + dx, align[j] + dy, math.max(dx.abs(), dy.abs()) != 1);
          }
        }
      }
    }
    drawFormatBits(0);
    _drawVersion();
  }

  void _finder(int x, int y) {
    for (var dy = -4; dy <= 4; dy++) {
      for (var dx = -4; dx <= 4; dx++) {
        final dist = math.max(dx.abs(), dy.abs());
        final xx = x + dx, yy = y + dy;
        if (xx >= 0 && xx < size && yy >= 0 && yy < size) _set(xx, yy, dist != 2 && dist != 4);
      }
    }
  }

  List<int> _alignmentPositions() {
    if (version == 1) return const [];
    final num = version ~/ 7 + 2;
    final step = (version * 8 + num * 3 + 5) ~/ (num * 4 - 4) * 2;
    final result = [6];
    for (var pos = size - 7; result.length < num; pos -= step) {
      result.insert(1, pos);
    }
    return result;
  }

  void drawFormatBits(int mask) {
    final data = QrMatrix._formatEcl << 3 | mask;
    var rem = data;
    for (var i = 0; i < 10; i++) {
      rem = (rem << 1) ^ ((rem >> 9) * 0x537);
    }
    final bits = (data << 10 | rem) ^ 0x5412;
    bool bit(int i) => ((bits >> i) & 1) != 0;
    for (var i = 0; i <= 5; i++) {
      _set(8, i, bit(i));
    }
    _set(8, 7, bit(6));
    _set(8, 8, bit(7));
    _set(7, 8, bit(8));
    for (var i = 9; i < 15; i++) {
      _set(14 - i, 8, bit(i));
    }
    for (var i = 0; i < 8; i++) {
      _set(size - 1 - i, 8, bit(i));
    }
    for (var i = 8; i < 15; i++) {
      _set(8, size - 15 + i, bit(i));
    }
    _set(8, size - 8, true);
  }

  void _drawVersion() {
    if (version < 7) return;
    var rem = version;
    for (var i = 0; i < 12; i++) {
      rem = (rem << 1) ^ ((rem >> 11) * 0x1F25);
    }
    final bits = version << 12 | rem;
    for (var i = 0; i < 18; i++) {
      final dark = ((bits >> i) & 1) != 0;
      final a = size - 11 + i % 3, b = i ~/ 3;
      _set(a, b, dark);
      _set(b, a, dark);
    }
  }

  void drawCodewords(List<int> data) {
    var i = 0;
    for (var right = size - 1; right >= 1; right -= 2) {
      if (right == 6) right = 5;
      for (var vert = 0; vert < size; vert++) {
        for (var j = 0; j < 2; j++) {
          final x = right - j;
          final upward = ((right + 1) & 2) == 0;
          final y = upward ? size - 1 - vert : vert;
          if (!isFunction[y][x] && i < data.length * 8) {
            modules[y][x] = ((data[i >> 3] >> (7 - (i & 7))) & 1) != 0;
            i++;
          }
        }
      }
    }
  }

  void applyMask(int mask) {
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final invert = switch (mask) {
          0 => (x + y) % 2 == 0,
          1 => y % 2 == 0,
          2 => x % 3 == 0,
          3 => (x + y) % 3 == 0,
          4 => (x ~/ 3 + y ~/ 2) % 2 == 0,
          5 => x * y % 2 + x * y % 3 == 0,
          6 => (x * y % 2 + x * y % 3) % 2 == 0,
          _ => ((x + y) % 2 + x * y % 3) % 2 == 0,
        };
        if (invert && !isFunction[y][x]) modules[y][x] = !modules[y][x];
      }
    }
  }

  /// The standard's penalty score, to pick the most readable mask.
  int penalty() {
    var result = 0;
    bool at(int x, int y, bool horizontal) => horizontal ? modules[y][x] : modules[x][y];
    for (final horizontal in [true, false]) {
      for (var a = 0; a < size; a++) {
        var run = 1;
        for (var b = 1; b <= size; b++) {
          if (b < size && at(b, a, horizontal) == at(b - 1, a, horizontal)) {
            run++;
          } else {
            if (run >= 5) result += 3 + run - 5;
            run = 1;
          }
        }
        // Finder-like 1:1:3:1:1 runs with four light modules on a side.
        for (var b = 0; b + 6 < size; b++) {
          if (at(b, a, horizontal) && !at(b + 1, a, horizontal) && at(b + 2, a, horizontal) && at(b + 3, a, horizontal) &&
              at(b + 4, a, horizontal) && !at(b + 5, a, horizontal) && at(b + 6, a, horizontal)) {
            bool light(int from, int to) {
              for (var c = from; c < to; c++) {
                if (c >= 0 && c < size && at(c, a, horizontal)) return false;
              }
              return true;
            }

            if (light(b - 4, b) || light(b + 7, b + 11)) result += 40;
          }
        }
      }
    }
    for (var y = 0; y < size - 1; y++) {
      for (var x = 0; x < size - 1; x++) {
        final c = modules[y][x];
        if (c == modules[y][x + 1] && c == modules[y + 1][x] && c == modules[y + 1][x + 1]) result += 3;
      }
    }
    var dark = 0;
    for (final row in modules) {
      for (final m in row) {
        if (m) dark++;
      }
    }
    final total = size * size;
    final k = ((dark * 20 - total * 10).abs() + total - 1) ~/ total - 1;
    return result + math.max(0, k) * 10;
  }
}

/// The QR code drawn at [size] logical pixels, dark on transparent.
class QrCodeView extends StatelessWidget {
  const QrCodeView({super.key, required this.value, this.size = 148, this.color = const Color(0xFF000000)});

  final String value;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    QrMatrix? matrix;
    try {
      matrix = QrMatrix.encode(value);
    } on ArgumentError {
      matrix = null;
    }
    return Semantics(
      label: 'QR code'.tr,
      image: true,
      child: SizedBox.square(
        dimension: size,
        child: matrix == null ? null : CustomPaint(painter: _QrPainter(matrix, color)),
      ),
    );
  }
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.matrix, this.color);

  final QrMatrix matrix;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / matrix.size;
    final paint = Paint()
      ..color = color
      ..isAntiAlias = false;
    for (var y = 0; y < matrix.size; y++) {
      for (var x = 0; x < matrix.size; x++) {
        if (matrix.modules[y][x]) canvas.drawRect(Rect.fromLTWH(x * cell, y * cell, cell + .01, cell + .01), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.matrix != matrix || old.color != color;
}
