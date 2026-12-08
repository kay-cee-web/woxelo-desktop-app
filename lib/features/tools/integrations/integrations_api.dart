import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../shell/data/shell_data.dart';
import 'integrations_catalog.dart';

/// The page's three calls, through the shared client (`@/lib/axios` on the
/// web). Connections belong to the workspace: the backend reads it from the
/// user's active workspace, so none is sent.
class IntegrationsApi {
  IntegrationsApi(this._client);

  final ApiClient _client;

  /// GET /integrations — the raw `data.integrations` array (or []).
  Future<List<Map<String, dynamic>>> fetchAll() async {
    final data = await _client.get('/integrations');
    final list = data is Map ? data['integrations'] : null;
    if (list is! List) return const [];
    return [for (final item in list) if (item is Map) Map<String, dynamic>.from(item)];
  }

  /// POST /integrations `{ service, status, ...formData }` — the response body.
  Future<dynamic> create(Map<String, Object?> payload) => _client.post('/integrations', body: payload);

  /// DELETE /integrations/{id}.
  Future<void> delete(Object? id) => _client.delete('/integrations/$id');
}

final integrationsApiProvider = Provider<IntegrationsApi>((ref) => IntegrationsApi(ref.watch(apiClientProvider)));

/// One saved connection: only its record id and service matter to the page.
class ConnectedIntegration {
  const ConnectedIntegration({required this.id, required this.service});

  final Object? id;
  final String service;
}

/// The page's `connected` state.
class IntegrationsController extends AsyncNotifier<List<ConnectedIntegration>> {
  @override
  Future<List<ConnectedIntegration>> build() async {
    ref.watch(workspacesProvider.select((s) => s.value?.active?.id));
    try {
      final items = await ref.read(integrationsApiProvider).fetchAll();
      return [
        for (final item in items)
          if (item['service'] is String && knownIntegrationIds.contains(item['service']))
            ConnectedIntegration(id: item['id'], service: item['service'] as String),
      ];
    } catch (_) {
      // The web logs and shows every service as not connected.
      return const [];
    }
  }

  List<ConnectedIntegration> get _list => state.value ?? const [];

  bool isConnected(String id) => _list.any((c) => c.service == id);

  /// handleSubmit's request. Throws [ApiException] on failure.
  Future<void> connect(IntegrationService svc, Map<String, String> formData) async {
    final data = await ref.read(integrationsApiProvider).create({
      'service': svc.id,
      'status': true,
      ...formData,
    });
    // The new record is nested under `data` (`data.data?.id ?? data.id`).
    Object? id;
    if (data is Map) {
      final inner = data['data'];
      id = (inner is Map ? inner['id'] : null) ?? data['id'];
    }
    state = AsyncData([..._list, ConnectedIntegration(id: id, service: svc.id)]);
    ref.invalidate(integrationsCountProvider);
  }

  /// confirmDisconnect: deletes every record of the service in parallel and
  /// keeps only the ones that failed. Returns false when nothing was listed;
  /// rethrows the first failure.
  Future<bool> disconnect(IntegrationService svc) async {
    final records = _list.where((c) => c.service == svc.id).toList();
    if (records.isEmpty) return false;
    final api = ref.read(integrationsApiProvider);
    final results = await Future.wait(records.map((r) async {
      try {
        await api.delete(r.id);
        return null;
      } catch (e) {
        return e;
      }
    }));
    final failed = <Object?>[for (var i = 0; i < records.length; i++) if (results[i] != null) records[i].id];
    state = AsyncData(_list.where((c) => c.service != svc.id || failed.contains(c.id)).toList());
    ref.invalidate(integrationsCountProvider);
    final firstError = results.firstWhere((e) => e != null, orElse: () => null);
    if (firstError != null) throw firstError;
    return true;
  }
}

final integrationsProvider =
    AsyncNotifierProvider.autoDispose<IntegrationsController, List<ConnectedIntegration>>(IntegrationsController.new);
