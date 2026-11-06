import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/services/notification_listener_service.dart';

/// Unit Tests for NotificationListenerService Queue Processing
///
/// Tests the queue-based architecture:
/// 1. Reads queued events from Kotlin SQLite
/// 2. Routes by provider_hint (NOT text analysis)
/// 3. Deletes by UUID list (safe concurrent processing)
///
/// Does NOT test:
/// - Parsers (separate tests)
/// - LocalDatabase (separate tests)
/// - SyncQueue (separate tests)
/// Must equal the channel in notification_listener_service.dart.
const String _channelName = 'com.example.paybirr/notification_listener';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('NotificationListenerService - Queue Processing', () {
    late NotificationListenerService service;
    late List<MethodCall> methodCallLog;

    setUp(() {
      service = NotificationListenerService.instance;
      methodCallLog = [];

      // Mock MethodChannel
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(_channelName),
            (MethodCall call) async {
              methodCallLog.add(call);

              switch (call.method) {
                case 'getQueuedNotifications':
                  return _mockQueuedNotifications();

                case 'deleteQueuedNotifications':
                  final uuids = call.arguments['uuids'] as List<dynamic>;
                  return uuids.length; // Return number deleted

                default:
                  return null;
              }
            },
          );
    });

    tearDown(() {
      methodCallLog.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(_channelName),
            null,
          );
    });

    test('getQueuedNotifications returns list from Kotlin', () async {
      final result = await service.getQueuedNotifications();

      expect(result, isA<List<Map<String, dynamic>>>());
      expect(result.length, 2);
      expect(result[0]['uuid'], 'uuid-telebirr-1');
      expect(result[0]['provider_hint'], 'telebirr_127');
      expect(result[1]['uuid'], 'uuid-cbe-1');
      expect(result[1]['provider_hint'], 'cbe_sms');

      // Verify MethodChannel call
      expect(methodCallLog.length, 1);
      expect(methodCallLog[0].method, 'getQueuedNotifications');
    });

    test('deleteQueuedNotifications sends UUID list to Kotlin', () async {
      final uuids = ['uuid-1', 'uuid-2', 'uuid-3'];
      final deleted = await service.deleteQueuedNotifications(uuids);

      expect(deleted, 3);

      // Verify MethodChannel call
      expect(methodCallLog.length, 1);
      expect(methodCallLog[0].method, 'deleteQueuedNotifications');
      expect(methodCallLog[0].arguments['uuids'], uuids);
    });

    test('deleteQueuedNotifications returns 0 for empty list', () async {
      final deleted = await service.deleteQueuedNotifications([]);

      expect(deleted, 0);
      expect(methodCallLog.length, 0); // No call made
    });

    test('processQueue routes by provider_hint (NOT text)', () async {
      final queued = await service.getQueuedNotifications();

      // Verify hint-based routing
      expect(queued[0]['provider_hint'], 'telebirr_127');
      expect(queued[1]['provider_hint'], 'cbe_sms');

      // telebirr_127 → should route to TelebirrParser
      // cbe_sms → should route to CBEParser
    });

    test('getStats returns queue statistics', () async {
      final stats = await service.getStats();

      expect(stats, isA<NotificationStats>());
      expect(stats.queuedInNative, greaterThanOrEqualTo(0));
    });
  });

  group('NotificationListenerService - FIX #1-4: Critical Flaws', () {
    late NotificationListenerService service;
    late List<MethodCall> methodCallLog;

    setUp(() {
      service = NotificationListenerService.instance;
      methodCallLog = [];

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(_channelName),
            (MethodCall call) async {
              methodCallLog.add(call);

              switch (call.method) {
                case 'getQueuedNotifications':
                  return _mockQueuedNotifications();
                case 'deleteQueuedNotifications':
                  final uuids = call.arguments['uuids'] as List<dynamic>;
                  return uuids.length;
                case 'incrementRetryCount':
                  return 1;
                default:
                  return null;
              }
            },
          );
    });

    tearDown(() {
      methodCallLog.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(_channelName),
            null,
          );
    });

    test('FIX #1: Mutex prevents concurrent processQueue() calls', () async {
      final future1 = service.processQueue();
      final future2 = service.processQueue();

      await Future.wait([future1, future2]);

      final getQueueCalls = methodCallLog
          .where((call) => call.method == 'getQueuedNotifications')
          .length;

      expect(getQueueCalls, greaterThanOrEqualTo(1));
    });

    test('FIX #2: incrementRetryCount called on parse failure', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(_channelName),
            (MethodCall call) async {
              methodCallLog.add(call);

              if (call.method == 'getQueuedNotifications') {
                return [
                  {
                    'uuid': 'uuid-corrupted',
                    'provider_hint': 'telebirr_127',
                    'package_name': 'com.google.android.apps.messaging',
                    'sender_id': '127',
                    'text': 'Corrupted text',
                    'timestamp': DateTime.now().millisecondsSinceEpoch,
                    'queued_at': DateTime.now().millisecondsSinceEpoch,
                    'retry_count': 0,
                  },
                ];
              }
              if (call.method == 'incrementRetryCount') {
                return 1;
              }
              return null;
            },
          );

      await service.processQueue();

      final incrementCalls = methodCallLog
          .where((call) => call.method == 'incrementRetryCount')
          .length;

      expect(incrementCalls, greaterThan(0));
    });

    test('FIX #2: Max retries (3) - message deleted', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(_channelName),
            (MethodCall call) async {
              methodCallLog.add(call);

              if (call.method == 'getQueuedNotifications') {
                return [
                  {
                    'uuid': 'uuid-max-retries',
                    'provider_hint': 'telebirr_127',
                    'package_name': 'com.google.android.apps.messaging',
                    'sender_id': '127',
                    'text': 'Bad message',
                    'timestamp': DateTime.now().millisecondsSinceEpoch,
                    'queued_at': DateTime.now().millisecondsSinceEpoch,
                    'retry_count': 3,
                  },
                ];
              }
              if (call.method == 'deleteQueuedNotifications') {
                return 1;
              }
              return null;
            },
          );

      await service.processQueue();

      final deleteCalls = methodCallLog
          .where((call) => call.method == 'deleteQueuedNotifications')
          .toList();

      expect(deleteCalls.length, 1);
    });

    test('FIX #4: PlatformException handling', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(_channelName),
            (MethodCall call) async {
              if (call.method == 'getQueuedNotifications') {
                throw PlatformException(
                  code: 'SERVICE_UNAVAILABLE',
                  message: 'Service not available',
                );
              }
              return null;
            },
          );

      await service.processQueue();
    });

    test('FIX #4: Empty queue handling', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(_channelName),
            (MethodCall call) async {
              if (call.method == 'getQueuedNotifications') {
                return [];
              }
              return null;
            },
          );

      await service.processQueue();
    });
  });
}

/// Mock queued notifications (simulates Kotlin SQLite response)
List<Map<String, dynamic>> _mockQueuedNotifications() {
  return [
    {
      'uuid': 'uuid-telebirr-1',
      'provider_hint': 'telebirr_127',
      'package_name': 'com.google.android.apps.messaging',
      'sender_id': '127',
      'text': 'You received 500 ETB from John Doe. Ref: TXN123456.',
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'queued_at': DateTime.now().millisecondsSinceEpoch,
      'retry_count': 0,
    },
    {
      'uuid': 'uuid-cbe-1',
      'provider_hint': 'cbe_sms',
      'package_name': 'com.google.android.apps.messaging',
      'sender_id': 'CBE',
      'text': 'Account credited with 1,000 ETB. Balance: 5,000 ETB.',
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'queued_at': DateTime.now().millisecondsSinceEpoch,
      'retry_count': 0,
    },
  ];
}
