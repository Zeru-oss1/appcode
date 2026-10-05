import 'dart:async';
import 'package:flutter/services.dart';
import 'local_database.dart';
import 'sync_queue_service.dart';
import 'app_session.dart';
import 'owner_local_ledger_service.dart';
import 'payment_parser/parsers/telebirr_parser.dart';
import 'payment_parser/parsers/cbe_parser.dart';
import 'payment_parser/models/parsed_payment_notification.dart';
import 'payment_parser/models/parse_status.dart';

/// Flutter NotificationListener Service - QUEUE-BASED ARCHITECTURE
///
/// ARCHITECTURE OVERHAUL:
/// ```
/// Kotlin Native (Offline-capable)
///   ↓ Filter by Sender ID + Micro-filter
///   ↓ Queue to SQLite (with UUID)
/// Flutter Engine Wakes Up
///   ↓ Read queue via MethodChannel
/// Flutter NotificationListenerService
///   ↓ Hint-based routing (NO content analysis)
/// TelebirrParser / CbeParser
///   ↓ Validate + Parse
/// LocalDatabase.savePaymentEvent()
///   ↓ Delete from queue by UUID
/// SyncQueueService.syncPendingEvents()
/// ```
///
/// KEY CHANGES:
/// - Reads from native SQLite queue (not direct MethodChannel)
/// - Hint-based routing (providerHint from Kotlin)
/// - UUID-based deletion (safe concurrent processing)
/// - NO content-based provider detection in Dart
///
/// MethodChannel Protocol:
/// - Channel: 'paybirr/notifications'
/// - Methods:
///   - 'getQueuedNotifications' → List<Map>
///   - 'deleteQueuedNotifications' (uuids: List<String>) → int
///   - 'onQueueUpdated' ← Callback from Kotlin
///
/// Privacy:
/// - localRawPayload stored locally only (NOT sent to Firestore)
/// - Rule 9: No raw SMS in cloud
///
/// Constraints:
/// - NO duplicate payment records (idempotent via referenceId)
/// - NO payment data loss (LocalDatabase crash-safe)
/// - NO breaking existing LocalDatabase/SyncQueue APIs
class NotificationListenerService {
  static NotificationListenerService? _instance;
  static NotificationListenerService get instance {
    _instance ??= NotificationListenerService._();
    return _instance!;
  }

  NotificationListenerService._();

  // MethodChannel for communication with Android
  static const MethodChannel _channel = MethodChannel(
    'com.example.paybirr/notification_listener',
  );

  // Parsers (lazy-initialized)
  TelebirrParser? _telebirrParser;
  CbeParser? _cbeParser;

  // Notification handler callback (for testing/debugging)
  Function(ParsedPaymentNotification)? onNotificationParsed;

  // Mutex lock for strict concurrency control (FIX #1: Race condition)
  final _processingMutex = _Mutex();

  /// Initialize notification listener
  ///
  /// Sets up MethodChannel handler and processes any queued events
  /// Must be called early in app lifecycle (e.g., main.dart)
  Future<void> initialize() async {
    _channel.setMethodCallHandler(_handleMethodCall);

    // Initialize parsers
    _telebirrParser = TelebirrParser();
    _cbeParser = CbeParser();

    // Process any queued events from previous sessions
    // (e.g., notifications received while Flutter was killed)
    await processQueue();
  }

  /// Handle method calls from Android native layer
  Future<dynamic> _handleMethodCall(MethodCall call) async {
    if (call.method == 'onLocalLedgerChanged') {
      OwnerLocalLedgerService.notifyChanged();
      return null;
    }

    if (call.method == 'onQueueUpdated') {
      // New event queued by Kotlin - process queue
      await processQueue();
      return null;
    }

    throw PlatformException(
      code: 'METHOD_NOT_IMPLEMENTED',
      message: 'Method ${call.method} not implemented',
    );
  }

