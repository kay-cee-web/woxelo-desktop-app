import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/i18n.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_exception.dart';

/// collaborators/collaboratorsRequest.js: the workspace-member calls behind
/// the collaborator cluster — the very routes the Workspace page uses:
///
///   MEMBERS        GET    /workspaces/{workspace}/members
///   PENDING        GET    /workspaces/{workspace}/invites
///   INVITE         POST   /workspaces/{workspace}/invite/email   { email, role }
///   REMOVE MEMBER  DELETE /workspaces/{workspace}/members/{member}
///   CANCEL INVITE  DELETE /workspaces/{workspace}/invites/{invite}
///
/// `role` goes over the wire lowercased. NOT /teams (a different feature).

/// COLLABORATOR_ROLES: what an invite can grant ("Owner" cannot be granted).
const collaboratorRoles = [/*tr*/ 'Member', /*tr*/ 'Admin'];

/// DEFAULT_COLLABORATOR_ROLE.
const defaultCollaboratorRole = 'Member';

/// Deliberately loose; the server is the authority.
final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

/// validateCollaboratorEmail: '' when fine, else the message to show.
String validateCollaboratorEmail(String? email) {
  final value = (email ?? '').trim();
  if (value.isEmpty) return 'Enter the email address of the person you want to invite.'.tr;
  if (!_emailPattern.hasMatch(value)) return 'That does not look like a valid email address.'.tr;
  return '';
}

/// JS `a || b`: a non-empty value, else null.
String? _truthy(Object? value) {
  if (value == null || value == false || value == 0) return null;
  final text = '$value';
  return text.isEmpty ? null : text;
}

/// One workspace member, as the cluster renders it.
@immutable
class Collaborator {
  const Collaborator({
    required this.id,
    required this.name,
    required this.email,
    this.role = 'member',
    this.avatar = '',
    this.count = 0,
  });

  /// The membership id — what DELETE /members/{member} expects, not the user id.
  final Object id;
  final String name;
  final String email;
  final String role;
  final String avatar;

  /// No per-person activity count here; always 0.
  final int count;

  /// normalizeCollaborator: the person nests under `user` on some responses.
  factory Collaborator.fromJson(Map member, int index) {
    final user = member['user'];
    final Map person = user is Map ? user : member;
    return Collaborator(
      id: member['id'] ?? person['id'] ?? 'member-$index',
      name: _truthy(person['name']) ?? _truthy(member['name']) ?? 'Unknown'.tr,
      email: _truthy(person['email']) ?? _truthy(member['email']) ?? '',
      role: _truthy(member['role']) ?? 'member',
      avatar: _truthy(person['avatar']) ?? _truthy(person['profile_pic']) ?? _truthy(member['avatar']) ?? '',
    );
  }
}

/// One invitation that has not been accepted.
@immutable
class PendingInvite {
  const PendingInvite({required this.id, required this.email, this.role = 'member', this.createdAt = ''});

  final Object id;
  final String email;
  final String role;
  final String createdAt;

  /// normalizeInvite.
  factory PendingInvite.fromJson(Map invite, int index) => PendingInvite(
        id: invite['id'] ?? 'invite-$index',
        email: _truthy(invite['email']) ?? '',
        role: _truthy(invite['role']) ?? 'member',
        createdAt: _truthy(invite['created_at']) ?? _truthy(invite['createdAt']) ?? '',
      );
}

/// The HTTP half; throws [ApiException]. Faked in tests.
class CollaboratorsApi {
  CollaboratorsApi(this._api);

  final ApiClient _api;

  /// `response.data.data || response.data.<key> || response.data`.
  static List<Map> _rows(Object? data, String key) {
    final Object? list = data is Map ? (data['data'] ?? data[key] ?? data) : data;
    if (list is! List) throw ApiException('Unexpected response.'.tr);
    return list.whereType<Map>().toList();
  }

  Future<List<Collaborator>> loadMembers(Object workspaceId) async {
    final data = await _api.get('/workspaces/$workspaceId/members', fallback: 'Could not load members.'.tr);
    final rows = _rows(data, 'members');
    return [for (var i = 0; i < rows.length; i++) Collaborator.fromJson(rows[i], i)];
  }

  /// Link invites are filtered out: they belong to no one address.
  Future<List<PendingInvite>> loadInvites(Object workspaceId) async {
    final data = await _api.get('/workspaces/$workspaceId/invites', fallback: 'Could not load pending invites.'.tr);
    final rows = _rows(data, 'invites').where((r) => r['type'] != 'link' && _truthy(r['email']) != null).toList();
    return [for (var i = 0; i < rows.length; i++) PendingInvite.fromJson(rows[i], i)];
  }

  Future<void> invite(Object workspaceId, {required String email, required String role}) =>
      _api.post('/workspaces/$workspaceId/invite/email',
          body: {'email': email, 'role': role.toLowerCase()}, fallback: 'Could not send invite.'.tr);

  Future<void> removeMember(Object workspaceId, Object memberId) =>
      _api.delete('/workspaces/$workspaceId/members/$memberId', fallback: 'Could not remove member.'.tr);

  Future<void> cancelInvite(Object workspaceId, Object inviteId) =>
      _api.delete('/workspaces/$workspaceId/invites/$inviteId', fallback: 'Could not cancel invite.'.tr);
}

final collaboratorsApiProvider = Provider<CollaboratorsApi>((ref) => CollaboratorsApi(ref.watch(apiClientProvider)));
