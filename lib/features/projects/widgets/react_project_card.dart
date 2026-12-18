import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lucide_icons_flutter/lucide_icons_weights.dart';

import '../../../core/config/app_config.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/navigation/app_links.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/hoverable.dart';
import '../../../core/widgets/popover.dart';

/// react-site/ReactProjectCards.jsx — the "new project" menu and tile, a
/// project's status, and its grid card and table row — plus the shared shape
/// and routing helpers from cards/projectCardConfig.js, the delete flow from
/// cards/useProjectCardActions.js and the ConfirmDialog it opens.
///
/// Thumbnails: the web draws `preview_url` live in an iframe. The desktop app
/// has no web view yet, so every card shows the web's own no-preview artwork
/// (and the phone frame for app types) instead.

// ── Tailwind colours the web cards use ──────────────────────────────────────

abstract final class Tw {
  static const white = Colors.white;
  static const black = Colors.black;

  static const gray50 = AppColors.gray50;
  static const gray100 = AppColors.gray100;
  static const gray200 = AppColors.gray200;
  static const gray300 = AppColors.gray300;
  static const gray400 = AppColors.gray400;
  static const gray500 = AppColors.gray500;
  static const gray600 = AppColors.gray600;
  static const gray700 = AppColors.gray700;
  static const gray800 = AppColors.gray800;
  static const gray900 = AppColors.gray900;

  // primary-* (tailwind.config.js): 700–950 are all #1d1d67.
  static const primary50 = AppColors.primary50;
  static const primary100 = AppColors.primary100;
  static const primary300 = AppColors.primary300;
  static const primary400 = AppColors.primary400;
  static const primary500 = AppColors.primary500;
  static const primary600 = AppColors.primary;
  static const primary700 = AppColors.primary700;
  static const primary900 = AppColors.primary700;

  static const darkBg = AppColors.darkPage;
  static const darkCard = AppColors.darkCard;
  static const darkBorder = AppColors.darkBorder;
  static const darkBold = AppColors.darkBold;

  static const blue50 = Color(0xFFEFF6FF);
  static const blue300 = Color(0xFF93C5FD);
  static const blue500 = Color(0xFF3B82F6);
  static const blue700 = Color(0xFF1D4ED8);
  static const blue900 = Color(0xFF1E3A8A);

  static const red50 = Color(0xFFFEF2F2);
  static const red200 = Color(0xFFFECACA);
  static const red300 = Color(0xFFFCA5A5);
  static const red400 = Color(0xFFF87171);
  static const red500 = Color(0xFFEF4444);
  static const red600 = Color(0xFFDC2626);
  static const red700 = Color(0xFFB91C1C);
  static const red800 = Color(0xFF991B1B);
  static const red900 = Color(0xFF7F1D1D);

  static const amber50 = Color(0xFFFFFBEB);
  static const amber200 = Color(0xFFFDE68A);
  static const amber300 = Color(0xFFFCD34D);
  static const amber400 = Color(0xFFFBBF24);
  static const amber500 = Color(0xFFF59E0B);
  static const amber600 = Color(0xFFD97706);
  static const amber700 = Color(0xFFB45309);
  static const amber800 = Color(0xFF92400E);
  static const amber900 = Color(0xFF78350F);

  static const emerald50 = Color(0xFFECFDF5);
  static const emerald300 = Color(0xFF6EE7B7);
  static const emerald400 = Color(0xFF34D399);
  static const emerald500 = Color(0xFF10B981);
  static const emerald600 = Color(0xFF059669);
  static const emerald700 = Color(0xFF047857);
  static const emerald900 = Color(0xFF064E3B);

  static const violet100 = Color(0xFFEDE9FE);
  static const violet400 = Color(0xFFA78BFA);
  static const violet500 = Color(0xFF8B5CF6);
  static const violet600 = Color(0xFF7C3AED);

  static const teal100 = Color(0xFFCCFBF1);
  static const teal500 = Color(0xFF14B8A6);
  static const orange600 = Color(0xFFEA580C);
  static const sky400 = Color(0xFF38BDF8);
  static const purple500 = Color(0xFFA855F7);

  static const shadowSm = [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))];
  static const shadow = [
    BoxShadow(color: Color(0x1A000000), blurRadius: 3, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x1A000000), blurRadius: 2, offset: Offset(0, 1), spreadRadius: -1),
  ];
  static const shadowMd = [
    BoxShadow(color: Color(0x1A000000), blurRadius: 6, offset: Offset(0, 4), spreadRadius: -1),
    BoxShadow(color: Color(0x1A000000), blurRadius: 4, offset: Offset(0, 2), spreadRadius: -2),
  ];
  static const shadowLg = [
    BoxShadow(color: Color(0x1A000000), blurRadius: 15, offset: Offset(0, 10), spreadRadius: -3),
    BoxShadow(color: Color(0x1A000000), blurRadius: 6, offset: Offset(0, 4), spreadRadius: -4),
  ];
  static const shadowXl = [
    BoxShadow(color: Color(0x1A000000), blurRadius: 25, offset: Offset(0, 20), spreadRadius: -5),
    BoxShadow(color: Color(0x1A000000), blurRadius: 10, offset: Offset(0, 8), spreadRadius: -6),
  ];
  static const shadow2xl = [BoxShadow(color: Color(0x40000000), blurRadius: 50, offset: Offset(0, 25), spreadRadius: -12)];
}

/// A Tailwind text size with its default line height.
TextStyle twText(double size, {FontWeight? weight, Color? color, double? lineHeight, TextDecoration? decoration}) {
  final line = lineHeight ??
      switch (size) {
        12 => 16.0,
        14 => 20.0,
        16 => 24.0,
        18 => 28.0,
        20 => 28.0,
        48 => 48.0,
        _ => size * 1.5,
      };
  return TextStyle(
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: line / size,
    decoration: decoration,
    decorationColor: color,
  );
}

/// `animate-spin` on lucide's Loader2.
class SpinIcon extends StatefulWidget {
  const SpinIcon({super.key, this.icon = LucideIcons.loaderCircle, this.size = 16, this.color});

  final IconData icon;
  final double size;
  final Color? color;

  @override
  State<SpinIcon> createState() => _SpinIconState();
}

class _SpinIconState extends State<SpinIcon> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
        turns: _controller,
        child: Icon(widget.icon, size: widget.size, color: widget.color),
      );
}

// ── projectCardConfig.js ─────────────────────────────────────────────────────

const reactSiteType = 'react_site';
const reactAppType = 'react_app';
const reactFunnelType = 'react_funnel';
const reactConverterType = 'react_app_converter';

/// The API root each React project kind is served from.
const reactApiRoots = {
  reactSiteType: '/react-sites',
  reactAppType: '/react-apps',
  reactFunnelType: '/react-funnels',
  reactConverterType: '/app-converters',
};

bool isReactType(String type) => reactApiRoots.containsKey(type);

/// isMobileAppType: built as an app, or a site wrapped as one.
bool isMobileAppType(String type) =>
    type == 'mobile_app' || type == 'website_to_mobileapp' || type == reactAppType || type == reactConverterType;

/// getProjectIcon: fallback artwork for a card with no thumbnail.
IconData projectIconFor(String type) {
  if (isMobileAppType(type)) return LucideIcons.smartphone;
  if (type == 'legal_page') return LucideIcons.scale;
  if (type == reactFunnelType) return LucideIcons.funnel;
  return LucideIcons.globe;
}

/// The same icon in a lighter stroke (lucide's `strokeWidth`).
IconData projectIconForWeight(String type, int weight) {
  final mobile = isMobileAppType(type);
  final legal = type == 'legal_page';
  final funnel = type == reactFunnelType;
  return switch (weight) {
    100 => mobile ? LucideIcons100.smartphone : legal ? LucideIcons100.scale : funnel ? LucideIcons100.funnel : LucideIcons100.globe,
    200 => mobile ? LucideIcons200.smartphone : legal ? LucideIcons200.scale : funnel ? LucideIcons200.funnel : LucideIcons200.globe,
    300 => mobile ? LucideIcons300.smartphone : legal ? LucideIcons300.scale : funnel ? LucideIcons300.funnel : LucideIcons300.globe,
    _ => projectIconFor(type),
  };
}

/// projectTypeLabel: the human label for a raw project type.
String projectTypeLabel(String type) => switch (type) {
      reactSiteType => 'Website'.tr,
      reactAppType => 'Mobile App'.tr,
      reactFunnelType => 'Sales Funnel'.tr,
      reactConverterType => 'App Converter'.tr,
      'mobile_app' => 'Mobile App'.tr,
      'website_to_mobileapp' => 'Website to Mobile App'.tr,
      'legal_page' => 'Legal Page'.tr,
      _ => 'Website'.tr,
    };

/// What a project is *about* (E-Commerce, Real Estate, …) — projectCategory().
@immutable
class ProjectCategory {
  const ProjectCategory({required this.key, required this.label, required this.value});

  final String key;
  final String label;

  /// The backend's own wording, for the tooltip.
  final String value;
}

String _categoryKey(String value) => value
    .toLowerCase()
    .replaceAll('&', ' and ')
    .replaceAll(RegExp('[^a-z0-9]+'), ' ')
    .trim();

const _categoryLabels = {
  'ecommerce': 'E-Commerce',
  'e commerce': 'E-Commerce',
  'e commerce and retail': 'E-Commerce',
  'ecommerce and retail': 'E-Commerce',
  'retail and ecommerce': 'E-Commerce',
  'software saas': 'SaaS',
  'saas': 'SaaS',
  'technology and it': 'Technology',
  'real estate': 'Real Estate',
  'personal and lifestyle': 'Lifestyle',
};

const _acronyms = {'it', 'ai', 'seo', 'saas', 'pwa', 'api', 'crm', 'hr', 'b2b', 'b2c', 'faq'};
const _projectTypeValues = ['website', 'mobile_app', 'website_to_mobileapp', 'legal_page'];

String _titleize(String value) => value
    .trim()
    .replaceAll('/', ' / ')
    .split(RegExp(r'\s+'))
    .map((w) => _acronyms.contains(w.toLowerCase())
        ? w.toUpperCase()
        : (w.isEmpty ? w : w[0].toUpperCase() + w.substring(1).toLowerCase()))
    .join(' ');

