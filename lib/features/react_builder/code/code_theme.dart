import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// ReactSiteCodeEditor.jsx: colours follow Settings → Appearance, VS Code's
/// Light+ and Dark+ palettes. Monaco is replaced by a native editor, so its
/// colouring is a light tokenizer here instead of Monaco's grammars.

const codeMonoFont = 'Consolas';
const codeMonoFallback = ['Menlo', 'Courier New', 'monospace'];

/// `ui-monospace, SFMono-Regular, Menlo, Consolas, monospace`.
TextStyle codeMonoStyle(double size, {double lineHeight = 1.5, Color? color}) => TextStyle(
  fontFamily: codeMonoFont,
  fontFamilyFallback: codeMonoFallback,
  fontSize: size,
  height: lineHeight,
  color: color,
);

/// The editor chrome's colours, light then dark (the web's `[#…] dark:[#…]`).
class CodeColors {
  const CodeColors(this.dark);
  final bool dark;

  Color _p(int light, int darkValue) => Color(dark ? darkValue : light);

  Color get editor => _p(0xFFFFFFFF, 0xFF1E1E1E);
  Color get sidebar => _p(0xFFF3F3F3, 0xFF181818);
  Color get border => _p(0xFFE5E5E5, 0xFF2B2B2B);
  Color get text => _p(0xFF3B3B3B, 0xFFCCCCCC);
  Color get strong => _p(0xFF1F1F1F, 0xFFFFFFFF);
  Color get heading => _p(0xFF1F1F1F, 0xFFE7E7E7);
  Color get muted => _p(0xFF616161, 0xFF969696);
  Color get faint => const Color(0xFF858585);
  Color get lock => _p(0xFFA0A0A0, 0xFF6B6B6B);
  Color get hover => _p(0xFFE8E8E8, 0xFF2A2D2E);
  Color get tabHover => _p(0xFFE8E8E8, 0xFF1F1F1F);
  Color get buttonHover => _p(0xFFDCDCDC, 0xFF3C3C3C);
  Color get active => _p(0xFFE4E6F1, 0xFF37373D);
  Color get dot => _p(0xFF616161, 0xFFCCCCCC);
  Color get chip => _p(0xFFE8E8E8, 0xFF2A2D2E);
  Color get danger => _p(0xFFA1260D, 0xFFF48771);
  Color get dangerBg => _p(0xFFFDE7E9, 0xFF5A1D1D);
  Color get gutter => _p(0xFF237893, 0xFF858585);
  Color get gutterActive => _p(0xFF0B216F, 0xFFC6C6C6);
  Color get input => _p(0xFFFFFFFF, 0xFF1E1E1E);
  Color get inputBorder => _p(0xFFCECECE, 0xFF3C3C3C);
  Color get terminalBg => _p(0xFFFFFFFF, 0xFF181818);

  static const blue = Color(0xFF0078D4);
  static const button = Color(0xFF0E639C);
  static const buttonHovered = Color(0xFF1177BB);
  static const statusBar = Color(0xFF007ACC);
  static const deleteRed = Color(0xFFC72E0F);
  static const deleteRedHover = Color(0xFFA1260D);
}

/// LANGUAGES: extension → (Monaco language, status bar name).
const codeLanguages = {
  'js': ('javascript', 'JavaScript'),
  'jsx': ('javascript', 'JavaScript JSX'),
  'mjs': ('javascript', 'JavaScript'),
  'ts': ('typescript', 'TypeScript'),
  'tsx': ('typescript', 'TypeScript JSX'),
  'json': ('json', 'JSON'),
  'css': ('css', 'CSS'),
  'html': ('html', 'HTML'),
  'md': ('markdown', 'Markdown'),
};

String extensionOf(String path) {
  final dot = path.lastIndexOf('.');
  return dot == -1 ? path.toLowerCase() : path.substring(dot + 1).toLowerCase();
}

