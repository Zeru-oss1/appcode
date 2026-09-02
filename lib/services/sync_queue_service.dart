import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'local_database.dart';
import 'payment_parser/models/parsed_payment_notification.dart';

/// SyncQueue Service - Offline-first synchronization of payment events
///
/// Architecture:
/// - Parse notification → LocalDatabase (offline-safe)
/// - Network available → Auto-sync to Firestore
/// - Network failure → Retry with exponential backoff
/// - App restart → Resume pending syncs
///
/// Safety:
/// - Idempotent Firestore writes (same referenceId = same document)
/// - Payment data integrity preserved
/// - No duplicate events
/// - Failed syncs queued for retry
///
/// Constraints:
/// 1. Does NOT break existing LocalDatabase API
/// 2. Does NOT modify payment security/deduplication rules
/// 3. Does NOT lose events on network failure
/// 4. Does NOT hammer Firestore (exponential backoff)
class SyncQueueService {
  static SyncQueueService? _instance;
  static SyncQueueService get instance {
    _instance ??= SyncQueueService._();
    return _instance!;
  }

  SyncQueueService._();

  // Dependencies
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final Connectivity _connectivity = Connectivity();

  // Sync state
  Future<SyncResult>? _activeSyncFuture;
  Timer? _retryTimer;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  // Exponential backoff configuration
  static const int _initialRetryDelaySeconds = 5;
  static const int _maxRetryDelaySeconds = 300; // 5 minutes
  static const int _maxRetryAttempts = 10;

  /// Initialize sync queue service
  ///
  /// - Listens to network connectivity changes
  /// - Triggers sync when network becomes available
  /// - Resumes pending syncs on app start
  Future<void> initialize() async {
    // Listen to connectivity changes
    _connectivitySubscription = _connectivity.onConnectivityChanged.listen((
      List<ConnectivityResult> results,
    ) {
      _onConnectivityChanged(results);
    });

    // Check if we have pending events and network
    final hasNetwork = await _hasNetworkConnectivity();
    if (hasNetwork) {
      final pendingCount = await LocalDatabase.getPendingCount();
      if (pendingCount > 0) {
        // Resume sync after short delay (allow app to fully initialize)
        Future.delayed(const Duration(seconds: 2), () {
          syncPendingEvents();
        });
      }
    }
  }

  /// Handle connectivity changes
  void _onConnectivityChanged(List<ConnectivityResult> results) {
    final hasConnection = results.any(
      (result) =>
          result == ConnectivityResult.mobile ||
          result == ConnectivityResult.wifi ||
          result == ConnectivityResult.ethernet,
    );

    if (hasConnection && _activeSyncFuture == null) {
      // Network became available → trigger sync
      syncPendingEvents();
    }
  }

  /// Check if device has network connectivity
  Future<bool> _hasNetworkConnectivity() async {
    try {
      final results = await _connectivity.checkConnectivity();
      return results.any(
        (result) =>
            result == ConnectivityResult.mobile ||
            result == ConnectivityResult.wifi ||
            result == ConnectivityResult.ethernet,
      );
    } catch (e) {
      return false;
    }
  }

  /// Sync all pending events to Firestore
  ///
  /// Strategy:
  /// - FIFO order (oldest first)
  /// - Idempotent writes (same referenceId → same Firestore doc)
  /// - Mark synced only after Firestore confirms write
  /// - Failed events → increment retry counter
  /// - Exponential backoff on failures
  ///
  /// Thread-safety: Only one sync operation at a time
  Future<SyncResult> syncPendingEvents() async {
    // Prevent concurrent syncs - reuse existing Future
    if (_activeSyncFuture != null) {
      return await _activeSyncFuture!;
    }

    // Start new sync operation
    _activeSyncFuture = _performSync();

    try {
      final result = await _activeSyncFuture!;
      return result;
    } finally {
      _activeSyncFuture = null;
    }
  }

