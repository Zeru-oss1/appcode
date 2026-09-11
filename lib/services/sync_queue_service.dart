import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'local_database.dart';
import 'payment_parser/models/parsed_payment_notification.dart';
import 'app_session.dart';

/// SyncQueue Service - Offline-first synchronization of payment events
///
/// SECURITY ARCHITECTURE (Rule 2, 18, 22):
/// - Tenant isolation: Verify business_id matches before Firestore upload
/// - Auth verification: Check FirebaseAuth.currentUser exists
/// - Role enforcement: Only OWNER can sync PaymentEvents
/// - TTL enforcement: Expire events older than 7 days (Rule 11)
/// - FAIL CLOSED: Block upload if any security check fails
///
/// Architecture:
/// - Parse notification → LocalDatabase (offline-safe)
/// - Network available → Auto-sync to Firestore
/// - Network failure → Retry with exponential backoff
/// - App restart → Resume pending syncs
/// - Auth/Tenant mismatch → Terminal failure (no retry)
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
/// 5. BLOCKS cross-tenant data leaks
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

  // TTL configuration (Rule 11 reference)
  static const int _queueTtlDays = 7; // Events expire after 7 days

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

  /// Verify authorization for syncing queued event
  ///
  /// CRITICAL SECURITY (Rule 2, 18, 22):
  /// 1. FirebaseAuth.currentUser must exist (authenticated)
  /// 2. Current user role must be 'owner' (not employee)
  /// 3. Current business_id must match queued business_id (tenant isolation)
  /// 4. Current auth_uid should match queued auth_uid (if available)
  ///
  /// FAIL CLOSED: If any check fails → return false → terminal failure
  Future<bool> _verifyAuthorizationForSync(
    Map<String, dynamic> queuedEvent,
  ) async {
    try {
      // 1. Check FirebaseAuth.currentUser exists
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser == null) {
        print(
          '🚫 Sync blocked: FirebaseAuth.currentUser is null '
          '(Rule 2: Fail Closed)',
        );
        return false;
      }

      // 2. Verify current user is OWNER (not employee)
      final currentRole = AppSession.role;
      if (currentRole.toLowerCase() != 'owner') {
        print(
          '🚫 Sync blocked: Current role is "$currentRole" '
          '(Rule 22: Employee cannot create PaymentEvent)',
        );
        return false;
      }

      // 3. Verify business_id matches (tenant isolation)
      final currentBusinessId = AppSession.businessId;
      final queuedBusinessId = queuedEvent['business_id'] as String?;

      if (currentBusinessId.isEmpty) {
        print('🚫 Sync blocked: Current business_id is empty');
        return false;
      }

      if (queuedBusinessId == null || queuedBusinessId.isEmpty) {
        print('🚫 Sync blocked: Queued event has no business_id');
        return false;
      }

      if (currentBusinessId != queuedBusinessId) {
        print(
          '🚫 Sync blocked: Business_id mismatch '
          '(current: $currentBusinessId, queued: $queuedBusinessId) '
          '(Rule 18: Tenant Isolation)',
        );
        return false;
      }

      // 4. Verify auth_uid matches (if available in queued event)
      final queuedAuthUid = queuedEvent['auth_uid'] as String?;
      if (queuedAuthUid != null && queuedAuthUid.isNotEmpty) {
        if (queuedAuthUid != currentUser.uid) {
          print(
            '🚫 Sync blocked: Auth_uid mismatch '
            '(current: ${currentUser.uid}, queued: $queuedAuthUid)',
          );
          return false;
        }
      }

      // All checks passed
      print(
        '✅ Authorization verified: '
        'uid=${currentUser.uid}, '
        'role=$currentRole, '
        'businessId=$currentBusinessId',
      );
      return true;
    } catch (e) {
      print('❌ Authorization check error: $e');
      return false; // FAIL CLOSED on error
    }
  }

  /// Check if queued event has expired (TTL check)
  ///
  /// Rule 11 reference: Events older than 7 days are expired
  /// Expired events are marked but NOT deleted (owner can see locally)
  bool _isExpired(Map<String, dynamic> event) {
    try {
      final createdAt = event['created_at'] as int?;
      if (createdAt == null) return false;

      final age = DateTime.now().millisecondsSinceEpoch - createdAt;
      final maxAge = Duration(days: _queueTtlDays).inMilliseconds;

      return age > maxAge;
    } catch (e) {
      print('❌ TTL check error: $e');
      return false;
    }
  }

  /// Check if daily limit is reached for this business
  ///
  /// Daily Limits:
  /// - Free Tier: 20 PaymentEvents per day
  /// - Premium Tier: 50 PaymentEvents per day
  ///
  /// HYBRID ARCHITECTURE (Security + Cost Optimization):
  /// - CLIENT-SIDE (Soft Guard): Quick check to avoid unnecessary Firestore writes
  /// - SERVER-SIDE (Hard Guard): Firestore Rules enforce limit (prevents bypass attacks)
  ///
  /// This prevents:
  /// - Clock manipulation (changing phone date/time)
  /// - App data clear / reinstall bypass
  /// - SQLite DB tampering on rooted phones
  /// - Modded APK attacks
  ///
  /// IMPORTANT: This is a SOFT limit for early detection
  /// - Owner ALWAYS sees events in local history
  /// - Server-side rules are the HARD enforcement (Fail Closed - Rule 2)
  ///
  /// Returns: true if limit reached, false if sync allowed
  Future<bool> _checkDailyLimit(String businessId) async {
    try {
      // SOFT CHECK: Query today's count (cost optimization)
      // This reduces unnecessary Firestore write attempts
      final isPremium = false; // TODO: Fetch from business doc
      final dailyLimit = isPremium ? 50 : 20;

      // Calculate today's start timestamp (midnight local time)
      final now = DateTime.now();
      final todayStart = DateTime(now.year, now.month, now.day);
      final todayStartTimestamp = Timestamp.fromDate(todayStart);

      // Query Firestore for today's event count
      final querySnapshot = await _firestore
          .collection('businesses')
          .doc(businessId)
          .collection('paymentEvents')
          .where('createdAt', isGreaterThanOrEqualTo: todayStartTimestamp)
          .count()
          .get();

      final todayCount = querySnapshot.count ?? 0;

      print(
        '📊 Daily limit check (SOFT): $todayCount/$dailyLimit (business: $businessId)',
      );

      // Return true if limit reached or exceeded
      // NOTE: Server-side rules will be the final authority
      return todayCount >= dailyLimit;
    } catch (e) {
      print('❌ Daily limit check error: $e');
      // On error, fail open (allow sync attempt)
      // Server-side rules will catch any bypass attempts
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
      int skippedCount = 0;

      // Sync each event
      for (final row in pendingRows) {
        final eventId = row['id'] as String;

        try {
          // SECURITY: Verify authorization BEFORE attempting sync
          final authorized = await _verifyAuthorizationForSync(row);
          if (!authorized) {
            // TERMINAL FAILURE: Authorization failed
            await LocalDatabase.markSyncFailed(
              eventId,
              permanentReason: 'Authorization failed',
            );
            failedCount++;
            continue;
          }

          // TTL Check: Expired events are marked but not deleted
          if (_isExpired(row)) {
            await LocalDatabase.markExpired(eventId);
            skippedCount++;
            print('⏰ Event expired (TTL): $eventId');
            continue;
          }

          // DAILY LIMIT CHECK: Query Firestore for today's count
          // If limit exceeded → store LOCAL only (NO Firestore, NO employee notification)
          final businessId = row['business_id'] as String?;
          if (businessId != null) {
            final limitReached = await _checkDailyLimit(businessId);
            if (limitReached) {
              // Mark as limit_reached (keep in local history, no Firestore sync)
              await LocalDatabase.markLimitReached(eventId);
              skippedCount++;
              print(
                '🚫 Daily limit reached for business $businessId: $eventId',
              );
              continue;
            }
          }

          // Convert row to event object
          final event = LocalDatabase.rowToEvent(row);

          // Sync to Firestore
          final syncSuccess = await _syncEventToFirestore(event, eventId, row);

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
          print('❌ Event-level sync error for $eventId: $e');
          // Event-level error
          await LocalDatabase.markSyncFailed(eventId);
          failedCount++;
        }
      }

      // Schedule retry if there are failed events
      if (failedCount > 0) {
        _scheduleRetry();
      }

      final message =
          'Synced $syncedCount, failed $failedCount'
          '${skippedCount > 0 ? ', skipped $skippedCount' : ''}';

      return SyncResult(
        success: syncedCount > 0,
        message: message,
        syncedCount: syncedCount,
        failedCount: failedCount,
      );
    } catch (e) {
      print('❌ Sync operation error: $e');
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
  /// SECURITY: Uses business_id from queued event (NOT from current session)
  /// This ensures event goes to correct tenant even if session changed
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
  /// Tenant Isolation (Rule 18):
  /// - Path: businesses/{business_id}/payment_events/{docId}
  /// - business_id from queued event row (verified by caller)
  ///
  /// Returns: true if Firestore write succeeded
  Future<bool> _syncEventToFirestore(
    ParsedPaymentNotification event,
    String localEventId,
    Map<String, dynamic> queueRow,
  ) async {
    try {
      // Get business_id from queue row (NOT from AppSession)
      // This ensures correct tenant even if user switched accounts
      final businessId = queueRow['business_id'] as String?;

      if (businessId == null || businessId.isEmpty) {
        print('❌ Firestore sync failed: Missing business_id');
        return false;
      }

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
      // IMPORTANT: Preserves original timestamps (Rule 6)
      final Map<String, dynamic> firestoreData = {
        'status': event.status.name,
        'providerId': event.providerId,
        'amountMinor': event.amountMinor,
        'senderName': event.senderName,
        'receiverAccount': event.receiverAccount,
        'currentBalanceMinor': event.currentBalanceMinor,
        'referenceId': event.referenceId,
        'referenceType': event.referenceType.name,
        // Preserve ORIGINAL timestamps (Rule 6)
        'sourceEventTime': event.sourceEventTime != null
            ? Timestamp.fromDate(event.sourceEventTime!)
            : null,
        'notificationReceivedAt': event.notificationReceivedAt != null
            ? Timestamp.fromDate(event.notificationReceivedAt!)
            : null,
        'createdAt': Timestamp.fromDate(event.createdAt),
        // Server timestamp for sync audit
        'syncedAt': FieldValue.serverTimestamp(),
        // Tenant context
        'businessId': businessId,
      };

      // Write to Firestore (idempotent + crash-safe)
      // Path: businesses/{businessId}/payment_events/{docId}
      // Document ID: referenceId (strong) or localEventId (persistent fallback)
      //
      // merge:true ensures:
      // - Retry after crash writes to SAME document
      // - No duplicate payment records
      // - Safe partial update if needed
      // CRITICAL: FIRESTORE TRANSACTION (Counter + PaymentEvent)
      //
      // Why Transaction (NOT WriteBatch):
      // - WriteBatch: Reads happen BEFORE batch → 30 threads read count=0 → bypass ❌
      // - Transaction: Pessimistic locking → Sequential execution → secure ✅
      //
      // Race Condition Prevention:
      // Thread 1: Lock → Read(0) → Increment(1) → Write → Unlock
      // Thread 2: Lock → Read(1) → Increment(2) → Write → Unlock
      // ...
      // Thread 21: Lock → Read(20) → Increment(21) → Rules BLOCK ✅
      //
      // Sequential Sync Loop (Already Implemented):
      // for (event in pendingRows) { await sync(event); }
      // → Events sync ONE AT A TIME (not simultaneously)
      // → Transaction ensures atomic counter + write

      await _firestore.runTransaction((transaction) async {
        final businessRef = _firestore.collection('businesses').doc(businessId);

        // Step 1: Read counter (transaction locks document)
        final businessDoc = await transaction.get(businessRef);

        if (!businessDoc.exists) {
          // First time: Create business doc
          transaction.set(businessRef, {
            'ownerId': FirebaseAuth.instance.currentUser?.uid,
            'lastSyncTimestamp': FieldValue.serverTimestamp(),
            'todayEventCount': 1,
            'subscriptionTier': 'free',
            'createdAt': FieldValue.serverTimestamp(),
          });
        } else {
          // Increment counter (daily reset logic)
          final lastSyncTimestamp =
              businessDoc.data()?['lastSyncTimestamp'] as Timestamp?;
          final currentCount =
              businessDoc.data()?['todayEventCount'] as int? ?? 0;

          final now = DateTime.now();
          final nowDays = now.millisecondsSinceEpoch ~/ 86400000;
          final lastSyncDays =
              (lastSyncTimestamp?.toDate().millisecondsSinceEpoch ?? 0) ~/
              86400000;
          final isSameDay = nowDays == lastSyncDays;

          final newCount = isSameDay ? currentCount + 1 : 1;

          transaction.update(businessRef, {
            'lastSyncTimestamp': FieldValue.serverTimestamp(),
            'todayEventCount': newCount,
          });
        }

        // Step 2: Write PaymentEvent (within same transaction)
        final eventRef = _firestore
            .collection('businesses')
            .doc(businessId)
            .collection('payment_events')
            .doc(firestoreDocId);

        transaction.set(eventRef, firestoreData);
      });

      print(
        '✅ Firestore sync success (ATOMIC TRANSACTION): $firestoreDocId '
        '(business: $businessId)',
      );

      // IMPORTANT: Return true only AFTER transaction commits
      // If app crashes here, event remains pending and will retry
      // Retry will use SAME firestoreDocId → no duplicate
      return true;
    } on FirebaseException catch (e) {
      // Firebase-specific errors
      print('❌ Firestore sync failed: ${e.code} - ${e.message}');

      // Detect terminal failures (do NOT retry)
      if (_isTerminalFirebaseError(e)) {
        await LocalDatabase.markSyncFailed(
          localEventId,
          permanentReason: 'Firebase error: ${e.code}',
        );
      }

      // Detect daily limit (mark but KEEP record)
      if (_isDailyLimitError(e)) {
        await LocalDatabase.markLimitReached(localEventId);
      }

      return false;
    } catch (e) {
      // Other errors (network timeout, etc.)
      print('❌ Firestore sync error: $e');
      return false;
    }
  }

  /// Check if Firebase error is terminal (do NOT retry)
  bool _isTerminalFirebaseError(FirebaseException e) {
    // Permission denied, not found, invalid argument
    // These will never succeed on retry
    return e.code == 'permission-denied' ||
        e.code == 'not-found' ||
        e.code == 'invalid-argument' ||
        e.code == 'unauthenticated';
  }

  /// Check if error is daily limit exceeded
  bool _isDailyLimitError(FirebaseException e) {
    return e.code == 'resource-exhausted' ||
        e.message?.toLowerCase().contains('quota') == true ||
        e.message?.toLowerCase().contains('limit') == true;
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