(String, String) languageOf(String path) => codeLanguages[extensionOf(path)] ?? ('plaintext', /*tr*/ 'Plain text');

/// FileIcon.
Widget codeFileIcon(String path, bool dark) {
  final extension = extensionOf(path);
  if (extension == 'css') return const Icon(LucideIcons.palette, size: 14, color: Color(0xFF519ABA));
  if (extension == 'json') return Icon(LucideIcons.braces, size: 14, color: Color(dark ? 0xFFCBCB41 : 0xFFA68A00));
  if (const ['js', 'jsx', 'mjs', 'ts', 'tsx'].contains(extension)) {
    return Icon(LucideIcons.fileCode2, size: 14, color: Color(dark ? 0xFF61DAFB : 0xFF0E7FA3));
  }
  return const Icon(LucideIcons.fileText, size: 14, color: Color(0xFF858585));
}

// ── Syntax colouring ─────────────────────────────────────────────────────────

enum _Tok { comment, string, keyword, control, number, tag, component, function, key, property, attr }

Color _tokColor(_Tok tok, bool dark) => Color(switch (tok) {
  _Tok.comment => dark ? 0xFF6A9955 : 0xFF008000,
  _Tok.string => dark ? 0xFFCE9178 : 0xFFA31515,
  _Tok.keyword => dark ? 0xFF569CD6 : 0xFF0000FF,
  _Tok.control => dark ? 0xFFC586C0 : 0xFFAF00DB,
  _Tok.number => dark ? 0xFFB5CEA8 : 0xFF098658,
  _Tok.tag => dark ? 0xFF569CD6 : 0xFF800000,
  _Tok.component => dark ? 0xFF4EC9B0 : 0xFF267F99,
  _Tok.function => dark ? 0xFFDCDCAA : 0xFF795E26,
  _Tok.key => dark ? 0xFF9CDCFE : 0xFF0451A5,
  _Tok.property => dark ? 0xFF9CDCFE : 0xFFE50000,
  _Tok.attr => dark ? 0xFF9CDCFE : 0xFFE50000,
});

const _control = 'import|from|export|default|return|if|else|for|while|do|switch|case|break|continue|try|catch|finally|throw|await|yield|as';
const _storage =
    'const|let|var|function|class|extends|new|this|typeof|instanceof|in|of|async|true|false|null|undefined|void|delete|static|get|set|super|interface|type|enum|implements|public|private|protected|readonly';

final _jsPattern = RegExp(
  r'(//[^\n]*|/\*[\s\S]*?(?:\*/|$))' // 1 comment
  r'''|("(?:[^"\\\n]|\\.)*"?|'(?:[^'\\\n]|\\.)*'?|`(?:[^`\\]|\\[\s\S])*`?)''' // 2 string
  r'|(</?)([A-Za-z][\w.]*)' // 3 bracket, 4 tag name
  '|\\b($_control)\\b' // 5 control
  '|\\b($_storage)\\b' // 6 storage
  r'|\b(\d[\d_]*(?:\.\d+)?)\b' // 7 number
  r'|([A-Za-z_$][\w$]*)(?=\s*\()', // 8 function
);

final _jsonPattern = RegExp(r'("(?:[^"\\\n]|\\.)*"?)(\s*:)?|\b(true|false|null)\b|(-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)');

final _cssPattern = RegExp(
  r'(/\*[\s\S]*?(?:\*/|$))' // 1 comment
  r'''|("(?:[^"\\\n]|\\.)*"?|'(?:[^'\\\n]|\\.)*'?)''' // 2 string
  r'|([\w-]+)(?=\s*:[^{]*[;}\n])' // 3 property
  r'|(#[0-9a-fA-F]{3,8}\b|-?\d*\.?\d+(?:px|rem|em|%|vh|vw|s|ms|deg|fr)?)' // 4 number
  r'|(@[\w-]+)', // 5 at-rule
);