/// The category a raw /projects row belongs to, or null.
ProjectCategory? projectCategoryOf(Map row) {
  final item = row['item'] is Map ? row['item'] as Map : row;
  final kind = '${row['type'] ?? ''}'.toLowerCase().trim();
  Object? raw = item['website_type'] ?? item['mobileapp_type'] ?? row['website_type'] ?? row['mobileapp_type'];
  if ((raw == null || raw == '') && kind == 'legal_page') raw = item['type'];
  if (raw is! String || raw.isEmpty) return null;
  final key = _categoryKey(raw);
  if (key.isEmpty) return null;
  if (key == _categoryKey(kind) || _projectTypeValues.any((t) => key == _categoryKey(t))) return null;
  final paren = RegExp(r'\(([A-Za-z0-9]{2,8})\)').firstMatch(raw)?.group(1);
  return ProjectCategory(key: key, label: _categoryLabels[key] ?? paren ?? _titleize(raw), value: raw.trim());
}

/// One project as every card here renders it — the normalised row shape of
/// normalizeProject() and builderCatalog.js's per-mode `toCard`s.
@immutable
class CardProject {
  const CardProject({
    required this.id,
    required this.type,
    required this.name,
    this.projectId,
    this.itemId,
    this.slug,
    this.url = '',
    this.status = 'draft',
    this.buildStatus,
    this.buildProgress = '',
    this.unpublishedChanges = false,
    this.address = '',
    this.thumbnailUrl = '',
    this.thumbnailPhone = false,
    this.appIcon = '',
    this.appColor,
    this.isTemplate = false,
    this.templateCategory = '',
    this.templateUses = 0,
    this.description = '',
    this.category,
    this.createdAt,
    this.updatedAt,
  });

  /// project_id, or `type:slug` for a converted app that has none.
  final String id;

  /// Raw kind: react_site, react_app, react_funnel, react_app_converter,
  /// website, mobile_app, legal_page, website_to_mobileapp, …
  final String type;
  final String name;
  final int? projectId;
  final String? itemId;
  final String? slug;

  /// The live address; empty until published.
  final String url;

  /// `published` | `draft` | `active`.
  final String status;
  final String? buildStatus;
  final String buildProgress;
  final bool unpublishedChanges;
  final String address;

  /// `preview_url` — a live page the desktop cannot draw yet.
  final String thumbnailUrl;
  final bool thumbnailPhone;
  final String appIcon;
  final Color? appColor;
  final bool isTemplate;
  final String templateCategory;
  final int templateUses;
  final String description;
  final ProjectCategory? category;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// touchedAt() in useRecentProjects: when it was last worked on.
  DateTime? get touched => updatedAt ?? createdAt;

  CardProject copyWith({String? name, String? slug}) => CardProject(
        id: id,
        type: type,
        name: name ?? this.name,
        projectId: projectId,
        itemId: itemId,
        slug: slug ?? this.slug,
        url: url,
        status: status,
        buildStatus: buildStatus,
        buildProgress: buildProgress,
        unpublishedChanges: unpublishedChanges,
        address: address,
        thumbnailUrl: thumbnailUrl,
        thumbnailPhone: thumbnailPhone,
        appIcon: appIcon,
        appColor: appColor,
        isTemplate: isTemplate,
        templateCategory: templateCategory,
        templateUses: templateUses,
        description: description,
        category: category,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );

  static String? _s(Object? v) {
    if (v == null) return null;
    final s = '$v'.trim();
    return s.isEmpty ? null : s;
  }

  static int? _i(Object? v) => v == null ? null : int.tryParse('$v');
  static DateTime? _d(Object? v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();
  static bool _b(Object? v) => v == true || v == 1 || v == '1' || v == 'true';

  static String _lastProgress(Object? progress) =>
      progress is List && progress.isNotEmpty && progress.last is Map ? '${(progress.last as Map)['message'] ?? ''}' : '';

  static Color? _color(Object? v) {
    final hex = _s(v)?.replaceFirst('#', '');
    if (hex == null || (hex.length != 6 && hex.length != 3)) return null;
    final full = hex.length == 3 ? hex.split('').map((c) => '$c$c').join() : hex;
    final n = int.tryParse(full, radix: 16);
    return n == null ? null : Color(0xFF000000 | n);
  }

  /// reactWebCard(type): a React website or funnel.
  factory CardProject.reactWeb(String type, Map j) {
    final published = _b(j['published']);
    return CardProject(
      id: '${j['project_id'] ?? '$type:${j['slug']}'}',
      itemId: _s(j['id']),
      projectId: _i(j['project_id']),
      name: _s(j['name']) ?? 'Untitled Project'.tr,
      url: published ? (_s(j['live_url']) ?? _s(j['address']) ?? '') : '',
      status: published ? 'published' : 'draft',
      buildStatus: _s(j['status']),
      buildProgress: _lastProgress(j['progress']),
      unpublishedChanges: _b(j['unpublished_changes']),
      address: _s(j['address']) ?? '',
      thumbnailUrl: _s(j['preview_url']) ?? '',
      type: type,
      slug: _s(j['slug']),
      description: _s(j['description']) ?? '',
      isTemplate: _b(j['is_template']),
      templateCategory: _s(j['template_category']) ?? '',
      templateUses: _i(j['template_uses']) ?? 0,
      createdAt: _d(j['created_at']),
      updatedAt: _d(j['updated_at']),
    );
  }

  /// catalogFor('reactMobile').history.toCard.
  factory CardProject.reactApp(Map j) {
    final published = _b(j['published']);
    final appUrl = _s(j['app_url']) ?? '';
    return CardProject(
      id: '${j['project_id'] ?? '$reactAppType:${j['slug']}'}',
      itemId: _s(j['id']),
      projectId: _i(j['project_id']),
      name: _s(j['name']) ?? 'Untitled Project'.tr,
      url: published ? appUrl : '',
      status: published ? 'published' : 'draft',
      buildStatus: _s(j['status']),
      buildProgress: _lastProgress(j['progress']),
      unpublishedChanges: _b(j['unpublished_changes']),
      address: appUrl.replaceFirst(RegExp(r'^https?://'), ''),
      thumbnailUrl: _s(j['preview_url']) ?? '',
      thumbnailPhone: true,
      type: reactAppType,
      slug: _s(j['slug']),
      description: _s(j['description']) ?? '',
      isTemplate: _b(j['is_template']),
      templateCategory: _s(j['template_category']) ?? '',
      templateUses: _i(j['template_uses']) ?? 0,
      createdAt: _d(j['created_at']),
      updatedAt: _d(j['updated_at']),
    );
  }

  /// catalogFor('reactConverter').history.toCard.
  factory CardProject.reactConverter(Map j) {
    final lastBuild = j['last_build'];
    return CardProject(
      id: '${j['project_id'] ?? '$reactConverterType:${j['slug']}'}',
      projectId: _i(j['project_id']),
      name: _s(j['name']) ?? 'Untitled app'.tr,
      url: _s(j['url']) ?? '',
      status: lastBuild is Map && lastBuild['status'] == 'finished' ? 'published' : 'draft',
      thumbnailUrl: _s(j['preview_url']) ?? '',
      thumbnailPhone: true,
      type: reactConverterType,
      appIcon: _s(j['icon']) ?? '',
      appColor: _color(j['color']),
      slug: _s(j['slug']),
      createdAt: _d(j['created_at']),
      updatedAt: _d(j['updated_at']),
    );
  }

  /// A React list row as useRecentProjects keeps it: just enough to rank,
  /// name and open it.
  factory CardProject.recentReact(String type, Map j) => CardProject(
        id: '${j['project_id'] ?? '$type:${j['slug']}'}',
        projectId: _i(j['project_id']),
        name: _s(j['name']) ?? 'Untitled Project'.tr,
        type: type,
        slug: _s(j['slug']),
        thumbnailUrl: _s(j['preview_url']) ?? '',
        createdAt: _d(j['created_at']),
        updatedAt: _d(j['updated_at']),
      );

  /// normalizeProject() + projectDisplayName(): a nested /projects row.
  factory CardProject.fromProjectsRow(Map row) {
    final item = row['item'] is Map ? row['item'] as Map : const {};
    var status = 'draft';
    if (item['status'] is num) {
      status = item['status'] == 1 ? 'published' : 'draft';
    } else if (row['status'] == 'active') {
      status = 'active';
    }
    final rawType = '${row['type'] ?? ''}'.toLowerCase().trim();
    final type = switch (rawType) {
      'legal_page' => 'legal_page',
      'mobile_app' => 'mobile_app',
      'website_to_mobile' || 'website_to_mobileapp' => 'website_to_mobileapp',
      'converted_website' => 'converted_website',
      _ => 'website',
    };
    final candidates = rawType == 'legal_page' ? [item['title'], item['name'], row['name']] : [row['name'], item['name']];
    final name = candidates.whereType<String>().map((s) => s.trim()).firstWhere((s) => s.isNotEmpty,
        orElse: () => 'Untitled Project'.tr);
    return CardProject(
      id: '${row['id']}',
      itemId: _s(item['id']),
      name: name,
      projectId: _i(item['project_id']) ?? _i(row['id']),
      url: _s(item['website_url']) ??
          _s(item['mobileapp_url']) ??
          _s(item['whitelabel_url']) ??
          _s(item['url']) ??
          _s(row['url']) ??
          _s(row['domain']) ??
          '',
      status: status,
      type: type,
      slug: _s(item['slug']) ?? _s(row['slug']),
      category: projectCategoryOf(row),
      description: _s(item['description']) ?? _s(row['description']) ?? '',
      isTemplate: _b(item['is_template']) || _s(item['temp_name']) != null || _b(row['is_template']),
      createdAt: _d(item['created_at']) ?? _d(row['created_at']),
      updatedAt: _d(item['updated_at']) ?? _d(row['updated_at']),
    );
  }
}

/// getAIEditUrl: where "Edit with AI" sends a project — always a builder.
String aiEditUrl(CardProject p) {
  final slug = p.slug;
  return switch (p.type) {
    reactSiteType => '/react-site-builder/$slug',
    reactAppType => '/react-app-builder/$slug',
    reactFunnelType => '/react-funnel-builder/$slug',
    reactConverterType => '/react-app-converter/$slug',
    'legal_page' => '/legal-page-builder/$slug?type=legal_page',
    'mobile_app' => '/ai-mobile-app-builder/chat/$slug?appId=${p.id}&type=${p.type}',
    'website_to_mobileapp' => '/ai-website-to-app-converter/chat/$slug',
    _ => '/website-builder-mode?type=${p.type}&slug=$slug',
  };
}

/// getCustomEditUrl: the non-AI editor (Settings for a converted website).
String customEditUrl(CardProject p) => switch (p.type) {
      reactConverterType => '/react-app-converter/${p.slug}',
      'website_to_mobileapp' => '/ai-website-to-app-converter/settings/${p.slug}?type=${p.type}',
      'legal_page' => '/website-editor/${p.slug}?type=legal_page',
      'mobile_app' => '/mobile-editor/${p.slug}',
      _ => '/website-editor/${p.slug}',
    };

/// getProjectViewLink: where a card's link sends someone to view the thing.
/// `href` is a full URL for the browser.
({String href, String label})? projectViewLink(CardProject p) {
  String full(String url) => url.startsWith('http') ? url : 'https://$url';
  if (p.type == 'website') return p.url.isEmpty ? null : (href: full(p.url), label: p.url);
  if ((p.type == 'mobile_app' || p.type == 'legal_page') && p.slug != null) {
    final path = p.type == 'mobile_app' ? '/mobile/${p.slug}' : '/legal/${p.slug}';
    return (href: '${AppConfig.webAppUrl}$path', label: '${AppConfig.webAppUrl}$path');
  }
  return p.url.isEmpty ? null : (href: full(p.url), label: p.url);
}

// ── Status ───────────────────────────────────────────────────────────────────

enum CardStatus { building, failed, changes, live, draft }

const cardStatusLabels = {
  CardStatus.live: /*tr*/ 'Live',
  CardStatus.changes: /*tr*/ 'Changes to publish',
  CardStatus.building: /*tr*/ 'Building',
  CardStatus.failed: /*tr*/ 'Build failed',
  CardStatus.draft: /*tr*/ 'Not published',
};

const _busyStatuses = {'queued', 'generating', 'building'};

/// projectStatus(): a build in progress or failed says more than whether
/// the project is published.
CardStatus cardStatusOf(CardProject p) {
  if (_busyStatuses.contains(p.buildStatus)) return CardStatus.building;
  if (p.buildStatus == 'failed') return CardStatus.failed;
  if (p.status != 'published') return CardStatus.draft;
  return p.unpublishedChanges ? CardStatus.changes : CardStatus.live;
}

({Color bg, Color fg, Color dot}) _statusTone(CardStatus s, bool dark) => switch (s) {
      CardStatus.building => (
          bg: dark ? Tw.blue900.withValues(alpha: .3) : Tw.blue50,
          fg: dark ? Tw.blue300 : Tw.blue700,
          dot: Tw.blue500
        ),
      CardStatus.failed => (
          bg: dark ? Tw.red900.withValues(alpha: .3) : Tw.red50,
          fg: dark ? Tw.red300 : Tw.red700,
          dot: Tw.red500
        ),
      CardStatus.changes => (
          bg: dark ? Tw.amber900.withValues(alpha: .3) : Tw.amber50,
          fg: dark ? Tw.amber300 : Tw.amber700,
          dot: Tw.amber500
        ),
      CardStatus.live => (
          bg: dark ? Tw.emerald900.withValues(alpha: .3) : Tw.emerald50,
          fg: dark ? Tw.emerald300 : Tw.emerald700,
          dot: Tw.emerald500
        ),
      CardStatus.draft => (bg: dark ? Tw.gray800 : Tw.gray100, fg: dark ? Tw.gray300 : Tw.gray700, dot: Tw.gray400),
    };

/// The status pill: a dot and a label.
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.status, this.onArtwork = false});

  final CardStatus status;

  /// On a card's artwork: shadow-sm, and `dark:!bg-gray-900`.
  final bool onArtwork;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final tone = _statusTone(status, dark);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        color: onArtwork && dark ? Tw.gray900 : tone.bg,
        borderRadius: BorderRadius.circular(999),
        boxShadow: onArtwork ? Tw.shadowSm : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 6, height: 6, decoration: BoxDecoration(color: tone.dot, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(cardStatusLabels[status]!.tr,
              softWrap: false, style: twText(12, weight: FontWeight.w600, color: tone.fg)),
        ],
      ),
    );
  }
}

