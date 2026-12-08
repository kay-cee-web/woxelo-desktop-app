import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import 'nav_registry.dart';

/// Stands in for a screen that has not been rebuilt natively yet, so every
/// sidebar entry leads somewhere and the feature stays reachable on the web.
class PendingScreen extends StatelessWidget {
  const PendingScreen({super.key, required this.path, required this.info});

  final String path;
  final PendingScreenInfo info;

  Future<void> _openOnWeb(BuildContext context) async {
    final uri = Uri.parse('${AppConfig.webAppUrl}${info.webPathFor(path)}');
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not open {url}'.trf({'url': uri}))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(info.icon, size: 30, color: p.activeNavFg),
              ),
              const SizedBox(height: 20),
              Text(info.title.tr,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: p.textStrong)),
              const SizedBox(height: 10),
              Text(
                [
                  if (info.blurb != null) info.blurb!.tr,
                  'This screen is coming to the desktop app. Until then, you can use it in the web dashboard.'.tr,
                ].join(' '),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, height: 1.6, color: p.textMuted),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: () => _openOnWeb(context),
                icon: const Icon(LucideIcons.externalLink, size: 16),
                label: Text('Open in browser'.tr),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
