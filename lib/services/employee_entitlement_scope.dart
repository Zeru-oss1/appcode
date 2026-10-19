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