final _htmlPattern = RegExp(
  r'(<!--[\s\S]*?(?:-->|$))' // 1 comment
  r'|(</?)([A-Za-z][\w-]*)' // 2 bracket, 3 tag
  r'''|("[^"]*"?|'[^']*'?)''' // 4 string
  r'|([\w-]+)(?==)', // 5 attribute
);

/// The spans for [text]: plain runs in the base style, tokens coloured.
List<TextSpan> highlightCode(String text, String language, bool dark) {
  final spans = <TextSpan>[];
  var at = 0;
  void plain(int end) {
    if (end > at) spans.add(TextSpan(text: text.substring(at, end)));
  }

  void add(String part, _Tok tok) => spans.add(TextSpan(
    text: part,
    style: TextStyle(color: _tokColor(tok, dark), fontStyle: tok == _Tok.comment ? FontStyle.italic : null),
  ));

  switch (language) {
    case 'javascript' || 'typescript':
      for (final m in _jsPattern.allMatches(text)) {
        if (m.end == m.start) continue;
        plain(m.start);
        if (m[1] != null) {
          add(m[1]!, _Tok.comment);
        } else if (m[2] != null) {
          add(m[2]!, _Tok.string);
        } else if (m[4] != null) {
          spans.add(TextSpan(text: m[3]));
          final name = m[4]!;
          add(name, name[0].toUpperCase() == name[0] && name[0].toLowerCase() != name[0] ? _Tok.component : _Tok.tag);
        } else if (m[5] != null) {
          add(m[5]!, _Tok.control);
        } else if (m[6] != null) {
          add(m[6]!, _Tok.keyword);
        } else if (m[7] != null) {
          add(m[7]!, _Tok.number);
        } else {
          add(m[8]!, _Tok.function);
        }
        at = m.end;
      }
    case 'json':
      for (final m in _jsonPattern.allMatches(text)) {
        if (m.end == m.start) continue;
        plain(m.start);
        if (m[1] != null) {
          add(m[1]!, m[2] != null ? _Tok.key : _Tok.string);
          if (m[2] != null) spans.add(TextSpan(text: m[2]));
        } else if (m[3] != null) {
          add(m[3]!, _Tok.keyword);
        } else {
          add(m[4]!, _Tok.number);
        }
        at = m.end;
      }
    case 'css':
      for (final m in _cssPattern.allMatches(text)) {
        if (m.end == m.start) continue;
        plain(m.start);
        if (m[1] != null) {
          add(m[1]!, _Tok.comment);
        } else if (m[2] != null) {
          add(m[2]!, _Tok.string);
        } else if (m[3] != null) {
          add(m[3]!, _Tok.property);
        } else if (m[4] != null) {
          add(m[4]!, _Tok.number);
        } else {
          add(m[5]!, _Tok.control);
        }
        at = m.end;
      }
    case 'html':
      for (final m in _htmlPattern.allMatches(text)) {
        if (m.end == m.start) continue;
        plain(m.start);
        if (m[1] != null) {
          add(m[1]!, _Tok.comment);
        } else if (m[3] != null) {
          spans.add(TextSpan(text: m[2]));
          add(m[3]!, _Tok.tag);
        } else if (m[4] != null) {
          add(m[4]!, _Tok.string);
        } else {
          add(m[5]!, _Tok.attr);
        }
        at = m.end;
      }
    default:
      break;
  }
  plain(text.length);
  return spans;
}

/// The editor's controller: colours what it shows by [language].
class CodeController extends TextEditingController {
  CodeController({super.text, required this.language});

  final String language;

  String? _cachedText;
  bool? _cachedDark;
  List<TextSpan> _cached = const [];

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    if (withComposing && value.isComposingRangeValid) {
      return super.buildTextSpan(context: context, style: style, withComposing: withComposing);
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (_cachedText != text || _cachedDark != dark) {
      _cachedText = text;
      _cachedDark = dark;
      _cached = highlightCode(text, language, dark);
    }
    return TextSpan(style: style, children: _cached);
  }
}
