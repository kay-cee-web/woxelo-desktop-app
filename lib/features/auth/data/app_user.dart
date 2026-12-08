/// The signed-in account, as GET /user returns it.
///
/// Only the fields the app reads are typed; everything else stays in [raw] so
/// later screens can reach it without a model change.
class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    this.profilePic,
    this.packageId,
    this.packageName,
    this.numTokens,
    this.raw = const {},
  });

  final int? id;
  final String name;
  final String email;
  final String? profilePic;
  final int? packageId;
  final String? packageName;
  final num? numTokens;
  final Map<String, dynamic> raw;

  /// Read under three spellings, as planGate.js does: /login, /user and the
  /// social routes are separate serialisers.
  bool get hasPackageId => packageId != null;

  factory AppUser.fromJson(Map<String, dynamic> json) {
    final pkg = json['package'];
    return AppUser(
      id: _int(json['id']),
      name: (json['name'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      profilePic: _str(json['profile_pic']),
      packageId: _int(json['package_id'] ?? json['packageId'] ?? (pkg is Map ? pkg['id'] : null)),
      packageName: _str(json['package_name']),
      numTokens: _num(json['num_tokens']),
      raw: json,
    );
  }

  static String? _str(Object? v) {
    final s = v?.toString().trim();
    return (s == null || s.isEmpty) ? null : s;
  }

  static int? _int(Object? v) => v == null || v == '' ? null : int.tryParse('$v');
  static num? _num(Object? v) => v == null || v == '' ? null : num.tryParse('$v');
}
