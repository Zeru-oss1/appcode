/// An accepted connection is a scope selector, never a Premium grant.
class EmployeeEntitlementScope {
  final String connectionId;
  final String businessId;
  final String ownerUid;
  const EmployeeEntitlementScope._(
    this.connectionId,
    this.businessId,
    this.ownerUid,
  );

  static EmployeeEntitlementScope? fromConnection({
    required String connectionId,
    required Map<String, dynamic>? data,
    required String authUid,
    required String verifiedPhone,
  }) {
    String text(String key) =>
        data?[key] is String ? (data![key] as String).trim() : '';
    bool validId(String value) => value.isNotEmpty && !value.contains('/');
    final businessId = text('ownerBusinessId');
    final ownerUid = text('ownerUid');
    if (!validId(connectionId) ||
        !validId(authUid) ||
        verifiedPhone.isEmpty ||
        text('status') != 'accepted' ||
        text('employeeUid') != authUid ||
        text('employeePhoneNumber') != verifiedPhone ||
        !validId(businessId) ||
        !validId(ownerUid) ||
        ownerUid == authUid) {
      return null;
    }
    return EmployeeEntitlementScope._(connectionId, businessId, ownerUid);
  }
}

/// O131: what a pull-to-refresh on the employee Home still asks the server.
/// The pending-request query always runs (the pull is the employee's "show
/// me what is really there"); these three are asked only when needed.
class EmployeePullPlan {
  /// Ask the server "is my invitation still accepted?".
  final bool checkConnection;

  /// Read the accepted invitation again (owner name / phone / shop id).
  final bool readInvitation;

  /// Ask for server time (a forced sign-in token refresh).
  final bool syncClock;

  const EmployeePullPlan({
    required this.checkConnection,
    required this.readInvitation,
    required this.syncClock,
  });
}

/// [scopeLive] = the invitation listener is attached (a removal is told by
/// it at once, without a read). [invitationKnown] = the invitation was
/// already read in this session for this user. [clockTrusted] = server time
/// is already known. Without a live listener everything is asked as before.
EmployeePullPlan employeePullPlan({
  required bool scopeLive,
  required bool invitationKnown,
  required bool clockTrusted,
}) {
  return EmployeePullPlan(
    checkConnection: !scopeLive,
    readInvitation: !(scopeLive && invitationKnown),
    syncClock: !clockTrusted,
  );
}
