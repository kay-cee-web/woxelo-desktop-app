import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';

/// The settings half of notifications/notificationsApi.js.
///
///   GET /notifications/settings                         → { status, settings }
///   PUT /notifications/settings  (changed value only)   → { status, settings } (full)
///
/// Both are scoped to a workspace through `X-Workspace-Id`.
typedef NotificationSettings = Map<String, dynamic>;

class NotificationSettingsApi {
  NotificationSettingsApi(this._api);

  final ApiClient _api;

  Options _withWorkspace(int workspaceId) => Options(headers: {'X-Workspace-Id': '$workspaceId'});

  /// fetchNotificationSettings. Null when the response carries no settings.
  Future<NotificationSettings?> fetch(int workspaceId) =>
      _send(() => _api.dio.get('/notifications/settings', options: _withWorkspace(workspaceId)));

  /// updateNotificationSettings. [change] is only the value that changed, e.g.
  /// `{channels: {email: false}}`; the full settings come back.
  Future<NotificationSettings?> update(int workspaceId, Map<String, dynamic> change) =>
      _send(() => _api.dio.put('/notifications/settings', data: change, options: _withWorkspace(workspaceId)));

  Future<NotificationSettings?> _send(Future<Response<dynamic>> Function() call) async {
    final Object? data;
    try {
      data = (await call()).data;
    } on DioException catch (e) {
      throw ApiException.fromDio(e, fallback: '');
    }
    // assertOk: a 200 that says `status: false` is a failure too.
    if (data is Map && data['status'] == false) {
      final m = data['message'] ?? data['error'];
      throw ApiException(m is String && m.isNotEmpty ? m : 'Request failed'.tr);
    }
    final settings = data is Map ? data['settings'] : null;
    return settings is Map ? Map<String, dynamic>.from(settings) : null;
  }
}

final notificationSettingsApiProvider =
    Provider<NotificationSettingsApi>((ref) => NotificationSettingsApi(ref.watch(apiClientProvider)));

/// errorText: the backend's own words for a failed call. A 422's `message` is
/// only "Validation failed"; the first field error says what was wrong, so it
/// goes first.
String notificationErrorText(Object error, String fallback) {
  if (error is ApiException) {
    final first = error.fieldErrors.values.expand((m) => m).firstOrNull;
    if (first != null && first.isNotEmpty) return first;
    if (error.message.isNotEmpty) return error.message;
  }
  return fallback;
}

/// applyChange: deep-merges a PUT body into settings, so the switch moves
/// before the server answers.
NotificationSettings applyNotificationChange(NotificationSettings settings, Map<String, dynamic> change) {
  final next = {...settings};
  final channels = change['channels'];
  if (channels is Map) {
    next['channels'] = {...?(settings['channels'] as Map?)?.cast<String, dynamic>(), ...channels.cast<String, dynamic>()};
  }
  if (change.containsKey('email_to')) next['email_to'] = change['email_to'];
  final events = change['events'];
  if (events is Map) {
    final current = settings['events'];
    next['events'] = {
      if (current is Map)
        for (final e in current.entries)
          '${e.key}': events[e.key] is Map && e.value is Map
              ? {...(e.value as Map).cast<String, dynamic>(), ...(events[e.key] as Map).cast<String, dynamic>()}
              : e.value,
    };
  }
  return next;
}

// ── Event metadata (EVENT_META / EVENT_GROUPS) ───────────────────────────────

/// Icon and group per event. Labels come from the settings response itself,
/// so a new backend event still shows up — under "Other", with the bell.
const notificationEventMeta = <String, (IconData, String)>{
  'website_built': (LucideIcons.globe, 'builds'),
  'website_failed': (LucideIcons.globe, 'builds'),
  'app_built': (LucideIcons.smartphone, 'builds'),
  'app_failed': (LucideIcons.smartphone, 'builds'),
  'funnel_built': (LucideIcons.funnel, 'builds'),
  'funnel_failed': (LucideIcons.funnel, 'builds'),
  'project_published': (LucideIcons.rocket, 'publishing'),
  'project_deleted': (LucideIcons.trash2, 'publishing'),
  'android_ready': (LucideIcons.smartphone, 'stores'),
  'android_failed': (LucideIcons.smartphone, 'stores'),
  'play_released': (LucideIcons.play, 'stores'),
  'play_failed': (LucideIcons.play, 'stores'),
  'tokens_low': (LucideIcons.coins, 'billing'),
  'tokens_empty': (LucideIcons.coins, 'billing'),
  'tokens_purchased': (LucideIcons.coins, 'billing'),
  'plan_active': (LucideIcons.creditCard, 'billing'),
  'plan_payment_failed': (LucideIcons.creditCard, 'billing'),
  'plan_cancelled': (LucideIcons.creditCard, 'billing'),
  'plan_ended': (LucideIcons.creditCard, 'billing'),
  'plan_refunded': (LucideIcons.creditCard, 'billing'),
  'livechat_message': (LucideIcons.messageCircle, 'customers'),
  'livechat_unanswered': (LucideIcons.messageCircle, 'customers'),
  'form_entry': (LucideIcons.fileText, 'customers'),
  'new_order': (LucideIcons.shoppingBag, 'customers'),
  'member_joined': (LucideIcons.userPlus, 'team'),
  'autopilot_approval': (LucideIcons.bot, 'team'),
};

const notificationEventGroups = [
  ('builds', /*tr*/ 'Builds'),
  ('publishing', /*tr*/ 'Publishing'),
  ('stores', /*tr*/ 'App stores'),
  ('billing', /*tr*/ 'Billing & credits'),
  ('customers', /*tr*/ 'Customers'),
  ('team', /*tr*/ 'Team & Autopilot'),
  ('other', /*tr*/ 'Other'),
];

IconData notificationEventIcon(String event) => notificationEventMeta[event]?.$1 ?? LucideIcons.bell;
String notificationEventGroup(String event) => notificationEventMeta[event]?.$2 ?? 'other';