// ── Type info ────────────────────────────────────────────────────────────────

class _TypeInfo {
  const _TypeInfo(this.building, this.label, this.icon, this.light, this.dark, this.tile);

  /// "Building your …" on the card while a build runs.
  final String building;
  final String label;
  final IconData icon;
  final Color light;
  final Color dark;
  final Color tile;
}

const _websiteInfo = _TypeInfo(/*tr*/ 'Building your website', /*tr*/ 'Website', LucideIcons.globe, Tw.primary600, Tw.primary400, Tw.teal500);
const _typeInfos = {
  reactAppType: _TypeInfo(/*tr*/ 'Building your app', /*tr*/ 'Mobile app', LucideIcons.smartphone, Tw.violet600, Tw.violet400, Tw.violet500),
  reactFunnelType: _TypeInfo(/*tr*/ 'Building your funnel', /*tr*/ 'Sales funnel', LucideIcons.funnel, Tw.amber700, Tw.amber400, Tw.amber600),
  reactConverterType:
      _TypeInfo(/*tr*/ 'Building your app', /*tr*/ 'Converted app', LucideIcons.monitorSmartphone, Tw.emerald700, Tw.emerald400, Tw.emerald600),
};

_TypeInfo _typeInfo(CardProject p) => _typeInfos[p.type] ?? _websiteInfo;

/// Shown in a phone: built apps, and websites wrapped as apps.
bool _isApp(CardProject p) => p.type == reactAppType || p.type == reactConverterType;

String _liveHref(CardProject p) => p.url.isEmpty ? '' : (p.url.startsWith('http') ? p.url : 'https://${p.url}');

/// timeAgo() in ReactProjectCards.jsx.
String timeAgo(DateTime? value) {
  if (value == null) return '';
  final minutes = math.max(0, DateTime.now().difference(value).inMinutes);
  if (minutes < 1) return 'just now'.tr;
  if (minutes < 60) return '{n}m ago'.trf({'n': minutes});
  final hours = minutes ~/ 60;
  if (hours < 24) return '{n}h ago'.trf({'n': hours});
  final days = hours ~/ 24;
  if (days < 30) return '{n}d ago'.trf({'n': days});
  return DateFormat.yMMMd().format(value);
}

int _progressPercent(String message) {
  final match = RegExp(r'\((\d+) of (\d+)\)').firstMatch(message);
  if (match == null) return 30;
  final total = int.parse(match.group(2)!);
  return total == 0 ? 30 : (int.parse(match.group(1)!) / total * 100).round();
}

class _TypeBadge extends StatelessWidget {
  const _TypeBadge({required this.project});

  final CardProject project;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final info = _typeInfo(project);
    final color = dark ? info.dark : info.light;
    final uses = project.templateUses;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(info.icon, size: 12, color: color),
        const SizedBox(width: 4),
        Text(info.label.tr, softWrap: false, style: twText(12, weight: FontWeight.w600, color: color)),
        if (project.isTemplate) ...[
          const SizedBox(width: 8),
          Tooltip(
            message: uses == 1
                ? '{category} template, used 1 time'.trf({'category': categoryLabel(project.templateCategory)})
                : '{category} template, used {count} times'
                    .trf({'category': categoryLabel(project.templateCategory), 'count': uses}),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
              decoration: BoxDecoration(
                color: dark ? Tw.primary900.withValues(alpha: .3) : Tw.primary50,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(LucideIcons.layoutTemplate, size: 12, color: dark ? Tw.primary300 : Tw.primary700),
                const SizedBox(width: 4),
                Text('Template'.tr,
                    style: twText(11,
                        weight: FontWeight.w600, color: dark ? Tw.primary300 : Tw.primary700, lineHeight: 16)),
              ]),
            ),
          ),
        ],
      ],
    );
  }
}

// ── Actions (useProjectCardActions.js) ──────────────────────────────────────

/// What a card's menu does on desktop. The builders are still web screens, so
/// Edit with AI and Analytics open through [AppLinks].
abstract final class ProjectCardActions {
  static Future<void> editWithAi(BuildContext context, CardProject project) async {
    if (project.slug == null) {
      showToast(context, 'This project does not have a valid slug yet.'.tr, error: true);
      return;
    }
    await AppLinks.open(context, aiEditUrl(project));
  }

  static Future<void> customEdit(BuildContext context, CardProject project) async {
    if (project.slug == null) {
      showToast(context, 'This project does not have a valid slug yet.'.tr, error: true);
      return;
    }
    await AppLinks.open(context, customEditUrl(project));
  }

  /// handleViewStatistics: `/website-statistics/<slug>`, a web page.
  static Future<void> viewStatistics(BuildContext context, CardProject project) async {
    final projectId = project.projectId;
    if (projectId == null) {
      showToast(context, 'No project id found'.tr, error: true);
      return;
    }
    await AppLinks.open(
      context,
      '/website-statistics/${project.slug}?projectId=$projectId&project_type=${project.type}'
      '&name=${Uri.encodeComponent(project.name)}',
    );
  }

  static Future<void> openLive(BuildContext context, CardProject project) async {
    final href = _liveHref(project);
    if (href.isNotEmpty) await AppLinks.openExternal(href);
  }

  /// handleDelete + confirmDelete: asks first, then deletes — by slug on the
  /// React routes, by id on /projects. Returns whether the row is gone.
  static Future<bool> delete(BuildContext context, WidgetRef ref, CardProject project) async {
    final targetId = project.projectId?.toString() ?? project.id;
    if (targetId.isEmpty || targetId == 'null') {
      showToast(context, 'This project cannot be deleted from here. Open All Projects to remove it.'.tr, error: true);
      return false;
    }
    final api = ref.read(apiClientProvider);
    String? message;
    String? failure;

    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete this project?'.tr,
      message: '"{name}" will be permanently removed. This action cannot be undone.'
          .trf({'name': project.name.isEmpty ? 'This project'.tr : project.name}),
      confirmLabel: 'Delete'.tr,
      onConfirm: () async {
        try {
          final root = reactApiRoots[project.type];
          final data = root != null
              ? await api.delete('$root/${Uri.encodeComponent(project.slug ?? '')}',
                  fallback: 'Could not delete this project.'.tr)
              : await api.delete('/projects/$targetId', fallback: 'Failed to delete project'.tr);
          message = data is Map && data['message'] is String ? data['message'] as String : null;
        } on ApiException catch (e) {
          failure = e.message;
        }
      },
    );
    if (!confirmed || !context.mounted) return false;
    if (failure != null) {
      showToast(context, failure!, error: true);
      return false;
    }
    showToast(context, message ?? 'Project deleted successfully'.tr);
    return true;
  }
}

// ── ConfirmDialog.jsx ────────────────────────────────────────────────────────

