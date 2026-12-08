import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/i18n.dart';
import '../../../../core/network/api_exception.dart';
import '../../../auth/auth_controller.dart';
import '../../../auth/data/app_user.dart';
import '../../../shell/data/shell_data.dart';
import 'collaborators_api.dart';

/// `{ success, error?, message? }` from collaboratorsRequest.js.
@immutable
class CollaboratorResult {
  const CollaboratorResult.ok(this.message)
      : success = true,
        error = null;
  const CollaboratorResult.failed(this.error)
      : success = false,
        message = null;

  final bool success;
  final String? error;
  final String? message;
}

@immutable
class CollaboratorsState {
  const CollaboratorsState({
    this.workspaceId,
    this.workspaceName = '',
    this.contributors = const [],
    this.invites = const [],
    this.isLoading = false,
    this.isInviting = false,
    this.removingId = '',
  });

  final Object? workspaceId;
  final String workspaceName;
  final List<Collaborator> contributors;
  final List<PendingInvite> invites;
  final bool isLoading;
  final bool isInviting;

  /// The row being removed or cancelled, so only it shows a spinner.
  final String removingId;

  CollaboratorsState copyWith({
    List<Collaborator>? contributors,
    List<PendingInvite>? invites,
    bool? isLoading,
    bool? isInviting,
    String? removingId,
  }) =>
      CollaboratorsState(
        workspaceId: workspaceId,
        workspaceName: workspaceName,
        contributors: contributors ?? this.contributors,
        invites: invites ?? this.invites,
        isLoading: isLoading ?? this.isLoading,
        isInviting: isInviting ?? this.isInviting,
        removingId: removingId ?? this.removingId,
      );
}

/// collaborators/useProjectCollaborators.js: who is in the active workspace,
/// who has been invited, the invite behind the "+", and removing either.
///
/// Workspace-scoped (WorkspaceContext's active workspace), so it takes no
/// project id. Auto-disposed: like the hook, each mount reads the lists
/// afresh — and an open invite dialog keeps it alive on its own.
///
/// The lists are best-effort: a failed read leaves the cluster showing the
/// signed-in user alone. Invite and remove return their errors to be shown.
class CollaboratorsController extends Notifier<CollaboratorsState> {
  int _generation = 0;

  CollaboratorsApi get _api => ref.read(collaboratorsApiProvider);

  @override
  CollaboratorsState build() {
    final workspace = ref.watch(workspacesProvider).value?.active;
    _generation++;
    if (workspace != null) Future.microtask(refresh);
    return CollaboratorsState(workspaceId: workspace?.id, workspaceName: workspace?.name ?? '');
  }

  /// Members and pending invites, in parallel; each failure reads as empty.
  Future<({List<Collaborator> members, List<PendingInvite> pending})> _load(Object? workspaceId) async {
    if (workspaceId == null) return (members: const <Collaborator>[], pending: const <PendingInvite>[]);
    Future<List<T>> safe<T>(Future<List<T>> Function() read, String what) async {
      try {
        return await read();
      } on ApiException catch (e) {
        debugPrint('[collaborators] $what load failed: ${e.message}');
        return <T>[];
      }
    }

    final results = await Future.wait([
      safe(() => _api.loadMembers(workspaceId), 'Members'),
      safe(() => _api.loadInvites(workspaceId), 'Invites'),
    ]);
    return (members: results[0] as List<Collaborator>, pending: results[1] as List<PendingInvite>);
  }

  /// Re-reads both lists (the hook's effect / refresh()).
  Future<void> refresh() async {
    if (!ref.mounted) return;
    final workspaceId = state.workspaceId;
    if (workspaceId == null) {
      state = state.copyWith(contributors: const [], invites: const []);
      return;
    }
    final generation = ++_generation;
    state = state.copyWith(isLoading: true);
    final lists = await _load(workspaceId);
    if (!ref.mounted || generation != _generation) return;
    state = state.copyWith(contributors: lists.members, invites: lists.pending, isLoading: false);
  }

