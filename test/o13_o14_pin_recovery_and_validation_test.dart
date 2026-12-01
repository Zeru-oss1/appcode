import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/services/pin_service.dart';
import 'package:paybirr/services/profile_fields.dart';

/// O13 / O14: the owner's shop id must never be wiped by an empty or
/// missing server field, and an employee's shop never follows users/{uid}.
void main() {
  group('ProfileFields.businessId', () {
    test('reads unified businessId (what createOwnerBusiness writes)', () {
      expect(
        ProfileFields.businessId({'businessId': 'shopB'}, fallback: 'local'),
        'shopB',
      );
    });

    test('falls back to legacy primaryBusinessId', () {
      expect(
        ProfileFields.businessId({
          'primaryBusinessId': 'shopA',
        }, fallback: 'local'),
        'shopA',
      );
    });

    test('unified businessId wins over legacy primaryBusinessId', () {
      expect(
        ProfileFields.businessId({
          'primaryBusinessId': 'shopA',
          'businessId': 'shopB',
        }, fallback: 'local'),
        'shopB',
      );
    });

    test('missing, empty, blank or non-string fields keep the fallback', () {
      for (final profile in <Map<String, dynamic>?>[
        null,
        {},
        {'primaryBusinessId': ''},
        {'primaryBusinessId': '   ', 'businessId': ''},
        {'primaryBusinessId': 42, 'businessId': null},
      ]) {
        expect(
          ProfileFields.businessId(profile, fallback: 'local'),
          'local',
          reason: '$profile',
        );
      }
    });

    test('trims whitespace', () {
      expect(
        ProfileFields.businessId({
          'primaryBusinessId': ' shopA ',
        }, fallback: ''),
        'shopA',
      );
    });

    test('another account: empty fallback stays empty (fail closed)', () {
      expect(ProfileFields.businessId({}, fallback: ''), '');
    });
  });

  group('ProfileFields.nonEmptyOr', () {
    test('keeps the local shop name when the server has none', () {
      expect(ProfileFields.nonEmptyOr(null, 'Abebe Shop'), 'Abebe Shop');
      expect(ProfileFields.nonEmptyOr('', 'Abebe Shop'), 'Abebe Shop');
      expect(ProfileFields.nonEmptyOr('New Name', 'Abebe Shop'), 'New Name');
    });
  });

  group('ProfileFields.mergeServerProfile (background validation)', () {
    ServerProfileMerge merge(
      Map<String, dynamic> server, {
      String role = 'owner',
      String businessId = 'shopA',
      String businessName = 'Abebe Shop',
    }) => ProfileFields.mergeServerProfile(
      server,
      localRole: role,
      localBusinessId: businessId,
      localBusinessName: businessName,
    );

    test('O13 bug: owner doc without businessId no longer wipes the shop', () {
      final r = merge({'role': 'owner', 'primaryBusinessId': 'shopA'});
      expect(r.businessId, 'shopA');
      expect(r.businessName, 'Abebe Shop');
    });

    test('owner doc with no shop fields at all keeps local values', () {
      final r = merge({'role': 'owner'});
      expect(r.role, 'owner');
      expect(r.businessId, 'shopA');
      expect(r.businessName, 'Abebe Shop');
    });

    test('owner: a real server change is still applied', () {
      final r = merge({
        'role': 'owner',
        'primaryBusinessId': 'shopZ',
        'businessName': 'Z Shop',
      });
      expect(r.businessId, 'shopZ');
      expect(r.businessName, 'Z Shop');
    });

    test('missing server role keeps the local role', () {
      expect(merge({}).role, 'owner');
      expect(merge({'role': ''}, role: 'employee').role, 'employee');
    });

    test('employee: shop never follows users/{uid} (legacy businessId)', () {
      final r = merge(
        {'role': 'employee', 'businessId': 'oldShop', 'businessName': 'Old'},
        role: 'employee',
        businessId: 'shopE',
        businessName: 'E Shop',
      );
      expect(r.businessId, 'shopE');
      expect(r.businessName, 'E Shop');
    });

    test('employee with missing server role is still treated as employee', () {
      final r = merge(
        {'businessId': 'oldShop'},
        role: 'employee',
        businessId: 'shopE',
      );
      expect(r.role, 'employee');
      expect(r.businessId, 'shopE');
    });

    test('pending user: shop fields untouched', () {
      final r = merge(
        {'role': 'pending', 'businessId': 'oldShop'},
        role: 'pending',
        businessId: '',
        businessName: '',
      );
      expect(r.businessId, '');
      expect(r.businessName, '');
    });
  });

  // O14: the "PIN change not yet proven on the server" mark.
  group('PinService server-sync mark', () {
    setUp(() => FlutterSecureStorage.setMockInitialValues({}));

    test('marked for one account only', () async {
      await PinService.markServerSyncPending('uidA');
      expect(await PinService.isServerSyncPending('uidA'), isTrue);
      expect(await PinService.isServerSyncPending('uidB'), isFalse);
      expect(await PinService.isServerSyncPending(''), isFalse);
    });

    test('another account cannot clear it', () async {
      await PinService.markServerSyncPending('uidA');
      await PinService.clearServerSyncPending('uidB');
      expect(await PinService.isServerSyncPending('uidA'), isTrue);
      await PinService.clearServerSyncPending('uidA');
      expect(await PinService.isServerSyncPending('uidA'), isFalse);
    });

    test('deleting the PIN (account switch / reset) drops the mark', () async {
      await PinService.savePin('2580', ownerUid: 'uidA');
      await PinService.markServerSyncPending('uidA');
      await PinService.deletePin();
      expect(await PinService.isServerSyncPending('uidA'), isFalse);
    });

    test('saving a new PIN alone does not clear the mark', () async {
      await PinService.markServerSyncPending('uidA');
      await PinService.savePin('2580', ownerUid: 'uidA');
      expect(await PinService.isServerSyncPending('uidA'), isTrue);
    });
  });
}
