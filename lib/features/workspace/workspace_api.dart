import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart' show IconData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/network/api_client.dart';
import '../../core/i18n/i18n.dart';
import '../../core/network/api_exception.dart';

/// Every request workspace/[id]/page.jsx and invite/[token]/page.jsx make, in
/// one place so tests can fake them. Methods that the web toasts the response
/// of return the backend's `message` (null when it sent none: the caller then
/// uses the web's fallback copy, as `apiMessage(response, fallback)` does).
/// Failures throw [ApiException] carrying the backend's words, like
/// `apiErrorMessage(err, fallback)`.
class WorkspaceApi {
  WorkspaceApi(this._client);

  final ApiClient _client;

  /// GET /workspaces/{id}: `data.data || data.workspace || data`.
  Future<Map<String, dynamic>> fetchWorkspace(String id) async {
    final data = await _client.get('/workspaces/$id', fallback: 'Could not load workspace details.'.tr);
    return _unwrapMap(data, 'workspace');
  }

  /// PUT /workspaces/{id} `{ name, description }`.
  Future<String?> updateWorkspace(String id, {required String name, required String description}) async =>
      _message(await _client.put('/workspaces/$id',
          body: {'name': name, 'description': description}, fallback: 'Could not save changes.'.tr));

  /// DELETE /workspaces/{id}: the page's "Leave Workspace".
  Future<String?> deleteWorkspace(String id) async =>
      _message(await _client.delete('/workspaces/$id', fallback: 'Could not leave workspace.'.tr));

  /// GET /workspaces/{id}/members.
  Future<List<WorkspaceMember>> fetchMembers(String id) async {
    final data = await _client.get('/workspaces/$id/members', fallback: 'Could not load members.'.tr);
    return [for (final m in _unwrapList(data, 'members')) WorkspaceMember.fromJson(m)];
  }

  /// GET /workspaces/{id}/invites: email invites and invite links together.
  Future<List<WorkspaceInvite>> fetchInvites(String id) async {
    final data = await _client.get('/workspaces/$id/invites', fallback: 'Could not load invites.'.tr);
    return [for (final m in _unwrapList(data, 'invites')) WorkspaceInvite(m)];
  }

  /// POST /workspaces/{id}/invite/email `{ email, role }` (role lower-cased).
  Future<String?> inviteByEmail(String id, {required String email, required String role}) async =>
      _message(await _client.post('/workspaces/$id/invite/email',
          body: {'email': email, 'role': role.toLowerCase()}, fallback: 'Could not send invite.'.tr));

  /// POST /workspaces/{id}/invite/link `{ role, max_uses }`; null max = unlimited.
  Future<({WorkspaceInvite? invite, String? message})> createInviteLink(String id,
      {required String role, int? maxUses}) async {
    final data = await _client.post('/workspaces/$id/invite/link',
        body: {'role': role.toLowerCase(), 'max_uses': maxUses}, fallback: 'Could not create invite link.'.tr);
    final raw = data is Map ? (data['invite'] ?? data['data'] ?? data) : null;
    return (
      invite: raw is Map ? WorkspaceInvite(Map<String, dynamic>.from(raw)) : null,
      message: _message(data),
    );
  }

  /// DELETE /workspaces/{id}/invites/{invite}: cancels an email invite or
  /// removes an invite link.
  Future<String?> deleteInvite(String id, Object? inviteId) async =>
      _message(await _client.delete('/workspaces/$id/invites/$inviteId', fallback: 'Could not cancel invite.'.tr));

  /// PATCH /workspaces/{id}/members/{member}/role `{ role }`.
  Future<String?> updateMemberRole(String id, Object? memberId, String role) async =>
      _message(await _patch('/workspaces/$id/members/$memberId/role', {'role': role}, 'Could not update role.'.tr));

  /// DELETE /workspaces/{id}/members/{member}.
  Future<String?> removeMember(String id, Object? memberId) async =>
      _message(await _client.delete('/workspaces/$id/members/$memberId', fallback: 'Could not remove member.'.tr));

  /// PATCH /workspaces/{id}/allocations/{key} `{ <allocationField>: amount }`.
  Future<String?> updateAllocation(String id, AllocationField field, num amount) async => _message(
      await _patch('/workspaces/$id/allocations/${field.key}', {field.allocationField: amount},
          'Could not update allocation.'.tr));

  /// GET /invite/{token}: `data.data || data.invite || data`.
  Future<InvitePreview> fetchInvite(String token) async {
    final data = await _client.get('/invite/$token', fallback: 'This invite link is invalid or has expired.'.tr);
    return InvitePreview(_unwrapMap(data, 'invite'));
  }