  /// Internal sync implementation
  Future<SyncResult> _performSync() async {
    try {
      // Check network
      final hasNetwork = await _hasNetworkConnectivity();
      if (!hasNetwork) {
        return SyncResult(
          success: false,
          message: 'No network connectivity',
          syncedCount: 0,
          failedCount: 0,
        );
      }

      // Get pending events (FIFO)
      final pendingRows = await LocalDatabase.getPendingSync();

      if (pendingRows.isEmpty) {
        return SyncResult(
          success: true,
          message: 'No pending events',
          syncedCount: 0,
          failedCount: 0,
        );
      }

      int syncedCount = 0;
      int failedCount = 0;

      // Sync each event
      for (final row in pendingRows) {
        final eventId = row['id'] as String;

        try {
          // Convert row to event object
          final event = LocalDatabase.rowToEvent(row);

          // Sync to Firestore
          final syncSuccess = await _syncEventToFirestore(event, eventId);

          if (syncSuccess) {
            // Mark as synced in local DB
            await LocalDatabase.markSynced(eventId);
            syncedCount++;
          } else {
            // Mark as failed (increments retry counter)
            await LocalDatabase.markSyncFailed(eventId);
            failedCount++;
          }
        } catch (e) {
          // Event-level error
          await LocalDatabase.markSyncFailed(eventId);
          failedCount++;
        }
      }

      // Schedule retry if there are failed events
      if (failedCount > 0) {
        _scheduleRetry();
      }

      return SyncResult(
        success: syncedCount > 0,
        message: 'Synced $syncedCount, failed $failedCount',
        syncedCount: syncedCount,
        failedCount: failedCount,
      );
    } catch (e) {
      return SyncResult(
        success: false,
        message: 'Sync error: $e',
        syncedCount: 0,
        failedCount: 0,
      );
    }
  }

  /// Sync a single event to Firestore
  ///
  /// CRITICAL: Idempotent write with deterministic document ID
  /// - referenceId present → use as Firestore doc ID (strong idempotency)
  /// - referenceId missing → use LOCAL persistent event ID (NOT random)
  /// - Same event retried → SAME Firestore document (no duplicates)
  /// - Firestore set() with merge:true for crash-safe retry
  ///
  /// Crash Recovery:
  /// 1. Firestore write succeeds
  /// 2. App crashes before markSynced()
  /// 3. App restarts → event still pending
  /// 4. Retry uses SAME firestoreDocId → writes to SAME document
  /// 5. Result: No duplicate payment record ✅
  ///
  /// Privacy:
  /// - Does NOT include localRawPayload (Rule 9)
  ///
  /// Returns: true if Firestore write succeeded
  Future<bool> _syncEventToFirestore(
    ParsedPaymentNotification event,
    String localEventId,
  ) async {
    try {
      // CRITICAL: Deterministic Firestore document ID
      // This ID must be STABLE across retries to prevent duplicates
      //
      // Priority:
      // 1. referenceId (if present) → strong idempotency key
      // 2. localEventId (from SQLite row 'id') → persistent across retries
      //
      // NEVER generate new random ID on retry!
      final firestoreDocId = event.referenceId ?? localEventId;

      // Prepare Firestore data
      // IMPORTANT: Does NOT include localRawPayload (privacy)
      final Map<String, dynamic> firestoreData = {
        'status': event.status.name,
        'providerId': event.providerId,
        'amountMinor': event.amountMinor,
        'senderName': event.senderName,
        'receiverAccount': event.receiverAccount,
        'currentBalanceMinor': event.currentBalanceMinor,
        'referenceId': event.referenceId,
        'referenceType': event.referenceType.name,
        'sourceEventTime': event.sourceEventTime != null
            ? Timestamp.fromDate(event.sourceEventTime!)
            : null,
        'notificationReceivedAt': event.notificationReceivedAt != null
            ? Timestamp.fromDate(event.notificationReceivedAt!)
            : null,
        'createdAt': Timestamp.fromDate(event.createdAt),
        // Server timestamp for authoritative record
        'syncedAt': FieldValue.serverTimestamp(),
      };

      // Write to Firestore (idempotent + crash-safe)
      // Collection: payment_events
      // Document ID: referenceId (strong) or localEventId (persistent fallback)
      //
      // merge:true ensures:
      // - Retry after crash writes to SAME document
      // - No duplicate payment records
      // - Safe partial update if needed
      await _firestore
          .collection('payment_events')
          .doc(firestoreDocId)
          .set(firestoreData, SetOptions(merge: true));

      // IMPORTANT: Return true only AFTER Firestore confirms write
      // If app crashes here, event remains pending and will retry
      // Retry will use SAME firestoreDocId → no duplicate
      return true;
    } catch (e) {
      // Firestore write failed
      // Common errors: network timeout, permission denied, quota exceeded
      return false;
    }
  }