  /// inviteCollaborator, then re-read both lists: the person lands in
  /// "pending" until they accept.
  Future<CollaboratorResult> invite({required String email, String role = defaultCollaboratorRole}) async {
    state = state.copyWith(isInviting: true);
    try {
      final address = email.trim();
      final invalid = validateCollaboratorEmail(address);
      if (invalid.isNotEmpty) return CollaboratorResult.failed(invalid);
      final workspaceId = state.workspaceId;
      if (workspaceId == null) return CollaboratorResult.failed('No active workspace to invite into.'.tr);
      try {
        debugPrint('[collaborators] Inviting: $address as ${role.toLowerCase()}');
        await _api.invite(workspaceId, email: address, role: role);
      } on ApiException catch (e) {
        return CollaboratorResult.failed(e.message.isEmpty ? 'Could not send invite.'.tr : e.message);
      }
      final lists = await _load(workspaceId);
      if (ref.mounted) state = state.copyWith(contributors: lists.members, invites: lists.pending);
      return CollaboratorResult.ok('Invite sent to {email}'.trf({'email': address}));
    } finally {
      if (ref.mounted) state = state.copyWith(isInviting: false);
    }
  }

  /// Removes a member once the server confirms. An owner cannot remove
  /// themselves (the Workspace page's guard).
  Future<CollaboratorResult> remove(Collaborator? member) async {
    if (member == null) return CollaboratorResult.failed('No member selected.'.tr);
    final user = ref.read(authControllerProvider).value;
    final isSelf = user != null &&
        user.email.isNotEmpty &&
        member.email.isNotEmpty &&
        user.email.toLowerCase() == member.email.toLowerCase();
    if (isSelf && member.role.toLowerCase() == 'owner') {
      return CollaboratorResult.failed("Owner can't remove themselves.".tr);
    }
    final workspaceId = state.workspaceId;
    state = state.copyWith(removingId: '${member.id}');
    try {
      if (workspaceId == null) return CollaboratorResult.failed('No active workspace.'.tr);
      await _api.removeMember(workspaceId, member.id);
      if (ref.mounted) {
        state = state.copyWith(contributors: [
          for (final row in state.contributors)
            if ('${row.id}' != '${member.id}') row,
        ]);
      }
      return CollaboratorResult.ok('Removed from workspace'.tr);
    } on ApiException catch (e) {
      return CollaboratorResult.failed(e.message.isEmpty ? 'Could not remove member.'.tr : e.message);
    } finally {
      if (ref.mounted) state = state.copyWith(removingId: '');
    }
  }

  /// Cancels an invitation that has not been accepted.
  Future<CollaboratorResult> cancelInvite(PendingInvite? invite) async {
    if (invite == null) return CollaboratorResult.failed('No invite selected.'.tr);
    final workspaceId = state.workspaceId;
    state = state.copyWith(removingId: '${invite.id}');
    try {
      if (workspaceId == null) return CollaboratorResult.failed('No active workspace.'.tr);
      await _api.cancelInvite(workspaceId, invite.id);
      if (ref.mounted) {
        state = state.copyWith(invites: [
          for (final row in state.invites)
            if ('${row.id}' != '${invite.id}') row,
        ]);
      }
      return CollaboratorResult.ok('Invite canceled'.tr);
    } on ApiException catch (e) {
      return CollaboratorResult.failed(e.message.isEmpty ? 'Could not cancel invite.'.tr : e.message);
    } finally {
      if (ref.mounted) state = state.copyWith(removingId: '');
    }
  }
}

final collaboratorsProvider =
    NotifierProvider.autoDispose<CollaboratorsController, CollaboratorsState>(CollaboratorsController.new);

/// `people`: the members, falling back to the signed-in user so the cluster
/// is never empty.
List<Collaborator> collaboratorPeople(CollaboratorsState state, AppUser? user) {
  if (state.contributors.isNotEmpty) return state.contributors;
  if (user == null) return const [];
  return [
    Collaborator(
      id: user.id ?? 'me',
      name: user.name,
      email: user.email,
      role: 'owner',
      // `profile_pic` is what the rest of the app reads.
      avatar: user.profilePic ?? '',
    ),
  ];
}