/// A rendered replacement for `window.confirm()`: stays open with a spinner
/// while [onConfirm] runs. Resolves true when confirmed and done. Left out,
/// the title and button labels are "Are you sure?", "Confirm" and "Cancel".
Future<bool> showConfirmDialog(
  BuildContext context, {
  String? title,
  String? message,
  String? confirmLabel,
  String? cancelLabel,
  bool danger = true,
  required Future<void> Function() onConfirm,
}) async {
  final result = await showWoxeloDialog<bool>(
    context,
    barrierColor: const Color(0x80000000),
    builder: (context) => ConfirmDialog(
      title: title ?? 'Are you sure?'.tr,
      message: message,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      danger: danger,
      onConfirm: onConfirm,
    ),
  );
  return result ?? false;
}

/// The web's `fixed inset-0` modal: a dimmed backdrop that closes it on click
/// unless the dialog says it is busy (see [WoxeloDialogBusy]).
Future<T?> showWoxeloDialog<T>(BuildContext context,
    {required WidgetBuilder builder, Color barrierColor = const Color(0x66111827)}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 120),
    pageBuilder: (context, _, _) => SafeArea(child: _DialogFrame(barrierColor: barrierColor, child: Builder(builder: builder))),
    transitionBuilder: (context, animation, _, child) => FadeTransition(opacity: animation, child: child),
  );
}

/// Lets a dialog body tell its frame to ignore backdrop clicks and Esc.
class WoxeloDialogBusy extends InheritedNotifier<ValueNotifier<bool>> {
  const WoxeloDialogBusy({super.key, required ValueNotifier<bool> super.notifier, required super.child});

  static ValueNotifier<bool>? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<WoxeloDialogBusy>()?.notifier;
}

class _DialogFrame extends StatefulWidget {
  const _DialogFrame({required this.barrierColor, required this.child});

  final Color barrierColor;
  final Widget child;

  @override
  State<_DialogFrame> createState() => _DialogFrameState();
}

class _DialogFrameState extends State<_DialogFrame> {
  final _busy = ValueNotifier(false);

  @override
  void dispose() {
    _busy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: _busy,
      builder: (context, busy, child) => PopScope(canPop: !busy, child: child!),
      child: WoxeloDialogBusy(
        notifier: _busy,
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                onTap: () {
                  if (!_busy.value) Navigator.of(context).maybePop();
                },
                child: ColoredBox(color: widget.barrierColor),
              ),
            ),
            Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Material(type: MaterialType.transparency, child: widget.child),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ConfirmDialog extends StatefulWidget {
  const ConfirmDialog({
    super.key,
    required this.title,
    this.message,
    this.confirmLabel,
    this.cancelLabel,
    this.danger = true,
    required this.onConfirm,
  });

  final String title;
  final String? message;

  /// Defaults to "Confirm".
  final String? confirmLabel;

  /// Defaults to "Cancel".
  final String? cancelLabel;
  final bool danger;
  final Future<void> Function() onConfirm;

  @override
  State<ConfirmDialog> createState() => _ConfirmDialogState();
}

class _ConfirmDialogState extends State<ConfirmDialog> {
  bool _busy = false;

  Future<void> _confirm() async {
    setState(() => _busy = true);
    WoxeloDialogBusy.of(context)?.value = true;
    try {
      await widget.onConfirm();
    } finally {
      if (mounted) {
        WoxeloDialogBusy.of(context)?.value = false;
        Navigator.of(context).pop(true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final danger = widget.danger;
    return Container(
      width: 448,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: dark ? Tw.gray900 : Tw.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dark ? Tw.gray800 : Tw.gray200),
        boxShadow: Tw.shadow2xl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: danger
                      ? (dark ? Tw.red900.withValues(alpha: .2) : Tw.red50)
                      : (dark ? Tw.primary900.withValues(alpha: .2) : Tw.primary50),
                ),
                child: Icon(LucideIcons.triangleAlert,
                    size: 20,
                    color: danger ? (dark ? Tw.red400 : Tw.red600) : (dark ? Tw.primary400 : Tw.primary600)),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.title,
                        style: twText(16, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
                    if (widget.message != null && widget.message!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(widget.message!, style: twText(14, color: dark ? Tw.gray400 : Tw.gray600)),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 12,
            runSpacing: 8,
            children: [
              TwButton(
                autofocus: true,
                onTap: _busy ? null : () => Navigator.of(context).pop(false),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                border: dark ? Tw.gray700 : Tw.gray200,
                hoverColor: dark ? Tw.gray800 : Tw.gray50,
                disabledOpacity: .5,
                child: Text(widget.cancelLabel ?? 'Cancel'.tr,
                    style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray300 : Tw.gray700)),
              ),
              TwButton(
                onTap: _busy ? null : _confirm,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                color: danger ? Tw.red600 : Tw.primary600,
                hoverColor: danger ? Tw.red700 : Tw.primary700,
                disabledOpacity: .6,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (_busy) ...[
                    const SpinIcon(size: 16, color: Tw.white),
                    const SizedBox(width: 8),
                  ],
                  Text(widget.confirmLabel ?? 'Confirm'.tr, style: twText(14, weight: FontWeight.w500, color: Tw.white)),
                ]),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A Tailwind-styled button: background, border, hover background, radius,
/// and `disabled:opacity-*` when [onTap] is null.
class TwButton extends StatelessWidget {
  const TwButton({
    super.key,
    required this.child,
    required this.onTap,
    this.padding = EdgeInsets.zero,
    this.color,
    this.hoverColor,
    this.border,
    this.radius = 8,
    this.shadow,
    this.disabledOpacity = .5,
    this.autofocus = false,
    this.tooltip,
    this.width,
    this.height,
    this.alignment,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? hoverColor;
  final Color? border;
  final double radius;
  final List<BoxShadow>? shadow;
  final double disabledOpacity;
  final bool autofocus;
  final String? tooltip;
  final double? width;
  final double? height;
  final AlignmentGeometry? alignment;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    Widget body = Hoverable(
      onTap: onTap,
      tooltip: tooltip,
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: width,
        height: height,
        alignment: alignment,
        padding: padding,
        decoration: BoxDecoration(
          color: enabled && hover && hoverColor != null ? hoverColor : color,
          borderRadius: BorderRadius.circular(radius),
          border: border == null ? null : Border.all(color: border!),
          boxShadow: shadow,
        ),
        child: child,
      ),
    );
    if (autofocus) {
      body = Focus(
        autofocus: true,
        onKeyEvent: (node, event) {
          if (enabled &&
              event is KeyDownEvent &&
              (event.logicalKey == LogicalKeyboardKey.enter || event.logicalKey == LogicalKeyboardKey.space)) {
            onTap!();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: body,
      );
    }
    return Opacity(opacity: enabled ? 1 : disabledOpacity, child: body);
  }
}

// ── Menu ─────────────────────────────────────────────────────────────────────

class _MenuItem extends StatelessWidget {
  const _MenuItem({required this.icon, required this.label, required this.onTap, this.iconColor, this.danger = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? iconColor;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final fg = danger ? (dark ? Tw.red400 : Tw.red600) : (dark ? Tw.gray200 : Tw.gray700);
    final hover = danger ? (dark ? Tw.red900.withValues(alpha: .2) : Tw.red50) : (dark ? Tw.gray800 : Tw.gray100);
    return TwButton(
      onTap: onTap,
      hoverColor: hover,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(children: [
        Icon(icon, size: 16, color: danger ? fg : iconColor),
        const SizedBox(width: 10),
        Expanded(child: Text(label, softWrap: false, overflow: TextOverflow.fade, style: twText(14, color: fg))),
      ]),
    );
  }
}

class _ProjectMenu extends StatelessWidget {
  const _ProjectMenu({required this.project, required this.isDeleting, required this.onDelete, this.onTemplate});

  final CardProject project;
  final bool isDeleting;
  final VoidCallback onDelete;
  final ValueChanged<CardProject>? onTemplate;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final live = _liveHref(project);
    return Popover(
      targetAnchor: Alignment.bottomRight,
      followerAnchor: Alignment.topRight,
      offset: const Offset(0, 4),
      anchor: (context, toggle, open) => Hoverable(
        onTap: isDeleting ? null : toggle,
        tooltip: 'More actions for {name}'.trf({'name': project.name}),
        builder: (hover) => Opacity(
          opacity: isDeleting ? .5 : 1,
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: hover && !isDeleting ? (dark ? Tw.gray800 : Tw.gray100) : null,
              borderRadius: BorderRadius.circular(8),
            ),
            child: isDeleting
                ? const SpinIcon(size: 16, color: Tw.gray400)
                : Icon(LucideIcons.ellipsis,
                    size: 16, color: hover ? (dark ? Tw.gray200 : Tw.gray700) : Tw.gray400),
          ),
        ),
      ),
      panel: (context, close) => PopoverCard(
        width: 176,
        padding: const EdgeInsets.all(4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _MenuItem(
              icon: LucideIcons.brain,
              iconColor: Tw.purple500,
              label: 'Edit with AI'.tr,
              onTap: () {
                close();
                ProjectCardActions.editWithAi(context, project);
              },
            ),
            if (live.isNotEmpty)
              _MenuItem(
                icon: LucideIcons.externalLink,
                iconColor: Tw.gray500,
                label: 'Open live'.tr,
                onTap: () {
                  close();
                  ProjectCardActions.openLive(context, project);
                },
              ),
            if (project.type != reactFunnelType && project.type != reactConverterType)
              _MenuItem(
                icon: LucideIcons.chartNoAxesColumn,
                iconColor: Tw.blue500,
                label: 'Analytics'.tr,
                onTap: () {
                  close();
                  ProjectCardActions.viewStatistics(context, project);
                },
              ),
            if (onTemplate != null && project.type != reactConverterType)
              _MenuItem(
                icon: LucideIcons.layoutTemplate,
                iconColor: Tw.primary600,
                label: project.isTemplate ? 'Template details'.tr : 'Save as template'.tr,
                onTap: () {
                  close();
                  onTemplate!(project);
                },
              ),
            _MenuItem(
              icon: LucideIcons.trash2,
              label: 'Delete'.tr,
              danger: true,
              onTap: () {
                close();
                onDelete();
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Owns a card's "mid-delete" spinner and runs [ProjectCardActions.delete].
mixin _DeletingState<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  bool deleting = false;

  Future<void> runDelete(CardProject project, ValueChanged<CardProject>? onDeleted) async {
    setState(() => deleting = true);
    final gone = await ProjectCardActions.delete(context, ref, project);
    if (!mounted) return;
    setState(() => deleting = false);
    if (gone) onDeleted?.call(project);
  }
}

// ── Artwork ──────────────────────────────────────────────────────────────────

/// A phone screen drawn small, holding the no-preview content.
class _MiniPhone extends StatelessWidget {
  const _MiniPhone({required this.width, required this.height, required this.radius, required this.icon});

  final double width;
  final double height;
  final double radius;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: Tw.white,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: Tw.gray700, width: 2),
          boxShadow: Tw.shadowLg,
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 20, color: Tw.gray300),
      );
}

class _CardArtwork extends StatelessWidget {
  const _CardArtwork({required this.project, required this.status});

  final CardProject project;
  final CardStatus status;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final info = _typeInfo(project);

    if (status == CardStatus.building) {
      final pct = _progressPercent(project.buildProgress);
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dark ? const [Tw.gray800, Tw.gray700] : const [Tw.primary50, Tw.teal100],
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(LucideIcons.sparkles, size: 24, color: dark ? Tw.primary400 : Tw.primary600),
            const SizedBox(height: 8),
            Text(info.building.tr,
                textAlign: TextAlign.center,
                style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
            const SizedBox(height: 2),
            Text(project.buildProgress.isEmpty ? 'Getting started…'.tr : project.buildProgress,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: twText(12, color: dark ? Tw.gray300 : Tw.gray600)),
            const SizedBox(height: 12),
            Container(
              width: 128,
              height: 4,
              decoration: BoxDecoration(
                color: dark ? Tw.gray600 : Tw.white.withValues(alpha: .7),
                borderRadius: BorderRadius.circular(999),
              ),
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: pct.clamp(0, 100) / 100,
                child: Container(
                  decoration:
                      BoxDecoration(color: Tw.primary600, borderRadius: BorderRadius.circular(999)),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (status == CardStatus.failed && project.thumbnailUrl.isEmpty) {
      return Container(
        color: dark ? Tw.red900.withValues(alpha: .1) : Tw.red50,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(LucideIcons.triangleAlert, size: 24, color: Tw.red500),
            const SizedBox(height: 8),
            Text('The build failed'.tr,
                style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
            Text('Open it to see why and try again.'.tr,
                textAlign: TextAlign.center, style: twText(12, color: dark ? Tw.gray300 : Tw.gray600)),
          ],
        ),
      );
    }

    if (project.thumbnailUrl.isEmpty && project.appIcon.isNotEmpty) {
      final c = project.appColor;
      return Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: c != null
                ? [c.withValues(alpha: 0x22 / 255), c.withValues(alpha: 0x55 / 255)]
                : (dark ? const [Tw.gray800, Tw.gray700] : const [Tw.emerald50, Tw.primary100]),
          ),
        ),
        child: LayoutBuilder(
          builder: (context, box) => Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 64,
                height: 64,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Tw.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: Tw.shadowMd,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: CachedNetworkImage(
                    imageUrl: project.appIcon,
                    fit: BoxFit.contain,
                    errorWidget: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: box.maxWidth * .8),
                child: Text(project.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: twText(12, weight: FontWeight.w600, color: dark ? Tw.gray200 : Tw.gray700)),
              ),
            ],
          ),
        ),
      );
    }

    if (project.thumbnailUrl.isNotEmpty && _isApp(project)) {
      return Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dark ? const [Tw.gray800, Tw.gray700] : const [Tw.violet100, Tw.primary100],
          ),
        ),
        alignment: Alignment.center,
        child: _MiniPhone(width: 88, height: 176, radius: 12, icon: info.icon),
      );
    }

    // No preview — or one the desktop cannot draw yet. "Nothing built yet"
    // is only said when that is true.
    return Container(
      color: dark ? Tw.gray800 : Tw.gray100,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(_typeIconLight(project), size: 32, color: Tw.gray400),
          if (project.thumbnailUrl.isEmpty) ...[
            const SizedBox(height: 8),
            Text('Nothing built yet'.tr, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
          ],
        ],
      ),
    );
  }