  /// Process queued notifications from native SQLite
  ///
  /// CONCURRENCY-SAFE with Mutex Lock (FIX #1)
  /// - Multiple onQueueUpdated callbacks won't cause duplicate processing
  /// - Uses strict mutex lock (not just boolean flag)
  ///
  /// DEAD-LETTER QUEUE (FIX #2)
  /// - Failed messages marked after 3 retry attempts
  /// - Prevents poison pill messages from blocking queue forever
  ///
  /// DEFENSE-IN-DEPTH (FIX #3)
  /// - Parsers run full structural validation (not blind trust of hint)
  /// - Invalid structure → rejected even if hint matches
  ///
  /// Strategy:
  /// 1. Acquire mutex lock (block concurrent calls)
  /// 2. Read all queued events from Kotlin
  /// 3. For each event:
  ///    a. Check retry count (max 3 attempts)
  ///    b. Route by provider_hint
  ///    c. Parser validates structure (defense-in-depth)
  ///    d. Save if valid
  ///    e. Mark for deletion (success OR max retries)
  /// 4. Delete processed events by UUID list
  /// 5. Trigger Firestore sync
  /// 6. Release mutex lock
  Future<void> processQueue() async {
    // FIX #1: Strict Mutex Lock (not just boolean check)
    // Prevents race condition when two onQueueUpdated fire back-to-back
    await _processingMutex.acquire();

    try {
      print('🔒 Queue processing lock acquired');

      // Get queued events from Kotlin
      final List<Map<String, dynamic>> queued = await getQueuedNotifications();

      if (queued.isEmpty) {
        print('📭 Queue empty');
        return;
      }

      print('📥 Processing ${queued.length} queued events');

      final List<String> processedUuids = [];

      for (final event in queued) {
        try {
          final String uuid = event['uuid'] as String;
          final String providerHint = event['provider_hint'] as String;
          final String text = event['text'] as String;
          final int? timestamp = event['timestamp'] as int?;

          // FIX #2: Dead-Letter Queue - Check retry count
          final int retryCount = event['retry_count'] as int? ?? 0;

          if (retryCount >= 3) {
            print(
              '💀 Max retries reached (uuid: $uuid) - moving to dead-letter',
            );
            // Mark as permanently failed, delete from queue
            processedUuids.add(uuid);
            continue;
          }

          final DateTime? notificationReceivedAt = timestamp != null
              ? DateTime.fromMillisecondsSinceEpoch(timestamp)
              : null;

          // Route by hint
          final parser = _selectParserByHint(providerHint);

          if (parser == null) {
            print('⚠️ Unknown provider hint: $providerHint (uuid: $uuid)');
            // Increment retry count in Kotlin (will be deleted after 3 tries)
            await _incrementRetryCount(uuid);
            continue;
          }

          // FIX #3: Defense-in-Depth - Parser runs full validation
          // Do NOT blindly trust Kotlin hint
          final ParsedPaymentNotification parsed = parser.parse(
            text,
            notificationReceivedAt: notificationReceivedAt,
          );

          // Debug callback
          onNotificationParsed?.call(parsed);

          // Outgoing transfer (money the owner's phone SENT, not received)
          // This is a deterministic rejection - retrying will never change
          // the outcome, so delete immediately instead of wasting retries.
          if (parsed.status == ParseStatus.notIncomingPayment) {
            print('➡️ Ignoring outgoing transaction (uuid: $uuid)');
            processedUuids.add(uuid);
            continue;
          }

          // STRICT VALIDATION: Check parse status
          if (parsed.status != ParseStatus.parsed) {
            print('⚠️ Parse failed: ${parsed.status.name} (uuid: $uuid)');
            // Increment retry (parser rejected structure)
            await _incrementRetryCount(uuid);
            continue;
          }

          // STRICT VALIDATION: Sender name required
          if (parsed.senderName == null || parsed.senderName!.isEmpty) {
            print('⚠️ Missing sender name (uuid: $uuid)');
            await _incrementRetryCount(uuid);
            continue;
          }

          // STRICT VALIDATION: Amount required and positive
          if (parsed.amountMinor == null || parsed.amountMinor! <= 0) {
            print('⚠️ Invalid amount (uuid: $uuid)');
            await _incrementRetryCount(uuid);
            continue;
          }

          // STRICT VALIDATION: Amount limit (Rule 8: max 50K ETB)
          const int maxAmountMinor = 5000000; // 50,000 ETB
          if (parsed.amountMinor! > maxAmountMinor) {
            print('⚠️ Amount exceeds limit (uuid: $uuid)');
            // Permanent rejection (not a retry-able error)
            processedUuids.add(uuid);
            continue;
          }

          // STRICT VALIDATION: Reference ID required (for idempotency)
          if (parsed.referenceId == null || parsed.referenceId!.isEmpty) {
            print('⚠️ Missing reference ID (uuid: $uuid)');
            await _incrementRetryCount(uuid);
            continue;
          }

          // Save to local database (V2 with security columns)
          // FOREGROUND handler: Use session data or fail closed
          final businessId = AppSession.businessId;
          final authUid =
              AppSession.authUid; // ✅ Using Firebase UID (primary identifier)
          final userRole = AppSession.role;

          // SECURITY: If session data missing, reject (fail closed)
          if (businessId.isEmpty || authUid.isEmpty || userRole.isEmpty) {
            print('⚠️ Missing session data - rejecting (uuid: $uuid)');
            await _incrementRetryCount(uuid);
            continue;
          }

          // SECURITY: Only OWNER can save PaymentEvents
          if (userRole != 'owner') {
            print('⚠️ Not owner role - rejecting (uuid: $uuid)');
            processedUuids.add(uuid); // Permanent rejection
            continue;
          }

          final bool saved = await LocalDatabase.savePaymentEvent(
            parsed,
            businessId: businessId,
            authUid: authUid,
            userRole: userRole,
          );

          if (saved) {
            print(
              '✅ Saved: ${parsed.providerId} ${parsed.amountMinor} (uuid: $uuid)',
            );
          } else {
            print('⚠️ Failed to save (uuid: $uuid) - likely duplicate');
          }

          // Mark as processed (delete from queue)
          processedUuids.add(uuid);
        } catch (e, stackTrace) {
          print('❌ Error processing event: $e');
          print(stackTrace);

          // Add UUID to deletion list after max retries
          final String? uuid = event['uuid'] as String?;
          if (uuid != null) {
            final int retryCount = event['retry_count'] as int? ?? 0;
            if (retryCount >= 2) {
              // Last retry failed → delete
              processedUuids.add(uuid);
            } else {
              // Increment retry count
              await _incrementRetryCount(uuid);
            }
          }
        }
      }

      // Delete processed events by UUID list
      if (processedUuids.isNotEmpty) {
        final int deleted = await deleteQueuedNotifications(processedUuids);
        print('🗑️ Deleted $deleted processed events');
      }

      // Trigger sync queue (best-effort)
      _triggerSyncQueue();
    } catch (e, stackTrace) {
      print('❌ Queue processing error: $e');
      print(stackTrace);
    } finally {
      // FIX #1: Always release mutex (even on error)
      _processingMutex.release();
      print('🔓 Queue processing lock released');
    }
  }

