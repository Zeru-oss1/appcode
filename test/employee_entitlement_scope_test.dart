import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/services/employee_entitlement_scope.dart';

void main() {
  Map<String, dynamic> accepted() => {
    'status': 'accepted',
    'employeeUid': 'employee',
    'employeePhoneNumber': '+251911111111',
    'ownerUid': 'owner',
    'ownerBusinessId': 'shop',
  };
  EmployeeEntitlementScope? parse(
    Map<String, dynamic>? data, {
    String id = 'invite',
    String phone = '+251911111111',
  }) => EmployeeEntitlementScope.fromConnection(
    connectionId: id,
    data: data,
    authUid: 'employee',
    verifiedPhone: phone,
  );
  test('accepted OTP-matching invitation selects the owner shop', () {
    final scope = parse(accepted())!;
    expect(scope.businessId, 'shop');
    expect(scope.ownerUid, 'owner');
    expect(scope.connectionId, 'invite');
  });
  for (final status in ['pending', 'rejected', 'cancelled', '']) {
    test('$status connection cannot bind', () {
      expect(parse(accepted()..['status'] = status), isNull);
    });
  }
  test('deleted/missing connection fails closed', () {
    expect(parse(null), isNull);
  });
  test('another employee UID cannot bind', () {
    expect(parse(accepted()..['employeeUid'] = 'other'), isNull);
  });
  test('another OTP phone cannot bind', () {
    expect(parse(accepted(), phone: '+251922222222'), isNull);
  });
  test('unverified/empty phone cannot bind', () {
    expect(parse(accepted(), phone: ''), isNull);
  });
  test('old invitation without business pointer cannot bind', () {
    expect(parse(accepted()..remove('ownerBusinessId')), isNull);
  });
  test('malformed business pointer cannot bind', () {
    expect(parse(accepted()..['ownerBusinessId'] = 123), isNull);
    expect(parse(accepted()..['ownerBusinessId'] = 'shops/other'), isNull);
  });
  test('malformed connection ID cannot bind', () {
    expect(parse(accepted(), id: ''), isNull);
    expect(parse(accepted(), id: 'invitations/other'), isNull);
  });
  test('owner UID cannot impersonate its employee', () {
    expect(parse(accepted()..['ownerUid'] = 'employee'), isNull);
  });
}