  /// TYPE_INFO's icon at `strokeWidth={1.5}`.
  static IconData _typeIconLight(CardProject p) => switch (p.type) {
        reactAppType => LucideIcons300.smartphone,
        reactFunnelType => LucideIcons300.funnel,
        reactConverterType => LucideIcons300.monitorSmartphone,
        _ => LucideIcons300.globe,
      };
}

/// The fake browser bar on top of a card: three dots and a caption.
class BrowserBar extends StatelessWidget {
  const BrowserBar({super.key, required this.caption});

  final String caption;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final dot = Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(color: dark ? Tw.gray600 : Tw.gray300, shape: BoxShape.circle),
    );
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: dark ? Tw.gray800.withValues(alpha: .6) : Tw.gray50,
        border: Border(bottom: BorderSide(color: dark ? Tw.darkBorder : Tw.gray200)),
      ),
      child: Row(children: [
        dot,
        const SizedBox(width: 4),
        dot,
        const SizedBox(width: 4),
        dot,
        const SizedBox(width: 8),
        Expanded(
          child: Text(caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: twText(11, color: dark ? Tw.gray400 : Tw.gray500, lineHeight: 16)),
        ),
      ]),
    );
  }
}

/// Text that underlines on hover and opens something on click.
class HoverLink extends StatelessWidget {
  const HoverLink({super.key, required this.text, required this.style, required this.onTap, this.tooltip});

  final String text;
  final TextStyle style;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) => Hoverable(
        onTap: onTap,
        tooltip: tooltip,
        builder: (hover) => Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style.copyWith(
              decoration: hover ? TextDecoration.underline : TextDecoration.none, decorationColor: style.color),
        ),
      );
}

// ── ReactProjectCard ────────────────────────────────────────────────────────

/// The React Projects grid card. Self-contained: its ⋯ menu, Edit with AI,
/// Analytics and Delete (with the confirm dialog) all work without a parent.
class ReactProjectCard extends ConsumerStatefulWidget {
  const ReactProjectCard({super.key, required this.project, this.onDeleted, this.onTemplate});

  final CardProject project;

  /// After a confirmed, successful delete — reload the list here.
  final ValueChanged<CardProject>? onDeleted;

  /// Shows "Save as template" / "Template details" in the menu.
  final ValueChanged<CardProject>? onTemplate;

  @override
  ConsumerState<ReactProjectCard> createState() => _ReactProjectCardState();
}

class _ReactProjectCardState extends ConsumerState<ReactProjectCard> with _DeletingState {
  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final project = widget.project;
    final status = cardStatusOf(project);
    final live = _liveHref(project);

    return Hoverable(
      builder: (hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: dark ? Tw.darkCard : Tw.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: dark ? Tw.darkBorder : Tw.gray200),
          boxShadow: hover ? Tw.shadowMd : const [],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BrowserBar(
              caption: project.address.isNotEmpty
                  ? project.address
                  : (_isApp(project) ? _typeInfo(project).label.tr : project.name),
            ),
            AspectRatio(
              aspectRatio: 16 / 10,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _CardArtwork(project: project, status: status),
                  Positioned(left: 10, top: 10, child: StatusBadge(status: status, onArtwork: true)),
                  Positioned.fill(
                    child: Hoverable(
                      onTap: () => ProjectCardActions.editWithAi(context, project),
                      builder: (_) => AnimatedOpacity(
                        opacity: hover || kTouchUi ? 1 : 0,
                        duration: const Duration(milliseconds: 150),
                        child: Container(
                          color: Tw.black.withValues(alpha: .3),
                          alignment: Alignment.center,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: Tw.primary600,
                              borderRadius: BorderRadius.circular(8),
                              boxShadow: Tw.shadow,
                            ),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              const Icon(LucideIcons.brain, size: 16, color: Tw.white),
                              const SizedBox(width: 8),
                              Text('Edit with AI'.tr, style: twText(12, weight: FontWeight.w600, color: Tw.white)),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: HoverLink(
                            text: project.name,
                            tooltip: project.name,
                            style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900),
                            onTap: () => ProjectCardActions.editWithAi(context, project),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _ProjectMenu(
                        project: project,
                        isDeleting: deleting,
                        onTemplate: widget.onTemplate,
                        onDelete: () => runDelete(project, widget.onDeleted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  _TypeBadge(project: project),
                  const SizedBox(height: 8),
                  if (live.isNotEmpty)
                    HoverLink(
                      text: project.address.isNotEmpty ? project.address : live,
                      tooltip: live,
                      style: twText(12, weight: FontWeight.w500, color: dark ? Tw.primary400 : Tw.primary600),
                      onTap: () => ProjectCardActions.openLive(context, project),
                    )
                  else
                    Text(
                      project.address.isNotEmpty
                          ? '{address} · not published'.trf({'address': project.address})
                          : 'Not published'.tr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: twText(12, color: dark ? Tw.gray400 : Tw.gray500),
                    ),
                  const SizedBox(height: 12),
                  Text('Updated {time}'.trf({'time': timeAgo(project.updatedAt)}), style: twText(12, color: Tw.gray400)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── ReactProjectsTable ──────────────────────────────────────────────────────

class _RowThumbnail extends StatelessWidget {
  const _RowThumbnail({required this.project});

  final CardProject project;

  @override
  Widget build(BuildContext context) {
    final name = project.name;
    return Container(
      width: 70,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: _typeInfo(project).tile, borderRadius: BorderRadius.circular(8)),
      child: Text(name.length < 2 ? name : name.substring(0, 2),
          style: twText(14, weight: FontWeight.w700, color: Tw.white)),
    );
  }
}

/// The React Projects list view. Every row has an Edit button and the same
/// ⋯ menu as the card.
class ReactProjectsTable extends StatelessWidget {
  const ReactProjectsTable({super.key, required this.projects, this.onDeleted, this.onTemplate});

  final List<CardProject> projects;
  final ValueChanged<CardProject>? onDeleted;
  final ValueChanged<CardProject>? onTemplate;

  static const _flex = [32, 22, 16, 12];

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final border = dark ? Tw.darkBorder : Tw.gray200;
    final head = twText(12, weight: FontWeight.w500, color: dark ? Tw.gray400 : Tw.gray500);
    Widget cell(int flex, Widget child, {EdgeInsets padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 12)}) =>
        Expanded(flex: flex, child: Padding(padding: padding, child: child));

    return Container(
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: border))),
            child: Row(children: [
              cell(_flex[0], Text('Project'.tr, style: head),
                  padding: const EdgeInsets.fromLTRB(102, 12, 16, 12)),
              cell(_flex[1], Text('Address'.tr, style: head)),
              cell(_flex[2], Text('Status'.tr, style: head)),
              cell(_flex[3], Text('Updated'.tr, style: head)),
              const SizedBox(width: 148),
            ]),
          ),
          for (var i = 0; i < projects.length; i++)
            DecoratedBox(
              key: ValueKey('${projects[i].type}:${projects[i].slug}'),
              decoration: BoxDecoration(
                border: i == projects.length - 1 ? null : Border(bottom: BorderSide(color: border)),
              ),
              child: _TableRow(project: projects[i], flex: _flex, onDeleted: onDeleted, onTemplate: onTemplate),
            ),
        ],
      ),
    );
  }
}

