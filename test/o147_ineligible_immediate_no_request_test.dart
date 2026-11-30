import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:paybirr/owner_screens/widgets/messages/message_card.dart';
import 'package:paybirr/services/owner_local_ledger_service.dart';

const _channel = MethodChannel('com.example.paybirr/notification_listener');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final service = OwnerLocalLedgerService();
  var rows = <Map<String, Object?>>[];

  Map<String, Object?> payment(
    int minor, {
    bool old = false,
    String? match = 'ineligible',
  }) => {
    'id': 'o147-$minor-${match ?? "null"}-${old ? "old" : "new"}',
    'amount_minor': minor,
    'created_at': DateTime.now()
        .subtract(
          old ? const Duration(minutes: 4) : const Duration(seconds: 20),
        )
        .millisecondsSinceEpoch,
    'provider_id': 'telebirr',
    'match_status': match,
    'sender_name': 'Test payer',
    'transaction_id': 'REF147TEST',
  };

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    rows = [];
    OwnerLocalLedgerService.ignoredIds.clear();
    await OwnerLocalLedgerService.setEmployees('test-shop', [
      {'id': 'e1', 'name': 'Test employee', 'status': 'accepted'},
    ]);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          if (call.method == 'getOwnerIncoming') return rows;
          throw StateError('Unexpected call: ${call.method}');
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
    OwnerLocalLedgerService.clearEmployeeNames();
    OwnerLocalLedgerService.ignoredIds.clear();
  });

  group('O147: <10 ETB and >50,000 ETB / ineligible go straight to noRequest', () {
    for (final old in [false, true]) {
      test('below 10 ETB is immediately noRequest (old=$old)', () async {
        rows = [
          payment(500, old: old, match: 'ineligible'),
          payment(999, old: old, match: null),
        ];
        final projected = await service.recentIncoming();
        expect(projected, hasLength(2));
        for (final row in projected) {
          expect(row['personalIncome'], isFalse);
          expect(row['ownerState'], 'noRequest');
          expect(row['canSkip'], isFalse);
          // O147 (owner phone test): plain «ያልተጋራ» for <10 ETB.
          expect(row['stateLabelAm'], 'ያልተጋራ');
          expect(row['stateLabelEn'], 'Not shared');
          expect(agoLabel(row, false), isNull);
        }
        expect(
          OwnerLocalLedgerService.nextCheckingFlip(projected, DateTime.now()),
          isNull,
        );
      });
    }

    test('above 50,000 ETB shows plain «ያልተጋራ» at once', () async {
      rows = [
        payment(5000001, match: 'ineligible'),
        payment(30000000, match: null),
      ];
      final projected = await service.recentIncoming();
      expect(projected, hasLength(2));
      for (final row in projected) {
        expect(row['ownerState'], 'noRequest');
        expect(row['canSkip'], isFalse);
        expect(row['stateLabelAm'], 'ያልተጋራ');
        expect(row['stateLabelEn'], 'Not shared');
      }
    });

    test('10–50,000 ETB with no request keeps "no request found"', () async {
      rows = [
        payment(1000, old: true, match: 'none'),
        payment(5000000, old: true, match: 'none'),
      ];
      for (final row in await service.recentIncoming()) {
        expect(row['ownerState'], 'noRequest');
        expect(row['stateLabelAm'], 'ያልተጋራ · ጥያቄ ያልተገኘለት');
        expect(row['stateLabelEn'], 'Not shared · no request found');
      }
    });

    test('below 10 ETB suspect/conflict keeps review warning (O104 guard)', () async {
      rows = [
        payment(500, match: 'suspect'),
        payment(999, match: 'conflict'),
      ];
      for (final row in await service.recentIncoming()) {
        expect(row['ownerState'], 'review');
        expect(row['stateLabelAm'], '⚠️ ግምገማ የሚፈልግ');
        expect(row['canSkip'], isFalse);
      }
    });

    test('above 50,000 ETB suspect/conflict keeps review warning (O104 guard)',
        () async {
      rows = [
        payment(5000001, match: 'suspect'),
        payment(30000000, match: 'conflict'),
      ];
      for (final row in await service.recentIncoming()) {
        expect(row['ownerState'], 'review');
        expect(row['stateLabelAm'], '⚠️ ግምገማ የሚፈልግ');
        expect(row['canSkip'], isFalse);
      }
    });

    test('exactly 10.00 ETB (1000 minor) still enters checking normally', () async {
      rows = [payment(1000, old: false, match: 'none')];
      final row = (await service.recentIncoming()).single;
      expect(row['ownerState'], 'checking');
      expect(row['canSkip'], isTrue);
      expect(row['stateLabelAm'], 'ጥያቄ በመፈተሽ ላይ…');
    });

    test('totalsFromGroups counts young ineligible rows as noRequest, not waiting', () {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final totals = OwnerLocalLedgerService.totalsFromGroups([
        {
          'match_status': 'ineligible',
          'offer_state': null,
          'young': 1,
          'item_count': 2,
          'sum_minor': 5000500,
          'earliest_capture_ms': nowMs,
        },
      ]);
      expect(totals.noRequestCount, 2);
      expect(totals.waitingCount, 0);
      expect(totals.totalCount, 2);
      expect(totals.totalMinor, 5000500);
      expect(totals.nextCheckingChange, isNull);
    });
  });
}
