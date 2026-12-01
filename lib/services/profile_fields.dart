/// O13 / O14: reads role and shop fields from a `users/{uid}` map.
///
/// Pure Dart (no Firebase) so the rules below are unit-testable.
/// Invariant: a known local value is never replaced by a missing or empty
/// server value — an empty `businessId` silently stops the owner's
/// dashboard and capture scope.
class ProfileFields {
  ProfileFields._();

  static String _text(Object? value) => value is String ? value.trim() : '';

  /// `createOwnerBusiness` writes unified `businessId`; older docs may still
  /// hold `primaryBusinessId`. Neither present → [fallback].
  static String businessId(
    Map<String, dynamic>? profile, {
    required String fallback,
  }) {
    final current = _text(profile?['businessId']);
    if (current.isNotEmpty) return current;
    final legacyPrimary = _text(profile?['primaryBusinessId']);
    if (legacyPrimary.isNotEmpty) return legacyPrimary;
    return fallback;
  }

  /// [value] when it is a non-empty string, otherwise [fallback].
  static String nonEmptyOr(Object? value, String fallback) {
    final text = _text(value);
    return text.isNotEmpty ? text : fallback;
  }

  /// Background validation after PIN unlock: what the local session should
  /// hold once the server profile is read.
  ///
  /// - Missing server role keeps the local role.
  /// - Shop fields follow the server only for an owner. An employee's shop
  ///   lives on the accepted invitation; a pending user has no shop.
  /// Owner 2026-11-07: one number = one role. Returns the server role when
  /// this phone runs a final role (owner/employee) the server does not hold,
  /// else null. Such a session must be ended, never switched silently.
  static String? roleConflict(String localRole, String? serverRole) {
    const finalRoles = {'owner', 'employee'};
    if (!finalRoles.contains(localRole)) return null;
    if (serverRole == null || !finalRoles.contains(serverRole)) return null;
    return serverRole == localRole ? null : serverRole;
  }

  static ServerProfileMerge mergeServerProfile(
    Map<String, dynamic> server, {
    required String localRole,
    required String localBusinessId,
    required String localBusinessName,
  }) {
    final role = nonEmptyOr(server['role'], localRole);
    if (role != 'owner') {
      return ServerProfileMerge(
        role: role,
        businessId: localBusinessId,
        businessName: localBusinessName,
      );
    }
    return ServerProfileMerge(
      role: role,
      businessId: businessId(server, fallback: localBusinessId),
      businessName: nonEmptyOr(server['businessName'], localBusinessName),
    );
  }
}

class ServerProfileMerge {
  const ServerProfileMerge({
    required this.role,
    required this.businessId,
    required this.businessName,
  });

  final String role;
  final String businessId;
  final String businessName;
}