class _TableRow extends ConsumerStatefulWidget {
  const _TableRow({required this.project, required this.flex, this.onDeleted, this.onTemplate});

  final CardProject project;
  final List<int> flex;
  final ValueChanged<CardProject>? onDeleted;
  final ValueChanged<CardProject>? onTemplate;

  @override
  ConsumerState<_TableRow> createState() => _TableRowState();
}

class _TableRowState extends ConsumerState<_TableRow> with _DeletingState {
  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final project = widget.project;
    final status = cardStatusOf(project);
    final live = _liveHref(project);
    const pad = EdgeInsets.symmetric(horizontal: 16, vertical: 12);

    return Row(children: [
      Expanded(
        flex: widget.flex[0],
        child: Padding(
          padding: pad,
          child: Row(children: [
            _RowThumbnail(project: project),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(project.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
                Row(children: [
                  _TypeBadge(project: project),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text('Created {time}'.trf({'time': timeAgo(project.createdAt)}),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: twText(12, color: Tw.gray400)),
                  ),
                ]),
              ]),
            ),
          ]),
        ),
      ),
      Expanded(
        flex: widget.flex[1],
        child: Padding(
          padding: pad,
          child: Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 240 - 32),
              child: live.isNotEmpty
                  ? HoverLink(
                      text: project.address.isNotEmpty ? project.address : live,
                      style: twText(14, weight: FontWeight.w500, color: dark ? Tw.primary400 : Tw.primary600),
                      onTap: () => ProjectCardActions.openLive(context, project),
                    )
                  : Text(project.address.isNotEmpty ? project.address : _typeInfo(project).label.tr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
            ),
          ),
        ),
      ),
      Expanded(
        flex: widget.flex[2],
        child: Padding(
            padding: pad, child: Align(alignment: Alignment.centerLeft, child: StatusBadge(status: status))),
      ),
      Expanded(
        flex: widget.flex[3],
        child: Padding(
          padding: pad,
          child: Text(timeAgo(project.updatedAt),
              softWrap: false, style: twText(14, color: dark ? Tw.gray400 : Tw.gray500)),
        ),
      ),
      SizedBox(
        width: 148,
        child: Padding(
          padding: pad,
          child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            TwButton(
              onTap: () => ProjectCardActions.editWithAi(context, project),
              color: Tw.primary600,
              hoverColor: Tw.primary700,
              shadow: Tw.shadowSm,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text('Edit'.tr, style: twText(12, weight: FontWeight.w600, color: Tw.white)),
            ),
            const SizedBox(width: 8),
            _ProjectMenu(
              project: project,
              isDeleting: deleting,
              onTemplate: widget.onTemplate,
              onDelete: () => runDelete(project, widget.onDeleted),
            ),
          ]),
        ),
      ),
    ]);
  }
}

// ── New project menu and tile ───────────────────────────────────────────────

@immutable
class NewProjectOption {
  const NewProjectOption(
      {required this.mode, required this.type, required this.label, required this.detail, required this.icon, required this.tone});

  /// Builder mode id (builder_modes.dart): react | reactMobile | funnel | reactConverter.
  final String mode;
  final String type;
  final String label;
  final String detail;
  final IconData icon;
  final Color tone;
}

const newProjectOptions = [
  NewProjectOption(
      mode: 'react', type: reactSiteType, label: /*tr*/ 'Website', detail: /*tr*/ 'Pages for any business', icon: LucideIcons.globe, tone: Tw.primary600),
  NewProjectOption(
      mode: 'reactMobile', type: reactAppType, label: /*tr*/ 'Mobile app', detail: /*tr*/ 'Android & iOS app', icon: LucideIcons.smartphone, tone: Tw.violet600),
  NewProjectOption(
      mode: 'funnel',
      type: reactFunnelType,
      label: /*tr*/ 'Sales funnel',
      detail: /*tr*/ 'Checkout, upsells, A/B tests',
      icon: LucideIcons.funnel,
      tone: Tw.orange600),
  NewProjectOption(
      mode: 'reactConverter',
      type: reactConverterType,
      label: /*tr*/ 'App converter',
      detail: /*tr*/ 'Your website as an Android & iOS app',
      icon: LucideIcons.monitorSmartphone,
      tone: Tw.emerald600),
];

class _NewProjectOptionTile extends StatelessWidget {
  const _NewProjectOptionTile({required this.option, required this.onStart, this.compact = false});

  final NewProjectOption option;
  final ValueChanged<String> onStart;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return TwButton(
      onTap: () => onStart(option.mode),
      color: compact ? null : (dark ? Tw.darkCard : Tw.white),
      hoverColor: dark ? Tw.gray800 : Tw.gray100,
      border: compact ? null : (dark ? Tw.darkBorder : Tw.gray200),
      shadow: compact ? null : Tw.shadowSm,
      padding: compact ? const EdgeInsets.all(8) : const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(color: option.tone, borderRadius: BorderRadius.circular(8)),
          child: Icon(option.icon, size: 16, color: Tw.white),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(option.label.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
            Text(option.detail.tr, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
          ]),
        ),
      ]),
    );
  }
}

enum NewProjectMenuVariant { primary, light }

/// The "New project" dropdown. [onBrowseTemplates] adds "Start from a
/// template" and the "Build a … template" entries; [variant] `light` sits on
/// the blue hero.
class NewProjectMenu extends StatelessWidget {
  const NewProjectMenu({
    super.key,
    required this.label,
    required this.onStart,
    this.onBrowseTemplates,
    this.variant = NewProjectMenuVariant.primary,
    this.icon = LucideIcons.plus,
  });

  final String label;

  /// Called with a builder mode id.
  final ValueChanged<String> onStart;
  final VoidCallback? onBrowseTemplates;
  final NewProjectMenuVariant variant;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final primary = variant == NewProjectMenuVariant.primary;
    final fg = primary ? Tw.white : Tw.primary600;
    final itemStyle = twText(14, color: dark ? Tw.gray200 : Tw.gray700);

    Widget templateItem({required IconData icon, required Color iconColor, required String text, required bool bold, required VoidCallback onTap}) =>
        TwButton(
          onTap: onTap,
          hoverColor: dark ? Tw.gray800 : Tw.gray100,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(children: [
            Icon(icon, size: 16, color: iconColor),
            const SizedBox(width: 12),
            Expanded(child: Text(text, style: bold ? itemStyle.copyWith(fontWeight: FontWeight.w600) : itemStyle)),
          ]),
        );

    return Popover(
      targetAnchor: Alignment.bottomRight,
      followerAnchor: Alignment.topRight,
      anchor: (context, toggle, open) => TwButton(
        onTap: toggle,
        height: 36,
        color: primary ? Tw.primary600 : Tw.white,
        hoverColor: primary ? Tw.primary700 : Tw.primary50,
        shadow: Tw.shadowSm,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: fg),
          const SizedBox(width: 8),
          Flexible(child: Text(label, overflow: TextOverflow.ellipsis, style: twText(14, weight: FontWeight.w600, color: fg))),
          const SizedBox(width: 8),
          AnimatedRotation(
            turns: open ? .5 : 0,
            duration: const Duration(milliseconds: 150),
            child: Icon(LucideIcons.chevronDown, size: 16, color: fg),
          ),
        ]),
      ),
      panel: (context, close) => PopoverCard(
        width: 256,
        padding: const EdgeInsets.all(6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final option in newProjectOptions)
              _NewProjectOptionTile(
                option: option,
                compact: true,
                onStart: (mode) {
                  close();
                  onStart(mode);
                },
              ),
            if (onBrowseTemplates != null)
              Container(
                margin: const EdgeInsets.only(top: 6),
                padding: const EdgeInsets.only(top: 6),
                decoration:
                    BoxDecoration(border: Border(top: BorderSide(color: dark ? Tw.darkBorder : Tw.gray200))),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  templateItem(
                    icon: LucideIcons.layoutTemplate,
                    iconColor: dark ? Tw.primary400 : Tw.primary600,
                    text: 'Start from a template'.tr,
                    bold: true,
                    onTap: () {
                      close();
                      onBrowseTemplates!();
                    },
                  ),
                  for (final option in newProjectOptions.where((o) => o.type != reactConverterType))
                    templateItem(
                      icon: option.icon,
                      iconColor: Tw.gray400,
                      text: switch (option.type) {
                        reactAppType => 'Build a mobile app template'.tr,
                        reactFunnelType => 'Build a sales funnel template'.tr,
                        _ => 'Build a website template'.tr,
                      },
                      bold: false,
                      onTap: () {
                        close();
                        showNewTemplateDialog(context, option.type);
                      },
                    ),
                ]),
              ),
          ],
        ),
      ),
    );
  }
}

/// The dashed "Start something new" tile at the head of the grid.
class StartNewTile extends StatelessWidget {
  const StartNewTile({
    super.key,
    this.options = newProjectOptions,
    required this.onStart,
    this.onRefresh,
    this.refreshing = false,
  });