  /// Get queued notifications from Kotlin SQLite
  ///
  /// Returns: List of queued events with UUIDs
  ///
  /// @throws PlatformException if service unavailable
  Future<List<Map<String, dynamic>>> getQueuedNotifications() async {
    try {
      final result = await _channel.invokeMethod('getQueuedNotifications');

      if (result == null) {
        return [];
      }

      // Convert to List<Map<String, dynamic>>
      final List<dynamic> list = result as List<dynamic>;
      return list.map((item) => Map<String, dynamic>.from(item)).toList();
    } on PlatformException catch (e) {
      print('❌ Failed to get queued notifications: ${e.message}');
      return [];
    }
  }

  /// Delete queued notifications by UUID list
  ///
  /// FIX #3: UUID-based deletion (safe for concurrent processing)
  ///
  /// @param uuids List of UUIDs to delete
  /// @return Number of rows deleted
  Future<int> deleteQueuedNotifications(List<String> uuids) async {
    if (uuids.isEmpty) {
      return 0;
    }

    try {
      final result = await _channel.invokeMethod('deleteQueuedNotifications', {
        'uuids': uuids,
      });

      return result as int? ?? 0;
    } on PlatformException catch (e) {
      print('❌ Failed to delete notifications: ${e.message}');
      return 0;
    }
  }

  /// Select parser by provider hint (NOT content analysis)
  ///
  /// ARCHITECTURE CHANGE:
  /// - OLD: Analyze message content (sender + structure + keywords)
  /// - NEW: Trust hint from Kotlin native filter
  ///
  /// Provider hints from Kotlin:
  /// - "telebirr_127" → TelebirrParser
  /// - "telebirr_app" → TelebirrParser
  /// - "cbe_sms" → CBEParser
  /// - "cbe_app" → CBEParser (when verified)
  ///
  /// @param providerHint Hint from Kotlin native filter
  /// @return Parser instance or null if unknown
  dynamic _selectParserByHint(String providerHint) {
    // Hint-based routing (simple, fast, no content analysis)
    switch (providerHint) {
      case 'telebirr_127':
      case 'telebirr_app':
        return _telebirrParser;

      case 'cbe_sms':
      case 'cbe_app':
        return _cbeParser;

      default:
        // Unknown hint → return null
        // Caller should handle gracefully
        return null;
    }
  }

