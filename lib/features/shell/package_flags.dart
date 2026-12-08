import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../auth/auth_controller.dart';

/// What the signed-in plan allows, from GET /package (see usePackageFlags.js).
///
/// Every flag starts false and a failed request leaves it false, so a gated
/// feature is never briefly offered to an account whose plan excludes it.
class PackageFlags {
  const PackageFlags({this.canCreateTemplate = false});

  final bool canCreateTemplate;

  static const none = PackageFlags();
}

final packageFlagsProvider = FutureProvider<PackageFlags>((ref) async {
  // Re-ask whenever the account changes.
  final user = ref.watch(authControllerProvider).value;
  if (user == null) return PackageFlags.none;
  try {
    final data = await ref.read(apiClientProvider).get('/package');
    final payload = data is Map ? data['data'] : null;
    // The backend answers with strings: `create_template: "Yes"`.
    return PackageFlags(canCreateTemplate: payload is Map && payload['create_template'] == 'Yes');
  } catch (_) {
    return PackageFlags.none;
  }
});