  final List<NewProjectOption> options;
  final ValueChanged<String> onStart;
  final VoidCallback? onRefresh;
  final bool refreshing;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return CustomPaint(
      painter: DashedBorderPainter(color: dark ? Tw.gray700 : Tw.gray300, radius: 12, strokeWidth: 2),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 340),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                    color: Tw.primary600, borderRadius: BorderRadius.circular(12), boxShadow: Tw.shadowMd),
                child: const Icon(LucideIcons.plus, size: 20, color: Tw.white),
              ),
              const SizedBox(height: 12),
              Text('Start something new'.tr,
                  style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
              Text('What are we building today?'.tr, style: twText(12, color: dark ? Tw.gray400 : Tw.gray500)),
              const SizedBox(height: 16),
              for (var i = 0; i < options.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                _NewProjectOptionTile(option: options[i], onStart: onStart),
              ],
              if (onRefresh != null) ...[
                const SizedBox(height: 8),
                TwButton(
                  onTap: refreshing ? null : onRefresh,
                  color: dark ? Tw.gray800 : Tw.white,
                  hoverColor: dark ? Tw.gray700 : Tw.gray50,
                  border: dark ? Tw.gray700 : Tw.gray200,
                  disabledOpacity: .6,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(children: [
                    refreshing
                        ? const SpinIcon(icon: LucideIcons.refreshCw, size: 16, color: Tw.gray400)
                        : const Icon(LucideIcons.refreshCw, size: 16, color: Tw.gray400),
                    const SizedBox(width: 12),
                    Text('Refresh'.tr,
                        style: twText(14, weight: FontWeight.w500, color: dark ? Tw.gray200 : Tw.gray700)),
                  ]),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// `border-dashed` on a rounded box.
class DashedBorderPainter extends CustomPainter {
  const DashedBorderPainter({required this.color, this.radius = 12, this.strokeWidth = 2, this.dash = 6, this.gap = 4});

  final Color color;
  final double radius;
  final double strokeWidth;
  final double dash;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final inset = strokeWidth / 2;
    final rrect = RRect.fromRectAndRadius(
        Rect.fromLTWH(inset, inset, size.width - strokeWidth, size.height - strokeWidth), Radius.circular(radius));
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;
    for (final metric in (Path()..addRRect(rrect)).computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, math.min(d + dash, metric.length)), paint);
        d += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(DashedBorderPainter old) => old.color != color || old.radius != radius;
}

// ── reactTemplates.js ────────────────────────────────────────────────────────

@immutable
class TemplateProduct {
  const TemplateProduct({
    required this.type,
    required this.label,
    required this.noun,
    required this.icon,
    required this.apiRoot,
    required this.recordKey,
    required this.builderPath,
    required this.categories,
  });

  final String type;
  final String label;
  final String noun;
  final IconData icon;
  final String apiRoot;

  /// What the backend calls one record: `site`, or `funnel` for funnels.
  final String recordKey;
  final String builderPath;
  final List<String> categories;
}

const templateProducts = [
  TemplateProduct(
    type: reactSiteType,
    label: /*tr*/ 'Websites',
    noun: /*tr*/ 'website',
    icon: LucideIcons.globe,
    apiRoot: '/react-sites',
    recordKey: 'site',
    builderPath: '/react-site-builder',
    categories: ['business', 'restaurant', 'beauty', 'real-estate', 'health', 'fitness', 'education', 'store', 'agency', 'portfolio', 'events', 'church', 'nonprofit', 'other'],
  ),
  TemplateProduct(
    type: reactAppType,
    label: /*tr*/ 'Mobile apps',
    noun: /*tr*/ 'mobile app',
    icon: LucideIcons.smartphone,
    apiRoot: '/react-apps',
    recordKey: 'site',
    builderPath: '/react-app-builder',
    categories: ['store', 'food', 'booking', 'education', 'fitness', 'church', 'events', 'news', 'real-estate', 'community', 'business', 'other'],
  ),
  TemplateProduct(
    type: reactFunnelType,
    label: /*tr*/ 'Sales funnels',
    noun: /*tr*/ 'sales funnel',
    icon: LucideIcons.funnel,
    apiRoot: '/react-funnels',
    recordKey: 'funnel',
    builderPath: '/react-funnel-builder',
    categories: ['lead-magnet', 'webinar', 'tripwire', 'product-launch', 'course', 'free-shipping', 'book-a-call', 'membership', 'other'],
  ),
];

TemplateProduct templateProduct(String? type) =>
    templateProducts.firstWhere((p) => p.type == type, orElse: () => templateProducts.first);

/// Every category [templateProducts] offers, so each label is translated.
const _categoryLabelOverrides = {
  'real-estate': /*tr*/ 'Real estate',
  'book-a-call': /*tr*/ 'Book a call',
  'lead-magnet': /*tr*/ 'Lead magnet',
  'nonprofit': /*tr*/ 'Non-profit',
  'business': /*tr*/ 'Business',
  'restaurant': /*tr*/ 'Restaurant',
  'beauty': /*tr*/ 'Beauty',
  'health': /*tr*/ 'Health',
  'fitness': /*tr*/ 'Fitness',
  'education': /*tr*/ 'Education',
  'store': /*tr*/ 'Store',
  'agency': /*tr*/ 'Agency',
  'portfolio': /*tr*/ 'Portfolio',
  'events': /*tr*/ 'Events',
  'church': /*tr*/ 'Church',
  'other': /*tr*/ 'Other',
  'food': /*tr*/ 'Food',
  'booking': /*tr*/ 'Booking',
  'news': /*tr*/ 'News',
  'community': /*tr*/ 'Community',
  'webinar': /*tr*/ 'Webinar',
  'tripwire': /*tr*/ 'Tripwire',
  'product-launch': /*tr*/ 'Product launch',
  'course': /*tr*/ 'Course',
  'free-shipping': /*tr*/ 'Free shipping',
  'membership': /*tr*/ 'Membership',
};

/// "product-launch" → "Product launch"; an id the app doesn't know is
/// titled as-is, untranslated.
String categoryLabel(String? id) {
  if (id == null || id.isEmpty) return 'Other'.tr;
  final known = _categoryLabelOverrides[id];
  if (known != null) return known.tr;
  final words = id.replaceAll('-', ' ');
  return words[0].toUpperCase() + words.substring(1);
}

/// The backend refuses these too; checked first so the person hears it sooner.
String templateNameProblem(String name) {
  final value = name.trim();
  if (value.isEmpty) return 'Enter a name.'.tr;
  if (RegExp(r'^\d').hasMatch(value)) return "The name can't start with a number.".tr;
  return '';
}

/// reactSitePromptFrom: earlier messages travel inside the prompt.
String reactSitePromptFrom(List<({String role, String text})> conversation, String input) {
  if (conversation.isEmpty) return input;
  final earlier = conversation.map((e) => '${e.role == 'user' ? 'Me' : 'You'}: ${e.text}').join('\n');
  return 'Our conversation so far:\n$earlier\n\nMy new message: $input';
}

/// A Tailwind form input: rounded-lg border, px-3 py-2 text-sm.
InputDecoration twInputDecoration(BuildContext context, {String? hint, Color? focus}) {
  final dark = context.isDark;
  OutlineInputBorder b(Color c, [double w = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: c, width: w));
  final focusColor = focus ?? (dark ? Tw.white : Tw.gray900);
  return InputDecoration(
    hintText: hint,
    isDense: true,
    filled: true,
    fillColor: dark ? Tw.gray800 : Tw.white,
    hintStyle: twText(14, color: Tw.gray400),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    counterText: '',
    border: b(dark ? Tw.gray600 : Tw.gray300),
    enabledBorder: b(dark ? Tw.gray600 : Tw.gray300),
    disabledBorder: b(dark ? Tw.gray600 : Tw.gray300),
    focusedBorder: b(focusColor, 2),
  );
}

// ── NewTemplateModal.jsx ─────────────────────────────────────────────────────

const _starters = {
  'default': [
    ('real-estate', 'A trust-focused site for a Charleston real estate agency, built around property search, featured listings and agent profiles'),
    ('restaurant', 'A warm website for a family-run Italian restaurant in Austin with the menu, reservations and catering'),
    ('fitness', 'A bold site for a boutique HIIT studio in Denver with class schedule, memberships and a free first class offer'),
    ('agency', 'A sharp site for a digital marketing agency in Chicago with services, case studies and a book-a-call section'),
  ],
  reactAppType: [
    ('food', 'A loyalty and ordering app for a neighborhood bakery in Portland with points, daily specials and pickup orders'),
    ('booking', 'A booking app for a barbershop in Atlanta with services, barbers, time slots and reminders'),
    ('fitness', 'A workout app for a personal trainer in Miami with programs, progress tracking and live class bookings'),
    ('church', 'A church app with sermons, events, giving and prayer requests for a congregation in Dallas'),
  ],
  reactFunnelType: [
    ('lead-magnet', 'A lead magnet funnel giving away a free 7-day meal prep guide, then offering a \$27 recipe bundle'),
    ('webinar', 'A webinar funnel for a free real estate investing masterclass with registration, reminder and replay pages'),
    ('course', 'A course funnel selling a \$197 Facebook ads course for local businesses with sales page, checkout and upsell'),
    ('book-a-call', 'A book-a-call funnel for a business coach with an application form and calendar booking'),
  ],
};

/// "Build a … template": fills in what the gallery needs plus the prompt,
/// creates the template (POST / with `as_template`), then opens its builder.
Future<void> showNewTemplateDialog(BuildContext context, String type) =>
    showWoxeloDialog<void>(context, barrierColor: const Color(0x80111827), builder: (_) => NewTemplateDialog(type: type));

class NewTemplateDialog extends ConsumerStatefulWidget {
  const NewTemplateDialog({super.key, required this.type});

  final String type;

  @override
  ConsumerState<NewTemplateDialog> createState() => _NewTemplateDialogState();
}

class _NewTemplateDialogState extends ConsumerState<NewTemplateDialog> {
  static const _promptMax = 4000;

  late final TemplateProduct _product = templateProduct(widget.type);
  late String _category = _product.categories.first;
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _prompt = TextEditingController();
  final List<({String role, String text})> _conversation = [];
  String _error = '';
  bool _busy = false;

  bool get _isFunnel => widget.type == reactFunnelType;

  /// One whole sentence per product, so each translates on its own.
  String _byProduct(String website, String app, String funnel) => switch (_product.type) {
        reactAppType => app,
        reactFunnelType => funnel,
        _ => website,
      };

  String get _lastReply =>
      _conversation.reversed.where((e) => e.role == 'ai').map((e) => e.text).firstOrNull ?? '';

  @override
  void initState() {
    super.initState();
    _prompt.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _prompt.dispose();
    super.dispose();
  }

  void _setBusy(bool value) {
    setState(() => _busy = value);
    WoxeloDialogBusy.of(context)?.value = value;
  }

  Future<void> _submit() async {
    final nameProblem = templateNameProblem(_name.text);
    if (nameProblem.isNotEmpty) {
      setState(() => _error = nameProblem);
      return;
    }
    final input = _prompt.text.trim();
    if (input.isEmpty) {
      setState(() => _error = _lastReply.isNotEmpty
          ? 'Answer the question above, then send.'.tr
          : _byProduct('Describe the website to build.'.tr, 'Describe the mobile app to build.'.tr,
              'Describe the sales funnel to build.'.tr));
      return;
    }

    _setBusy(true);
    setState(() => _error = '');
    try {
      final description = _description.text.trim();
      final data = await ref.read(apiClientProvider).post(
            _product.apiRoot,
            body: {
              'name': _name.text.trim(),
              if (description.isNotEmpty) 'description': description,
              'prompt': reactSitePromptFrom(_conversation, input),
              'as_template': true,
              'template_category': _category,
            },
            fallback: 'Could not start the template.'.tr,
          );
      final record = data is Map ? data[_product.recordKey] : null;
      final slug = record is Map ? record['slug'] : null;
      if (slug != null && '$slug'.isNotEmpty) {
        if (!mounted) return;
        WoxeloDialogBusy.of(context)?.value = false;
        Navigator.of(context).pop();
        await AppLinks.open(context, '${_product.builderPath}/$slug');
        return;
      }
      final reply = data is Map ? data['reply'] : null;
      if (reply is String && reply.isNotEmpty) {
        setState(() {
          _conversation
            ..add((role: 'user', text: input))
            ..add((role: 'ai', text: reply));
          _prompt.clear();
        });
        _setBusy(false);
        return;
      }
      throw ApiException('The backend answered: {data}'.trf({'data': data}));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
      _setBusy(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final label = twText(12, weight: FontWeight.w600, color: dark ? Tw.gray100 : Tw.gray900);
    final inputStyle = twText(14, color: dark ? Tw.white : Tw.gray900);
    final focus = Tw.primary600;
    final starters = _starters[widget.type] ?? _starters['default']!;
    final border = dark ? Tw.darkBorder : Tw.gray200;
    final height = MediaQuery.sizeOf(context).height * .92;

    final form = Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: dark ? Tw.red900.withValues(alpha: .3) : Tw.red50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: dark ? Tw.red800 : Tw.red200),
              ),
              child: Text(_error, style: twText(14, color: dark ? Tw.red300 : Tw.red700)),
            ),
            const SizedBox(height: 16),
          ],
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Template name'.tr, style: label),
                const SizedBox(height: 6),
                TextField(
                  controller: _name,
                  enabled: !_busy,
                  autofocus: true,
                  maxLength: 80,
                  style: inputStyle,
                  decoration: twInputDecoration(context, hint: 'e.g. Harbor Realty'.tr, focus: focus),
                ),
              ]),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Category'.tr, style: label),
                const SizedBox(height: 6),
                TwSelect(
                  value: _category,
                  options: _product.categories,
                  labelOf: categoryLabel,
                  enabled: !_busy,
                  onChanged: (v) => setState(() => _category = v),
                ),
              ]),
            ),
          ]),
          const SizedBox(height: 16),
          Text('Gallery description'.tr, style: label),
          const SizedBox(height: 6),
          TextField(
            controller: _description,
            enabled: !_busy,
            maxLength: 2000,
            style: inputStyle,
            decoration: twInputDecoration(context,
                hint: 'What customers see under the template, e.g. Listings, agent profiles and a home search'.tr,
                focus: focus),
          ),
          if (_lastReply.isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: dark ? Tw.amber900.withValues(alpha: .2) : Tw.amber50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: dark ? Tw.amber800 : Tw.amber200),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(LucideIcons.messageCircleQuestionMark, size: 16, color: dark ? Tw.amber200 : Tw.amber900),
                  const SizedBox(width: 8),
                  Text('The AI needs a bit more before it builds'.tr,
                      style: twText(14, weight: FontWeight.w600, color: dark ? Tw.amber200 : Tw.amber900)),
                ]),
                const SizedBox(height: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 160),
                  child: SingleChildScrollView(
                    child: Text(_lastReply,
                        style: twText(14, color: dark ? Tw.gray200 : Tw.gray800, lineHeight: 14 * 1.625)),
                  ),
                ),
              ]),
            ),
          ],
          const SizedBox(height: 16),
          Text(_lastReply.isNotEmpty ? 'Your answer'.tr : 'Prompt'.tr, style: label),
          const SizedBox(height: 6),
          TextField(
            controller: _prompt,
            enabled: !_busy,
            minLines: 6,
            maxLines: 12,
            maxLength: _promptMax,
            style: inputStyle.copyWith(height: 1.625),
            decoration: twInputDecoration(context,
                hint: _byProduct(
                  "Describe the website: who it's for, the pages, the look and the content.".tr,
                  "Describe the mobile app: who it's for, the pages, the look and the content.".tr,
                  "Describe the sales funnel: who it's for, the steps, the look and the content.".tr,
                ),
                focus: focus),
          ),
          const SizedBox(height: 4),
          Text('${_prompt.text.length}/$_promptMax', textAlign: TextAlign.right, style: twText(12, color: Tw.gray400)),
          if (_lastReply.isEmpty) ...[
            const SizedBox(height: 16),
            Text('Start from an idea'.tr, style: label),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (cat, text) in starters)
                Tooltip(
                  message: text,
                  child: Hoverable(
                    onTap: _busy
                        ? null
                        : () => setState(() {
                              _prompt.text = text;
                              if (_product.categories.contains(cat)) _category = cat;
                            }),
                    builder: (hover) => CustomPaint(
                      painter: DashedBorderPainter(
                          color: hover ? Tw.primary600 : (dark ? Tw.gray600 : Tw.gray300),
                          radius: 999,
                          strokeWidth: 1,
                          dash: 3,
                          gap: 3),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: hover ? (dark ? Tw.primary900.withValues(alpha: .3) : Tw.primary50) : null,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(text.length > 70 ? '${text.substring(0, 68)}…' : text,
                            style: twText(12,
                                color: hover && !dark ? Tw.primary700 : (dark ? Tw.gray300 : Tw.gray700))),
                      ),
                    ),
                  ),
                ),
            ]),
          ],
        ],
      ),
    );

    final tips = [
      (
        'One clear business.'.tr,
        _byProduct(
          '"A barbershop in Atlanta" builds a sharper website than "a business".'.tr,
          '"A barbershop in Atlanta" builds a sharper mobile app than "a business".'.tr,
          '"A barbershop in Atlanta" builds a sharper sales funnel than "a business".'.tr,
        ),
      ),
      (
        _isFunnel ? 'Name the steps.'.tr : 'Name the pages.'.tr,
        _isFunnel ? 'Opt-in, sales page, checkout, upsell, thank you.'.tr : 'Home, services, pricing, about, contact.'.tr,
      ),
      ('Keep it brandable.'.tr, 'Customers swap the name, colors, photos and text, so avoid details only one business has.'.tr),
      ('Check the preview,'.tr, 'then refine it in chat before customers start using it.'.tr),
    ];
    final aside = Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: dark ? Tw.gray900.withValues(alpha: .4) : Tw.gray50,
        border: Border(left: BorderSide(color: border)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('What makes a good template'.tr,
            style: twText(14, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
        const SizedBox(height: 12),
        for (var i = 0; i < tips.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: dark ? Tw.primary900.withValues(alpha: .4) : Tw.primary100,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text('${i + 1}',
                  style: twText(12, weight: FontWeight.w700, color: dark ? Tw.primary300 : Tw.primary700)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(
                      text: tips[i].$1,
                      style: TextStyle(fontWeight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
                  TextSpan(text: ' ${tips[i].$2}'),
                ]),
                style: twText(14, color: dark ? Tw.gray300 : Tw.gray600, lineHeight: 14 * 1.625),
              ),
            ),
          ]),
        ],
      ]),
    );

    return Container(
      width: 896,
      constraints: BoxConstraints(maxHeight: height),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark ? Tw.darkCard : Tw.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: Tw.shadow2xl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: border))),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_byProduct('New website template'.tr, 'New mobile app template'.tr, 'New sales funnel template'.tr),
                      style: twText(20, weight: FontWeight.w700, color: dark ? Tw.white : Tw.gray900)),
                  const SizedBox(height: 4),
                  Text(
                    _byProduct(
                      "It builds like a customer's website, then shows in the gallery once the preview is ready.".tr,
                      "It builds like a customer's mobile app, then shows in the gallery once the preview is ready.".tr,
                      "It builds like a customer's sales funnel, then shows in the gallery once the preview is ready.".tr,
                    ),
                    style: twText(14, color: dark ? Tw.gray400 : Tw.gray500),
                  ),
                ]),
              ),
              const SizedBox(width: 16),
              TwButton(
                onTap: _busy ? null : () => Navigator.of(context).pop(),
                tooltip: 'Close'.tr,
                hoverColor: dark ? Tw.gray800 : Tw.gray100,
                padding: const EdgeInsets.all(6),
                child: const Icon(LucideIcons.x, size: 20, color: Tw.gray500),
              ),
            ]),
          ),
          Flexible(
            child: SingleChildScrollView(
              child: IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(flex: 125, child: form),
                  Expanded(flex: 75, child: aside),
                ]),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: border))),
            child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              TwButton(
                onTap: _busy ? null : () => Navigator.of(context).pop(),
                color: dark ? Tw.gray800 : Tw.white,
                hoverColor: dark ? Tw.gray700 : Tw.gray50,
                border: dark ? Tw.gray700 : Tw.gray200,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text('Cancel'.tr, style: twText(14, weight: FontWeight.w600, color: dark ? Tw.white : Tw.gray900)),
              ),
              const SizedBox(width: 8),
              TwButton(
                onTap: _busy ? null : _submit,
                color: Tw.primary600,
                hoverColor: Tw.primary700,
                disabledOpacity: .6,
                shadow: [BoxShadow(color: Tw.primary600.withValues(alpha: .3), blurRadius: 2, offset: const Offset(0, 1))],
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  _busy
                      ? const SpinIcon(size: 16, color: Tw.white)
                      : const Icon(LucideIcons.sparkles, size: 16, color: Tw.white),
                  const SizedBox(width: 8),
                  Text(_busy ? 'Starting…'.tr : (_lastReply.isNotEmpty ? 'Send and build'.tr : 'Build template'.tr),
                      style: twText(14, weight: FontWeight.w600, color: Tw.white)),
                ]),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}