  /// Trigger sync queue (non-blocking)
  ///
  /// Best-effort sync to Firestore
  /// If network unavailable, events remain in local DB for later sync
  ///
  /// Does NOT block queue processing
  void _triggerSyncQueue() {
    // Fire-and-forget sync.
    //
    // NOTE: SyncQueueService.instance synchronously touches
    // FirebaseFirestore.instance on first access, which throws
    // SYNCHRONOUSLY (before any Future exists) if Firebase hasn't been
    // initialized yet (e.g. in unit tests, or a rare startup race). A plain
    // try/catch is required here because .catchError() only guards against
    // errors happening INSIDE the async syncPendingEvents() call, not this
    // synchronous getter access.
    try {
      SyncQueueService.instance.syncPendingEvents().catchError((e) {
        print('⚠️ Sync queue trigger failed: $e');
        return SyncResult(
          success: false,
          message: 'Trigger failed',
          syncedCount: 0,
          failedCount: 0,
        );
      });
    } catch (e) {
      print('⚠️ Sync queue trigger failed (service unavailable): $e');
    }
  }

  /// Increment retry count for failed message (Dead-Letter Queue)
  ///
  /// FIX #2: After 3 retries, message will be permanently deleted
  ///
  /// @param uuid Event UUID
  Future<void> _incrementRetryCount(String uuid) async {
    try {
      await _channel.invokeMethod('incrementRetryCount', {'uuid': uuid});
    } on PlatformException catch (e) {
      print('❌ Failed to increment retry count: ${e.message}');
    }
  }

  /// Dispose resources
  void dispose() {
    _telebirrParser = null;
    _cbeParser = null;
    onNotificationParsed = null;
  }

  // ==================== TESTING/DEBUG METHODS ====================

  /// Get notification statistics (for debugging)
  Future<NotificationStats> getStats() async {
    final pendingCount = await LocalDatabase.getPendingCount();

    // SyncQueueService.instance touches FirebaseFirestore.instance
    // synchronously on first access, which throws if Firebase hasn't been
    // initialized (e.g. unit tests, or a rare startup race). Guard it so
    // stats can still be reported for the parts that don't need Firebase.
    int failedCount = 0;
    bool isSyncing = false;
    try {
      final syncStatus = await SyncQueueService.instance.getSyncStatus();
      failedCount = syncStatus.failedCount;
      isSyncing = syncStatus.isSyncing;
    } catch (e) {
      print('⚠️ getStats: sync status unavailable: $e');
    }

    // Get queue count from Kotlin
    final queued = await getQueuedNotifications();

    return NotificationStats(
      queuedInNative: queued.length,
      pendingSync: pendingCount,
      failedSync: failedCount,
      isSyncing: isSyncing,
    );
  }
}

/// Notification statistics (for debugging)
class NotificationStats {
  final int queuedInNative; // Events in Kotlin SQLite queue
  final int pendingSync; // Events in LocalDatabase pending Firestore sync
  final int failedSync;
  final bool isSyncing;

  NotificationStats({
    required this.queuedInNative,
    required this.pendingSync,
    required this.failedSync,
    required this.isSyncing,
  });

  @override
  String toString() {
    return 'NotificationStats(queued: $queuedInNative, pending: $pendingSync, failed: $failedSync, syncing: $isSyncing)';
  }
}

/// Simple Mutex Lock for Dart (FIX #1: Async Race Condition)
///
/// Prevents multiple async functions from executing simultaneously
/// More robust than boolean flag (handles errors, ensures release)
///
/// Usage:
/// ```dart
/// final mutex = _Mutex();
/// await mutex.acquire();
/// try {
///   // Critical section
/// } finally {
///   mutex.release();
/// }
/// ```
class _Mutex {
  Completer<void>? _completer;

  /// Acquire lock (wait if already locked)
  Future<void> acquire() async {
    while (_completer != null) {
      // Already locked → wait for release
      await _completer!.future;
    }
    // Acquired lock
    _completer = Completer<void>();
  }

  /// Release lock
  void release() {
    if (_completer != null && !_completer!.isCompleted) {
      _completer!.complete();
      _completer = null;
    }
  }
}