  /// POST /invite/{token}/accept: the workspace joined
  /// (`data.workspace_id || data.data.workspace_id`).
  Future<({Object? workspaceId, String? message})> acceptInvite(String token) async {
    final data = await _client.post('/invite/$token/accept', fallback: 'Could not accept this invite.'.tr);
    Object? workspaceId;
    if (data is Map) {
      final inner = data['data'];
      workspaceId = data['workspace_id'] ?? (inner is Map ? inner['workspace_id'] : null);
    }
    return (workspaceId: workspaceId, message: _message(data));
  }

  /// ApiClient has no PATCH yet, so this goes through its Dio with the same
  /// error handling as the rest (`{status:false, message}` counts as failure).
  Future<dynamic> _patch(String path, Object body, String fallback) async {
    try {
      final response = await _client.dio.patch(path, data: body);
      final data = response.data;
      if (data is Map && data['status'] == false && data['message'] is String) {
        throw ApiException(data['message'] as String, statusCode: response.statusCode);
      }
      return data;
    } on DioException catch (error) {
      throw ApiException.fromDio(error, fallback: fallback);
    }
  }

  static String? _message(Object? data) {
    final m = data is Map ? data['message'] : null;
    return m is String && m.trim().isNotEmpty ? m : null;
  }

  static Map<String, dynamic> _unwrapMap(Object? data, String key) {
    if (data is! Map) return {};
    final raw = data['data'] ?? data[key] ?? data;
    return raw is Map ? Map<String, dynamic>.from(raw) : {};
  }

  static List<Map<String, dynamic>> _unwrapList(Object? data, String key) {
    final raw = data is Map ? (data['data'] ?? data[key]) : data;
    return raw is List ? [for (final m in raw) if (m is Map) Map<String, dynamic>.from(m)] : const [];
  }
}

final workspaceApiProvider = Provider<WorkspaceApi>((ref) => WorkspaceApi(ref.watch(apiClientProvider)));

// ── Models ───────────────────────────────────────────────────────────────────

/// One row of the members table, mapped exactly as fetchMembers() does.
class WorkspaceMember {
  const WorkspaceMember({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.credits,
    this.apps,
    this.agents,
    this.lastActive,
  });

  final Object? id;
  final String name;
  final String email;
  final String role;
  final Object? credits;
  final Object? apps;
  final Object? agents;
  final Object? lastActive;

  bool get isOwner => role.toLowerCase() == 'owner';

  WorkspaceMember copyWith({String? role}) => WorkspaceMember(
      id: id,
      name: name,
      email: email,
      role: role ?? this.role,
      credits: credits,
      apps: apps,
      agents: agents,
      lastActive: lastActive);

  factory WorkspaceMember.fromJson(Map<String, dynamic> m) {
    final user = m['user'] is Map ? m['user'] as Map : const {};
    String str(Object? a, Object? b, String fallback) {
      for (final v in [a, b]) {
        if (v is String && v.isNotEmpty) return v;
      }
      return fallback;
    }

    return WorkspaceMember(
      id: m['id'],
      name: str(user['name'], m['name'], 'Unknown'.tr),
      email: str(user['email'], m['email'], ''),
      role: str(m['role'], null, 'member'),
      credits: m['credits_used'],
      apps: m['apps_count'],
      agents: m['agents_count'],
      lastActive: m['last_active_at'],
    );
  }
}

/// A row of GET /workspaces/{id}/invites: an email invite or an invite link.
class WorkspaceInvite {
  const WorkspaceInvite(this.raw);

  final Map<String, dynamic> raw;

  Object? get id => raw['id'];
  String? get type => raw['type'] is String ? raw['type'] as String : null;
  String get email => raw['email'] is String ? raw['email'] as String : '';
  String get role => '${raw['role'] ?? ''}';
  String? get token => raw['token'] == null ? null : '${raw['token']}';
  String? get url => raw['url'] is String && (raw['url'] as String).isNotEmpty ? raw['url'] as String : null;
  Object? get usesCount => raw['uses_count'];
  Object? get maxUses => raw['max_uses'];
  DateTime? get createdAt => raw['created_at'] == null ? null : DateTime.tryParse('${raw['created_at']}');

  /// `i.type !== 'link' && i.email`.
  bool get isEmailInvite => type != 'link' && email.isNotEmpty;

  /// `i.type === 'link' || !i.email`.
  bool get isLink => !isEmailInvite;
}

/// GET /invite/{token}'s payload: the workspace it is for and the role.
class InvitePreview {
  const InvitePreview(this.raw);

  final Map<String, dynamic> raw;

