import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../core/network/api_exception.dart';
import '../shell/data/shell_data.dart' show workspacesProvider;
import 'autopilot_api.dart';

/// useAutoPilotAgents.js: one list of autopilots shared by every screen that
/// shows them (the Autopilot home, All Autopilots, the chat page and the
/// sidebar), so a create, rename or delete on one shows on all of them.
///
/// Reloads when the active workspace changes. Records stamped with another
/// workspace are filtered out; records with no workspace stay visible.
class AutopilotState {
  const AutopilotState({this.all = const [], this.loading = false, this.error, this.loaded = false, this.workspaceId});

  final List<Autopilot> all;
  final bool loading;
  final String? error;
  final bool loaded;
  final Object? workspaceId;

  List<Autopilot> get agents => workspaceId == null
      ? all
      : all.where((a) => a.workspaceId == null || '${a.workspaceId}' == '$workspaceId').toList();

  AutopilotState copyWith({
    List<Autopilot>? all,
    bool? loading,
    String? error,
    bool clearError = false,
    bool? loaded,
  }) => AutopilotState(
    all: all ?? this.all,
    loading: loading ?? this.loading,
    error: clearError ? null : (error ?? this.error),
    loaded: loaded ?? this.loaded,
    workspaceId: workspaceId,
  );
}

class AutopilotController extends Notifier<AutopilotState> {
  AutopilotApi get _api => ref.read(autopilotApiProvider);

  @override
  AutopilotState build() {
    final workspaceId = ref.watch(workspacesProvider.select((s) => s.value?.active?.id));
    Future.microtask(load);
    return AutopilotState(loading: true, workspaceId: workspaceId);
  }

  Future<List<Autopilot>> load() async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final agents = await _api.fetchAll();
      state = state.copyWith(all: agents, loading: false, loaded: true);
    } on ApiException catch (e) {
      state = state.copyWith(
        loading: false,
        error: e.message.isNotEmpty ? e.message : 'Could not load your autopilots.'.tr,
      );
    }
    return state.agents;
  }

  /// createAgent: POST, then put it first. A body without a usable record
  /// means reload and take the newest.
  Future<Autopilot> create() async {
    final agent = await _api.create();
    if (agent != null) {
      state = state.copyWith(all: [agent, ...state.all], loaded: true);
      return agent;
    }
    final refreshed = await load();
    if (refreshed.isEmpty) throw ApiException('The autopilot was created but could not be loaded.'.tr);
    return refreshed.first;
  }

  Future<Autopilot?> rename(Object id, String name) async {
    final updated = await _api.rename(id, name);
    if (updated == null) {
      await load();
      return null;
    }
    state = state.copyWith(all: [for (final a in state.all) a.id == id ? updated : a]);
    return updated;
  }

  /// Returns the server's message, if any.
  Future<String?> delete(Object id) async {
    final message = await _api.delete(id);
    state = state.copyWith(all: state.all.where((a) => a.id != id).toList());
    return message;
  }
}

final autopilotsProvider = NotifierProvider<AutopilotController, AutopilotState>(AutopilotController.new);
