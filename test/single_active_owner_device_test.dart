import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/services/owner_device_session_service.dart';

void main() {
  group('PR 1 — Single Active Owner Device session logic', () {
    test('unmigrated shop (null/0 serverAuthTime) never displaces owner', () {
      expect(
        OwnerDeviceSessionService.isSessionDisplaced(
          myAuthTimeSec: 1700000100,
          localDeviceId: 'dev_phone_a_000000000001',
          serverAuthTimeSec: null,
          serverDeviceId: '',
        ),
        isFalse,
      );
      expect(
        OwnerDeviceSessionService.isSessionDisplaced(
          myAuthTimeSec: 1700000100,
          localDeviceId: 'dev_phone_a_000000000001',
          serverAuthTimeSec: 0,
          serverDeviceId: '',
        ),
        isFalse,
      );
    });

    test(
      'active phone (same auth_time and same deviceId) is not displaced',
      () {
        expect(
          OwnerDeviceSessionService.isSessionDisplaced(
            myAuthTimeSec: 1700000200,
            localDeviceId: 'dev_phone_b_000000000002',
            serverAuthTimeSec: 1700000200,
            serverDeviceId: 'dev_phone_b_000000000002',
          ),
          isFalse,
        );
      },
    );

    test('older OTP session (myAuthTime < serverAuthTime) is displaced', () {
      expect(
        OwnerDeviceSessionService.isSessionDisplaced(
          myAuthTimeSec: 1700000100,
          localDeviceId: 'dev_phone_a_000000000001',
          serverAuthTimeSec: 1700000200,
          serverDeviceId: 'dev_phone_b_000000000002',
        ),
        isTrue,
      );
    });

    test(
      'equal auth_time never self-displaces on transient deviceId mismatch',
      () {
        expect(
          OwnerDeviceSessionService.isSessionDisplaced(
            myAuthTimeSec: 1700000200,
            localDeviceId: 'dev_phone_a_000000000001',
            serverAuthTimeSec: 1700000200,
            serverDeviceId: 'dev_phone_b_000000000002',
          ),
          isFalse,
        );
      },
    );

    test(
      'device label sanitizer strips control chars and falls back cleanly',
      () {
        expect(
          OwnerDeviceSessionService.sanitizeDeviceLabel(
            '  Samsung\n\tSM-A145F  ',
            isAmharic: true,
          ),
          'Samsung SM-A145F',
        );
        expect(
          OwnerDeviceSessionService.sanitizeDeviceLabel('   ', isAmharic: true),
          'ሌላ ስልክ',
        );
        expect(
          OwnerDeviceSessionService.sanitizeDeviceLabel(
            'A' * 90,
            isAmharic: false,
          ).length,
          60,
        );
      },
    );
  });
}
