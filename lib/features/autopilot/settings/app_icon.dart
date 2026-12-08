import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/theme/app_colors.dart';
import '../../projects/widgets/react_project_card.dart' show Tw, twText;

/// sidebar-settings/AppIcon.jsx: an app's brand mark, drawn from SVG so it
/// needs no image assets. `currentColor` marks (Notion, GitHub) are gray-900
/// on light and white on dark. Unknown apps show their first letter.
class AppIcon extends StatelessWidget {
  const AppIcon({super.key, required this.app, this.size = 30, this.framed = false});

  final String? app;
  final double size;

  /// A white rounded tile with the mark inset to 62%.
  final bool framed;

  static bool hasMark(String? app) => appMarks.containsKey(app);

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final label = app ?? '';
    final svg = appMarks[app];
    final markSize = framed ? (size * .62).roundToDouble() : size;
    final Widget mark = svg != null
        ? SvgPicture.string(
            svg,
            width: markSize,
            height: markSize,
            theme: SvgTheme(currentColor: dark ? Tw.white : Tw.gray900),
          )
        : Text(
            label.isEmpty ? '' : label.substring(0, 1).toUpperCase(),
            style: twText(
              (size * .38).roundToDouble().clamp(10, 999),
              weight: FontWeight.w600,
              color: dark ? Tw.gray400 : Tw.gray500,
              lineHeight: size * .5,
            ),
          );
    return Tooltip(
      message: label,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: framed
            ? BoxDecoration(
                color: dark ? AppColors.darkPage : Tw.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: dark ? AppColors.darkBorder : Tw.gray200),
              )
            : null,
        child: mark,
      ),
    );
  }
}

