import 'package:flutter/foundation.dart';

/// What the website builder hands its Site Settings drawer: the props
/// website-builder-mode/page.jsx passes to WebsiteSettingsDrawer.
///
/// The builder page owns publishing, deleting, view-live and the AI SEO pass,
/// because each needs state the drawer doesn't have. The drawer rebuilds with
/// a fresh instance whenever the builder does.
@immutable
class WebsiteSettingsBindings {
  const WebsiteSettingsBindings({
    required this.slug,
    required this.notify,
    required this.close,
    required this.sendToChat,
    required this.onPublishToggle,
    required this.onDeleteSite,
    required this.onViewLive,
    required this.onUrlUpdated,
    required this.onVersionRestored,
    required this.onOptimizeWithAi,
    this.projectId,
    this.websiteId,
    this.siteName = '',
    this.tempName = '',
    this.websiteUrl = '',
    this.projectType = '—',
    this.builderKind = '',
    this.pages = const [],
    this.isPublished = false,
    this.isPublishing = false,
    this.canPublish = true,
    this.publishBlockedReason = '',
    this.isDeleting = false,
    this.canDelete = false,
    this.deleteBlockedReason = '',
    this.isViewLiveLoading = false,
    this.isOptimizing = false,
    this.canOptimize = false,
  });

  final String slug;
  final Object? projectId;
  final Object? websiteId;
  final String siteName;
  final String tempName;
  final String websiteUrl;

  /// `item.website_type`, for Analytics' "Platform Type" column.
  final String projectType;

  /// The `{pageType}` segment of the version restore route (`project.type`).
  final String builderKind;

  /// The builder's page list, as the project payload gives it (raw maps).
  final List<Map<String, dynamic>> pages;

  final bool isPublished;
  final bool isPublishing;
  final bool canPublish;
  final String publishBlockedReason;
  final bool isDeleting;
  final bool canDelete;
  final String deleteBlockedReason;
  final bool isViewLiveLoading;
  final bool isOptimizing;
  final bool canOptimize;

  final void Function(String message, {bool error}) notify;
  final VoidCallback close;

  /// Fills the chat box (never sends) and closes the drawer.
  final void Function(String text) sendToChat;
  final VoidCallback onPublishToggle;

  /// Opens the builder's delete dialog.
  final VoidCallback onDeleteSite;
  final VoidCallback onViewLive;
  final void Function(String url) onUrlUpdated;

  /// The whole site rolled back on the server: the builder reads it again.
  final VoidCallback onVersionRestored;
  final VoidCallback onOptimizeWithAi;
}