  String? get workspaceName {
    final w = raw['workspace'];
    final name = w is Map ? w['name'] : null;
    return name is String && name.isNotEmpty ? name : null;
  }

  String? get role => raw['role'] is String && (raw['role'] as String).isNotEmpty ? raw['role'] as String : null;
}

// ── Allocation (ALLOCATION_FIELDS) ───────────────────────────────────────────

/// One resource a workspace is allocated, mapped 1:1 to
/// PATCH /workspaces/{id}/allocations/{key}. [unit] is set only on measured
/// resources (Storage, in GB).
class AllocationField {
  const AllocationField(this.key, this.label, this.icon, this.allocationField, this.usedField, {this.unit});

  final String key;
  final String label;
  final IconData icon;
  final String allocationField;
  final String usedField;
  final String? unit;
}

const allocationFields = [
  AllocationField('websites', /*tr*/ 'Website', LucideIcons.globe, 'website_allocation', 'websites_used'),
  AllocationField('mobile-apps', /*tr*/ 'Mobile App', LucideIcons.smartphone, 'mobile_app_allocation', 'mobile_apps_used'),
  AllocationField('website-to-mobile-apps', /*tr*/ 'Website to Mobile App', LucideIcons.refreshCw,
      'website_to_mobile_app_allocation', 'website_to_mobile_apps_used'),
  AllocationField('website-optimizations', /*tr*/ 'Website Optimization', LucideIcons.trendingUp,
      'website_optimization_allocation', 'website_optimizations_used'),
  AllocationField('email-campaigns', /*tr*/ 'Email Campaign', LucideIcons.mail, 'email_campaign_allocation',
      'email_campaigns_used'),
  AllocationField('legal-pages', /*tr*/ 'Sales Funnel', LucideIcons.fileText, 'legal_page_allocation', 'legal_pages_used'),
  AllocationField('tokens', /*tr*/ 'Token', LucideIcons.coins, 'token_allocation', 'tokens_used'),
  AllocationField('teams', /*tr*/ 'Team', LucideIcons.users, 'team_allocation', 'teams_used'),
  AllocationField('resells', /*tr*/ 'Resell', LucideIcons.refreshCcw, 'resell_allocation', 'resells_used'),
  AllocationField('custom-domains', /*tr*/ 'Custom Domain', LucideIcons.link2, 'custom_domain_allocation',
      'custom_domains_used'),
  AllocationField('ada-widgets', /*tr*/ 'Ada Widget', LucideIcons.messageCircle, 'ada_widget_allocation', 'ada_widgets_used'),
  AllocationField('live-chat-widgets', /*tr*/ 'Live Chat Widget', LucideIcons.messageSquare, 'live_chat_widget_allocation',
      'live_chat_widgets_used'),
  AllocationField('agents', /*tr*/ 'Agent', LucideIcons.bot, 'agent_allocation', 'agents_used'),
  AllocationField('storage', /*tr*/ 'Storage', LucideIcons.hardDrive, 'storage_allocation', 'storage_used', unit: 'GB'),
  AllocationField('integrations', /*tr*/ 'Integration', LucideIcons.plug, 'integration_allocation', 'integrations_used'),
];

/// toAllocationNumber: null, strings, negatives and junk all become 0.
num toAllocationNumber(Object? value) {
  final parsed = value is num ? value : num.tryParse('${value ?? ''}'.trim());
  return parsed != null && parsed.isFinite && parsed > 0 ? parsed : 0;
}

/// formatAllocation: thousands separators for counts; a sized resource under
/// 1 GB is shown in MB rather than rounding to "0 GB".
String formatAllocation(Object? amount, [String? unit]) {
  final safe = toAllocationNumber(amount);
  if (unit == null) return NumberFormat('#,##0.###', 'en_US').format(safe);
  if (safe > 0 && safe < 1) return '${NumberFormat('#,##0', 'en_US').format((safe * 1024).round())} MB';
  return '${NumberFormat('#,##0.##', 'en_US').format(safe)} $unit';
}

/// handleValueChange: digits only for counts; one dot for sized resources;
/// leading zeros dropped (but not the one in "0.5").
String sanitizeAllocationInput(String raw, {required bool fractional}) {
  String cleaned;
  if (fractional) {
    final parts = raw.replaceAll(RegExp(r'[^\d.]'), '').split('.');
    cleaned = parts.length > 1 ? '${parts.first}.${parts.skip(1).join()}' : parts.first;
  } else {
    cleaned = raw.replaceAll(RegExp(r'\D'), '');
  }
  return cleaned.replaceFirst(RegExp(r'^0+(?=\d)'), '');
}
