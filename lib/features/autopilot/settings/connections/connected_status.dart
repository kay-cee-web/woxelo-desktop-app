import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../chat/connectors.dart';

/// What both connection panels do with the status routes (the `status` state
/// in AppConnectionsPanel / CommunicationChannelsPanel):
///
/// Asked on open, for the autopilot whose conversation is on screen, since a
/// grant belongs to one. The answer is kept with the id it was asked for, so
/// it can never be read against a different autopilot — "checking" is exactly
/// "no answer for the autopilot on screen yet". A disconnect crosses its row
/// off in place ([forgetConnected]) rather than asking again.
mixin ConnectedStatus<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  /// The rows this panel renders; only their providers are asked about.
  List<ConnectorRow> get statusRows;

  /// The open conversation's autopilot.
  Object? get statusAutopilotId;

  Object? _answeredFor;
  bool _answered = false;
  Set<String> _ids = const {};
  int _generation = 0;

  bool get _hasAutopilot => statusAutopilotId != null && '$statusAutopilotId'.isNotEmpty;

  bool get _isAnswered => _hasAutopilot && _answered && _answeredFor == statusAutopilotId;

  /// Still waiting on the status call for the autopilot on screen.
  bool get checking => _hasAutopilot && !_isAnswered;

  /// The connected catalog ids, once answered (empty until then).
  Set<String> get connectedIds => _isAnswered ? _ids : const {};

  /// Starts (or restarts) the status check. Call from initState, and from
  /// didUpdateWidget when the autopilot changes.
  void refreshConnected() {
    final id = statusAutopilotId;
    final generation = ++_generation;
    if (id == null || '$id'.isEmpty) return;
    fetchConnectedIds(ref.read(connectorsApiProvider), autopilotId: id, rows: statusRows).then((ids) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _answeredFor = id;
        _answered = true;
        _ids = ids;
      });
    });
  }

  /// A disconnect succeeded: the state is known exactly, nothing to re-ask.
  void forgetConnected(String id) {
    if (!_ids.contains(id)) return;
    setState(() => _ids = {..._ids}..remove(id));
  }

  /// For didUpdateWidget: re-ask when the panel is pointed at another agent.
  void connectedAutopilotChanged(Object? previous) {
    if (previous != statusAutopilotId) refreshConnected();
  }
}