/// MARKS, generated from AppIcon.jsx (JSX attributes converted to SVG).
const appMarks = <String, String>{
  'google': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"><path fill="#ffc107" d="M43.611 20.083H42V20H24v8h11.303c-1.649 4.657-6.08 8-11.303 8-6.627 0-12-5.373-12-12s5.373-12 12-12c3.059 0 5.842 1.154 7.961 3.039l5.657-5.657C34.046 6.053 29.268 4 24 4 12.955 4 4 12.955 4 24s8.955 20 20 20 20-8.955 20-20c0-1.341-.138-2.65-.389-3.917z" /><path fill="#ff3d00" d="m6.306 14.691 6.571 4.819C14.655 15.108 18.961 12 24 12c3.059 0 5.842 1.154 7.961 3.039l5.657-5.657C34.046 6.053 29.268 4 24 4 16.318 4 9.656 8.337 6.306 14.691z" /><path fill="#4caf50" d="M24 44c5.166 0 9.86-1.977 13.409-5.192l-6.19-5.238A11.91 11.91 0 0 1 24 36c-5.202 0-9.619-3.317-11.283-7.946l-6.522 5.025C9.505 39.556 16.227 44 24 44z" /><path fill="#1976d2" d="M43.611 20.083H42V20H24v8h11.303a12.04 12.04 0 0 1-4.087 5.571l.003-.002 6.19 5.238C36.971 39.205 44 34 44 24c0-1.341-.138-2.65-.389-3.917z" /></svg>',
  'gmail': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"><path fill="#4caf50" d="M45 16.2l-5 2.75-5 4.75L35 40h7a3 3 0 0 0 3-3V16.2z" /><path fill="#1e88e5" d="M3 16.2l3.614 1.71L13 23.7V40H6a3 3 0 0 1-3-3V16.2z" /><path fill="#e53935" d="M35 11.2L24 19.45 13 11.2l-1 5.8 1 6.7 11 8.25 11-8.25 1-6.7z" /><path fill="#c62828" d="M3 12.298V16.2l10 7.5V11.2L9.876 8.859A4.298 4.298 0 0 0 3 12.298z" /><path fill="#fbc02d" d="M45 12.298V16.2l-10 7.5V11.2l3.124-2.341A4.298 4.298 0 0 1 45 12.298z" /></svg>',
  'google-calendar': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"><path fill="#fff" d="M13 13h22v22H13z" /><path fill="#1e88e5" d="M34 14l1-4-1-4H9a3 3 0 0 0-3 3v25l4 1 4-1V14h20z" /><path fill="#fbc02d" d="M34 42H14l-1-4 1-4h20l1 4z" /><path fill="#4caf50" d="M38 35l4-1V14l-4-1-4 1v20z" /><path fill="#e53935" d="M34 34v8l8-8z" /><path fill="#4caf50" d="M39 6h-5v8h8V9a3 3 0 0 0-3-3z" /><path fill="#1565c0" d="M39 42h-5v-8h8v5a3 3 0 0 1-3 3zM9 42h5v-8H6v5a3 3 0 0 0 3 3z" /><path fill="#1e88e5" d="M22.943 23.745a3.09 3.09 0 0 0 1.013-2.249c0-1.747-1.533-3.168-3.417-3.168-1.602 0-2.972 1.009-3.33 2.453l1.657.421c.165-.664.868-1.146 1.673-1.146.942 0 1.709.646 1.709 1.44s-.767 1.44-1.709 1.44h-.997v1.728h.997c1.081 0 1.993.751 1.993 1.64 0 .904-.866 1.64-1.931 1.64-.962 0-1.784-.61-1.914-1.418L17 26.802c.262 1.636 1.81 2.87 3.6 2.87 2.007 0 3.64-1.511 3.64-3.368 0-1.023-.504-1.941-1.297-2.559z" /><path fill="#1e88e5" d="M25.68 20.92l1.008 1.44 1.584-1.152v8.352H30V18.616h-1.44z" /></svg>',
  'slack': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"><path fill="#2eb67d" d="M33 8a4 4 0 0 0-8 0v11a4 4 0 0 0 8 0V8z" /><path fill="#2eb67d" d="M43 19a4 4 0 0 1-4 4h-4v-4a4 4 0 0 1 8 0z" /><path fill="#36c5f0" d="M8 14a4 4 0 0 0 0 8h11a4 4 0 0 0 0-8H8z" /><path fill="#36c5f0" d="M19 4a4 4 0 0 1 4 4v4h-4a4 4 0 0 1 0-8z" /><path fill="#e01e5a" d="M14 39a4 4 0 0 0 8 0V28a4 4 0 0 0-8 0v11z" /><path fill="#e01e5a" d="M4 28a4 4 0 0 1 4-4h4v4a4 4 0 0 1-8 0z" /><path fill="#ecb22e" d="M39 24a4 4 0 0 1 0 8H28a4 4 0 0 1 0-8h11z" /><path fill="#ecb22e" d="M28 43a4 4 0 0 1-4-4v-4h4a4 4 0 0 1 0 8z" /></svg>',
  'jira': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32"><path fill="#2684ff" d="M30 15.4 16 1.4 2.3 15a1.4 1.4 0 0 0 0 2L16 30.6l14-14a1.4 1.4 0 0 0 0-1.2ZM16 20.7 11.6 16 16 11.3 20.4 16Z" /><path fill="#0052cc" d="M16 11.3a7.4 7.4 0 0 1 0-10.4L6.3 10.5l5.3 5.3Z" /><path fill="#0052cc" d="M20.4 16 16 20.7a7.4 7.4 0 0 1 0 10.4l9.7-9.7Z" /></svg>',
  'notion': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32"><rect x="2" y="2" width="28" height="28" rx="4" fill="none" stroke="currentColor" stroke-width="2.5" /><path fill="currentColor" d="M10 9.5v13l2.2.4V14l7 10 2.8-.4V9l-2.2-.3v9L13.2 9Z" /></svg>',
  'google-docs': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"><path fill="#2196f3" d="M29 6H12a3 3 0 0 0-3 3v30a3 3 0 0 0 3 3h24a3 3 0 0 0 3-3V16l-10-10z" /><path fill="#bbdefb" d="M29 6v7a3 3 0 0 0 3 3h7L29 6z" /><path fill="#fff" d="M16 22h16v2.5H16zm0 5.5h16V30H16zm0 5.5h11v2.5H16z" /></svg>',
  'google-slides': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"><path fill="#f9a825" d="M29 6H12a3 3 0 0 0-3 3v30a3 3 0 0 0 3 3h24a3 3 0 0 0 3-3V16l-10-10z" /><path fill="#ffe082" d="M29 6v7a3 3 0 0 0 3 3h7L29 6z" /><path fill="#fff" d="M15 22h18v13H15z" /><path fill="#f9a825" d="M17.5 24.5h13v8h-13z" /></svg>',
  'outlook': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"><path fill="#1976d2" d="M43 13H24v22h19a2 2 0 0 0 2-2V15a2 2 0 0 0-2-2z" /><path fill="#90caf9" d="M45 15.5 34.5 24 45 32.5z" /><path fill="#e3f2fd" d="M24 13h19l-9.5 9z" /><path fill="#0d47a1" d="M3 9.5 27 6v36L3 38.5z" /><path fill="#fff" d="M15 16.6c-4 0-6.6 3-6.6 7.5s2.6 7.4 6.6 7.4 6.6-3 6.6-7.5-2.6-7.4-6.6-7.4zm0 12c-2 0-3.3-1.8-3.3-4.6s1.3-4.6 3.3-4.6 3.3 1.8 3.3 4.6-1.3 4.6-3.3 4.6z" /></svg>',
  'intercom': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"><rect x="4" y="4" width="40" height="40" rx="9" fill="#1f8ded" /><g fill="#fff"><rect x="12" y="14" width="3" height="16" rx="1.5" /><rect x="18.5" y="11" width="3" height="21" rx="1.5" /><rect x="25" y="11" width="3" height="21" rx="1.5" /><rect x="31.5" y="14" width="3" height="16" rx="1.5" /></g><path fill="none" stroke="#fff" stroke-width="3" stroke-linecap="round" d="M12.5 33.5c3.4 2.4 7.3 3.6 11.5 3.6s8.1-1.2 11.5-3.6" /></svg>',
  'google-analytics': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"><rect x="30" y="6" width="11" height="36" rx="5.5" fill="#f9a825" /><rect x="18" y="18" width="11" height="24" rx="5.5" fill="#fb8c00" /><circle cx="12" cy="36.5" r="5.5" fill="#fb8c00" /></svg>',
  'whatsapp': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"><path fill="none" stroke="#25d366" stroke-width="3" stroke-linejoin="round" d="M24 5a19 19 0 0 0-16.4 28.6L5 43l9.7-2.5A19 19 0 1 0 24 5Z" /><path fill="#25d366" d="M18.4 15.6c-.4-.9-.8-.9-1.2-.9h-1c-.4 0-1 .1-1.5.7-.5.6-1.9 1.9-1.9 4.5s2 5.2 2.2 5.6c.3.4 3.8 6.1 9.4 8.3 4.7 1.8 5.6 1.5 6.6 1.4 1-.1 3.2-1.3 3.7-2.6.5-1.3.5-2.4.3-2.6-.1-.2-.5-.4-1.1-.7-.6-.3-3.2-1.6-3.7-1.8-.5-.2-.9-.3-1.2.3-.4.6-1.4 1.7-1.7 2.1-.3.4-.6.4-1.2.1-.6-.3-2.3-.9-4.4-2.7-1.6-1.4-2.7-3.2-3-3.8-.3-.6 0-.9.3-1.2l.9-1c.3-.4.4-.6.6-1 .2-.4.1-.8 0-1.1-.2-.3-1.2-2.9-1.6-3.9Z" /></svg>',
  'telegram': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"><circle cx="24" cy="24" r="20" fill="#2ba0dd" /><path fill="#fff" d="m34.7 15.3-4 19.2c-.3 1.3-1.1 1.6-2.2 1L22.4 31l-2.9 2.8c-.3.3-.6.6-1.2.6l.4-6 10.9-9.8c.5-.4-.1-.7-.8-.3l-13.4 8.4-5.8-1.8c-1.2-.4-1.3-1.2.3-1.9l22.6-8.7c1-.4 1.9.2 1.6 1Z" /><path fill="#d2e5f1" d="m18.7 34.4.4-6 1.5-1.4 1.8 4-.7.6z" /></svg>',
  'imessage': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"><rect x="4" y="4" width="40" height="40" rx="9" fill="#2ecc4a" /><path fill="#fff" d="M24 12c-6.6 0-12 4.3-12 9.7 0 3.1 1.8 5.8 4.6 7.6-.3 1.9-1.3 3.6-2.8 4.9 2.4-.3 4.6-1.2 6.4-2.6 1.2.3 2.5.5 3.8.5 6.6 0 12-4.3 12-9.7S30.6 12 24 12Z" /></svg>',
  'chrome': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"><path fill="#fbbc04" d="M24 24 34 6.68A20 20 0 0 1 34 41.32Z" /><path fill="#34a853" d="M24 24 34 6.68A20 20 0 0 1 34 41.32Z" transform="rotate(120 24 24)" /><path fill="#ea4335" d="M24 24 34 6.68A20 20 0 0 1 34 41.32Z" transform="rotate(240 24 24)" /><circle cx="24" cy="24" r="9.5" fill="#fff" /><circle cx="24" cy="24" r="7.5" fill="#4285f4" /></svg>',
  'linear': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"><circle cx="24" cy="24" r="20" fill="#5e6ad2" /><g fill="none" stroke="#fff" stroke-width="2.4" stroke-linecap="round" opacity="0.95"><path d="M8.6 29.4 18.6 39.4" /><path d="M6.2 21.6 26.4 41.8" /><path d="M7.4 13.9 34.1 40.6" /><path d="M13.9 7.4 40.6 34.1" /><path d="M21.6 6.2 41.8 26.4" /><path d="M29.4 8.6 39.4 18.6" /></g></svg>',
  // Lucide's GitHub mark (the web uses lucide-react's <Github>; the Flutter
  // Lucide set has no brand icons), stroked in currentColor.
  'github': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M15 22v-4a4.8 4.8 0 0 0-1-3.5c3 0 6-2 6-5.5.08-1.25-.27-2.48-1-3.5.28-1.15.28-2.35 0-3.5 0 0-1 0-3 1.5-2.64-.5-5.36-.5-8 0C6 2 5 2 5 2c-.3 1.15-.3 2.35 0 3.5A5.403 5.403 0 0 0 4 9c0 3.5 3 5.5 6 5.5-.39.49-.68 1.05-.85 1.65-.17.6-.22 1.23-.15 1.85v4"/><path d="M9 18c-4.51 2-5-2-7-2"/></svg>',
};