/// A `<select>` styled like [twInputDecoration].
class TwSelect extends StatelessWidget {
  const TwSelect({
    super.key,
    required this.value,
    required this.options,
    required this.labelOf,
    required this.onChanged,
    this.enabled = true,
  });

  final String value;
  final List<String> options;
  final String Function(String) labelOf;
  final ValueChanged<String> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Popover(
      offset: const Offset(0, 4),
      anchor: (context, toggle, open) => Hoverable(
        onTap: enabled ? toggle : null,
        builder: (_) => Opacity(
          opacity: enabled ? 1 : .6,
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: dark ? Tw.gray800 : Tw.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: open ? Tw.primary600 : (dark ? Tw.gray600 : Tw.gray300), width: open ? 2 : 1),
            ),
            child: Row(children: [
              Expanded(child: Text(labelOf(value), style: twText(14, color: dark ? Tw.white : Tw.gray900))),
              const Icon(LucideIcons.chevronDown, size: 16, color: Tw.gray400),
            ]),
          ),
        ),
      ),
      panel: (context, close) => PopoverCard(
        width: 240,
        radius: 8,
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 280),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final o in options)
                  TwButton(
                    onTap: () {
                      close();
                      onChanged(o);
                    },
                    radius: 0,
                    color: o == value ? (dark ? Tw.gray800 : Tw.gray100) : null,
                    hoverColor: dark ? Tw.gray800 : Tw.gray100,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Text(labelOf(o), style: twText(14, color: dark ? Tw.gray200 : Tw.gray700)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
