// Step 7 review fixes (O3 / O6 / O7 / O8): the pure decisions behind the
// owner's pause, cancel, remove and label edits — no Firebase needed.
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/owner_screens/widgets/employees/connection_change_text.dart';
import 'package:paybirr/owner_screens/widgets/employees/employee_field_limits.dart';
import 'package:paybirr/services/firebase_service.dart';

const _clear = Object();

Map<String, dynamic> _conn({
  String status = 'accepted',
  bool? paused,
  String owner = 'owner1',
  String shop = 'shop1',
}) => {
  'status': status,
  'ownerUid': owner,
  'ownerBusinessId': shop,
  'isPaused': ?paused,
};

ConnectionChange? _refusal(
  Map<String, dynamic>? data, {
  required bool paused,
  String owner = 'owner1',
  String shop = 'shop1',
}) => FirebaseService.pauseWriteRefusal(
  data,
  ownerUid: owner,
  shopId: shop,
  paused: paused,
);

void main() {
  group('pause write decision (inside the transaction)', () {
    test('a running accepted employee can be paused, a paused one resumed', () {
      expect(_refusal(_conn(), paused: true), isNull);
      expect(_refusal(_conn(paused: false), paused: true), isNull);
      expect(_refusal(_conn(paused: true), paused: false), isNull);
    });

    test('already at the asked value: state changed, nothing written', () {
      expect(_refusal(_conn(paused: true), paused: true),
          ConnectionChange.stateChanged);
      expect(_refusal(_conn(), paused: false), ConnectionChange.stateChanged);
    });

    test('a legacy null / junk value blocks the employee (rules): the owner can resume it', () {
      for (final junk in <Object?>[null, 'false', 0]) {
        final data = {..._conn(), 'isPaused': junk};
        expect(_refusal(data, paused: false), isNull);
        expect(_refusal(data, paused: true), ConnectionChange.stateChanged);
      }
    });

    test('not accepted any more: state changed', () {
      for (final status in ['removed', 'pending', 'cancelled', 'rejected']) {
        expect(_refusal(_conn(status: status), paused: true),
            ConnectionChange.stateChanged);
      }
      expect(_refusal(null, paused: true), ConnectionChange.stateChanged);
    });

    test('another owner or another shop is refused, not a state change', () {
      expect(_refusal(_conn(owner: 'other'), paused: true),
          ConnectionChange.notSaved);
      expect(_refusal(_conn(shop: 'shop2'), paused: true),
          ConnectionChange.notSaved);
      expect(_refusal({'status': 'accepted'}, paused: true),
          ConnectionChange.notSaved);
    });
  });

  group('owner-facing text per outcome', () {
    const notSavedEn = 'Not saved — check your internet and try again';
    const unknownEn =
        "Could not confirm the change was saved. When the internet is back, check the employee's status.";
    const changedEn = "The employee's status has changed — check the list.";

    test('English', () {
      String t(EmployeeRowAction a, ConnectionChange c) =>
          connectionChangeText(a, c, isAmharic: false);
      expect(t(EmployeeRowAction.pause, ConnectionChange.saved), 'Employee paused');
      expect(t(EmployeeRowAction.resume, ConnectionChange.saved), 'Employee resumed');
      expect(t(EmployeeRowAction.cancel, ConnectionChange.saved), 'Invitation cancelled');
      expect(t(EmployeeRowAction.remove, ConnectionChange.saved), 'Employee removed');
      for (final a in EmployeeRowAction.values) {
        expect(t(a, ConnectionChange.notSaved), notSavedEn);
        expect(t(a, ConnectionChange.unknown), unknownEn);
        expect(t(a, ConnectionChange.stateChanged), changedEn);
      }
    });

    test('Amharic', () {
      String t(ConnectionChange c) =>
          connectionChangeText(EmployeeRowAction.pause, c, isAmharic: true);
      expect(t(ConnectionChange.saved), 'ሰራተኛው ለጊዜው ቆሟል');
      expect(
        t(ConnectionChange.notSaved),
        'አልተቀመጠም — ኢንተርኔትዎን አረጋግጠው እንደገና ይሞክሩ',
      );
      expect(
        t(ConnectionChange.unknown),
        'ለውጡ መቀመጡን ማረጋገጥ አልተቻለም። ኢንተርኔት ሲመለስ የሰራተኛውን ሁኔታ ይመልከቱ',
      );
      expect(
        t(ConnectionChange.stateChanged),
        'የሰራተኛው ሁኔታ ተቀይሯል — ዝርዝሩን ይመልከቱ',
      );
    });
  });

  group('label length rule', () {
    test('one rule: UTF-16 length, never below the code point count', () {
      expect(employeeLabelLength('abc'), 3);
      expect(employeeLabelLength('አበበ'), 3); // BMP: all units coincide
      expect(employeeLabelLength('😀'), 2);
      expect(employeeLabelLength('😀' * 20), 40);
    });

    test('boundary: 40 name / 30 role fit, one more does not', () {
      expect(employeeLabelFits('a' * 40, kEmployeeNameMaxLength), isTrue);
      expect(employeeLabelFits('a' * 41, kEmployeeNameMaxLength), isFalse);
      expect(employeeLabelFits('አ' * 30, kEmployeeRoleMaxLength), isTrue);
      expect(employeeLabelFits('አ' * 31, kEmployeeRoleMaxLength), isFalse);
    });

    test('emoji: 20 fit a name, 21 do not, even though 21 < 40 code points', () {
      expect(employeeLabelFits('😀' * 20, kEmployeeNameMaxLength), isTrue);
      expect(employeeLabelFits('😀' * 21, kEmployeeNameMaxLength), isFalse);
      expect(employeeLabelFits('😀' * 15, kEmployeeRoleMaxLength), isTrue);
      expect(employeeLabelFits('😀' * 16, kEmployeeRoleMaxLength), isFalse);
    });
  });

  group('name / role edit: only what changed is written', () {
    EmployeeLabelChanges edit({
      String storedName = 'Abebe',
      String storedRole = 'Cashier',
      String? name,
      String? role,
    }) => EmployeeLabelChanges.compare(
      storedName: storedName,
      storedRole: storedRole,
      newName: name ?? storedName,
      newRole: role ?? storedRole,
    );

    test('no change (also only spaces around) writes nothing', () {
      final c = edit(name: ' Abebe ', role: 'Cashier  ');
      expect(c.hasChanges, isFalse);
      expect(c.isValid, isTrue);
      expect(c.toUpdates(clearMarker: _clear), isEmpty);
    });

    test('role-only edit writes only role and leaves a legacy 60-char name', () {
      final legacy = 'L' * 60;
      final c = edit(storedName: legacy, role: 'Manager');
      expect(c.isValid, isTrue);
      expect(c.nameChanged, isFalse);
      expect(c.toUpdates(clearMarker: _clear), {'role': 'Manager'});
    });

    test('name-only edit writes only the name', () {
      final c = edit(name: 'Abebe K', storedRole: 'L' * 60);
      expect(c.isValid, isTrue);
      expect(c.toUpdates(clearMarker: _clear), {'employeeDisplayName': 'Abebe K'});
    });

    test('an emptied role is the delete marker, never an empty string', () {
      final c = edit(role: '   ');
      expect(c.toUpdates(clearMarker: _clear), {'role': _clear});
      // A role that was never there and stays empty is not a change.
      expect(edit(storedRole: '', role: '').hasChanges, isFalse);
    });

    test('a changed name over 40 is invalid, nothing is cut', () {
      final c = edit(name: 'a' * 41);
      expect(c.nameTooLong, isTrue);
      expect(c.isValid, isFalse);
      expect(c.name, 'a' * 41);
    });

    test('a changed role over 30 is invalid', () {
      expect(edit(role: 'r' * 31).roleTooLong, isTrue);
      expect(edit(role: 'r' * 30).isValid, isTrue);
    });

    test('an unchanged over-limit legacy value does not block the other field', () {
      final c = edit(storedName: 'L' * 60, storedRole: 'R' * 45, role: 'Cashier');
      expect(c.nameTooLong, isFalse);
      expect(c.isValid, isTrue);
      expect(c.toUpdates(clearMarker: _clear), {'role': 'Cashier'});
    });

    test('shortening a legacy value still over the limit is refused', () {
      final c = edit(storedName: 'L' * 60, name: 'L' * 50);
      expect(c.nameTooLong, isTrue);
      expect(c.isValid, isFalse);
    });

    test('a changed name must not be empty; an untouched empty one may stay', () {
      expect(edit(name: '  ').nameEmpty, isTrue);
      final c = edit(storedName: '', role: 'Cashier2');
      expect(c.nameEmpty, isFalse);
      expect(c.isValid, isTrue);
    });
  });
}
