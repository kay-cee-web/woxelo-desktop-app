import 'package:flutter/painting.dart';

/// (components)/billing/tokenTones.js: per-editor colour for the
/// out-of-tokens card and the buy-tokens sheet.
///
/// Each AI editor has its own accent — the website builder is blue, the
/// template builder indigo, the legal panel cyan, the mobile builder violet.
///
/// Contrast: body copy is tone-900 on a tone-50 tint (light) and tone-100 on a
/// 20%-alpha tone-900 (dark). Buttons and badges use tone-700, not tone-600,
/// so white text on them clears 4.5:1.
///
/// `tileBorder` and `badge` are the only tone the sheet wears; the selected
/// amount keeps the same fill as the others and is marked by its border (with
/// a 1px ring of the same colour) and badge alone.
class TokenTone {
  const TokenTone(this._s);

  /// Tailwind shades 50, 100, 200, 400, 500, 600, 700, 800, 900.
  final List<int> _s;

  Color _c(int i) => Color(_s[i]);

  Color cardBorder(bool dark) => dark ? _c(7) : _c(2);
  Color cardBg(bool dark) => dark ? _c(8).withValues(alpha: .2) : _c(0);
  Color heading(bool dark) => dark ? _c(1) : _c(8);
  Color body(bool dark) => dark ? _c(1) : _c(8);
  Color hint(bool dark) => dark ? _c(2).withValues(alpha: .8) : _c(7);
  Color icon(bool dark) => dark ? _c(3) : _c(5);
  Color get button => _c(6);
  Color get buttonHover => _c(7);
  Color tileBorder(bool dark) => dark ? _c(4) : _c(5);
  Color get badge => _c(6);

  /// focus-visible:outline-tone-700.
  Color get ring => _c(6);
}

const tokenTones = {
  'amber': TokenTone([0xFFFFFBEB, 0xFFFEF3C7, 0xFFFDE68A, 0xFFFBBF24, 0xFFF59E0B, 0xFFD97706, 0xFFB45309, 0xFF92400E, 0xFF78350F]),
  'blue': TokenTone([0xFFEFF6FF, 0xFFDBEAFE, 0xFFBFDBFE, 0xFF60A5FA, 0xFF3B82F6, 0xFF2563EB, 0xFF1D4ED8, 0xFF1E40AF, 0xFF1E3A8A]),
  'indigo': TokenTone([0xFFEEF2FF, 0xFFE0E7FF, 0xFFC7D2FE, 0xFF818CF8, 0xFF6366F1, 0xFF4F46E5, 0xFF4338CA, 0xFF3730A3, 0xFF312E81]),
  'emerald': TokenTone([0xFFECFDF5, 0xFFD1FAE5, 0xFFA7F3D0, 0xFF34D399, 0xFF10B981, 0xFF059669, 0xFF047857, 0xFF065F46, 0xFF064E3B]),
  // The legal panel's accent: cyan, the other half of its own gradient
  // (emerald there reads as a success).
  'cyan': TokenTone([0xFFECFEFF, 0xFFCFFAFE, 0xFFA5F3FC, 0xFF22D3EE, 0xFF06B6D4, 0xFF0891B2, 0xFF0E7490, 0xFF155E75, 0xFF164E63]),
  'violet': TokenTone([0xFFF5F3FF, 0xFFEDE9FE, 0xFFDDD6FE, 0xFFA78BFA, 0xFF8B5CF6, 0xFF7C3AED, 0xFF6D28D9, 0xFF5B21B6, 0xFF4C1D95]),
};

/// Unknown tone names fall back to amber rather than rendering an unstyled card.
TokenTone resolveTone(String? tone) => tokenTones[tone] ?? tokenTones['amber']!;