  /// Schedule retry with exponential backoff
  ///
  /// Strategy:
  /// - First retry: 5 seconds
  /// - Each subsequent retry: 2x previous delay
  /// - Max delay: 5 minutes
  /// - Max attempts: 10
  ///
  /// This prevents hammering Firestore during extended outages
  void _scheduleRetry() {
    // Cancel existing timer
    _retryTimer?.cancel();

    // Get failed events to determine retry attempt
    LocalDatabase.getFailedSync().then((failedRows) {
      if (failedRows.isEmpty) return;

      // Find max retry attempts from failed events
      int maxAttempts = 0;
      for (final row in failedRows) {
        final attempts = row['sync_attempts'] as int? ?? 0;
        if (attempts > maxAttempts) {
          maxAttempts = attempts;
        }
      }

      // Stop retrying after max attempts
      if (maxAttempts >= _maxRetryAttempts) {
        // Events permanently failed
        // TODO: Alert user or log for manual investigation
        return;
      }

      // Calculate exponential backoff delay
      int delaySeconds = _initialRetryDelaySeconds;
      for (int i = 1; i < maxAttempts; i++) {
        delaySeconds *= 2;
      }
      if (delaySeconds > _maxRetryDelaySeconds) {
        delaySeconds = _maxRetryDelaySeconds;
      }

      // Schedule retry
      _retryTimer = Timer(Duration(seconds: delaySeconds), () {
        syncPendingEvents();
      });
    });
  }

  /// Retry failed syncs immediately (manual trigger)
  ///
  /// Use case: User manually triggers retry from UI
  ///
  /// CRITICAL: Preserve retry history
  /// - Does NOT reset sync_attempts to 0
  /// - Does NOT reset last_sync_attempt
  /// - Only changes sync_status: 'failed' → 'pending'
  /// - Preserves max retry policy enforcement
  Future<SyncResult> retryFailedSyncs() async {
    final failedRows = await LocalDatabase.getFailedSync();

    if (failedRows.isEmpty) {
      return SyncResult(
        success: true,
        message: 'No failed events to retry',
        syncedCount: 0,
        failedCount: 0,
      );
    }

    // Reset failed → pending WITHOUT losing retry history
    final db = await LocalDatabase.database;

    for (final row in failedRows) {
      final eventId = row['id'] as String;

      // IMPORTANT: Only update sync_status
      // Do NOT touch: sync_attempts, last_sync_attempt
      // Preserves retry history for exponential backoff calculation
      await db.update(
        'payment_events',
        {'sync_status': 'pending'},
        where: 'id = ?',
        whereArgs: [eventId],
      );
    }

    // Trigger sync
    return await syncPendingEvents();
  }

  /// Get sync status summary
  ///
  /// Useful for UI display:
  /// - How many events are pending sync?
  /// - How many failed?
  /// - Is sync in progress?
  Future<SyncStatus> getSyncStatus() async {
    final pendingCount = await LocalDatabase.getPendingCount();
    final failedRows = await LocalDatabase.getFailedSync();

    return SyncStatus(
      pendingCount: pendingCount,
      failedCount: failedRows.length,
      isSyncing: _activeSyncFuture != null,
    );
  }

  /// Cleanup: Dispose resources
  void dispose() {
    _retryTimer?.cancel();
    _connectivitySubscription?.cancel();
    _activeSyncFuture = null;
  }
}

/// Sync result data class
class SyncResult {
  final bool success;
  final String message;
  final int syncedCount;
  final int failedCount;

  SyncResult({
    required this.success,
    required this.message,
    required this.syncedCount,
    required this.failedCount,
  });

  @override
  String toString() {
    return 'SyncResult(success: $success, message: $message, '
        'synced: $syncedCount, failed: $failedCount)';
  }
}

/// Sync status data class
class SyncStatus {
  final int pendingCount;
  final int failedCount;
  final bool isSyncing;

  SyncStatus({
    required this.pendingCount,
    required this.failedCount,
    required this.isSyncing,
  });

  bool get hasWork => pendingCount > 0 || failedCount > 0;

  @override
  String toString() {
    return 'SyncStatus(pending: $pendingCount, failed: $failedCount, '
        'syncing: $isSyncing)';
  }
}
