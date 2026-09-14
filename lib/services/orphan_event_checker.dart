import 'dart:async';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// Orphan Event Checker Service
/// 
/// Phase 2: PaymentEvent Retry Window
/// 
/// This service runs periodically in the background to check for events
/// that exhausted their retry window and need business existence confirmation.
/// 
/// Flow:
/// 1. Worker retries permission-denied errors with exponential backoff
/// 2. After MAX_RETRY_ATTEMPTS, Worker marks event as "needs confirmation"
/// 3. This service (when app is active) checks if business genuinely doesn't exist
/// 4. If confirmed absent, moves event to permanently failed
/// 
/// This distinguishes "ordering race" from "genuine orphan"
class OrphanEventChecker {
  static const _platform = MethodChannel('com.example.paybirr/sync_queue');
  static final _firestore = FirebaseFirestore.instance;
  
  static Timer? _timer;
  static bool _isRunning = false;

  /// Start periodic checking (call from main app initialization)
  /// Checks every 30 seconds when app is active
  static void start() {
    if (_isRunning) return;
    
    _isRunning = true;
    print('🔍 [OrphanEventChecker] Started');
    
    // Initial check
    _checkOrphanEvents();
    
    // Periodic check every 30 seconds
    _timer = Timer.periodic(const Duration(seconds: 30), (timer) {
      _checkOrphanEvents();
    });
  }

  /// Stop periodic checking (call when app is paused/destroyed)
  static void stop() {
    _timer?.cancel();
    _timer = null;
    _isRunning = false;
    print('🔍 [OrphanEventChecker] Stopped');
  }

  /// Check for events needing confirmation and verify business existence
  static Future<void> _checkOrphanEvents() async {
    try {
      // Query Kotlin SQLite for events needing confirmation
      final eventsNeedingConfirmation = await _platform
          .invokeMethod<List<dynamic>>('getEventsNeedingConfirmation');

      if (eventsNeedingConfirmation == null || eventsNeedingConfirmation.isEmpty) {
        return; // No events to check
      }

      print('🔍 [OrphanEventChecker] Found ${eventsNeedingConfirmation.length} events needing confirmation');

      // Group by businessId to minimize Firestore reads
      final Map<String, List<String>> eventsByBusinessId = {};
      for (final event in eventsNeedingConfirmation) {
        final eventMap = event as Map<dynamic, dynamic>;
        final eventId = eventMap['id'] as String?;
        final businessId = eventMap['business_id'] as String?;

        if (eventId != null && businessId != null) {
          eventsByBusinessId.putIfAbsent(businessId, () => []);
          eventsByBusinessId[businessId]!.add(eventId);
        }
      }

      // Check each businessId
      for (final entry in eventsByBusinessId.entries) {
        final businessId = entry.key;
        final eventIds = entry.value;

        try {
          // Check if business document exists
          final businessDoc = await _firestore
              .collection('businesses')
              .doc(businessId)
              .get();

          if (!businessDoc.exists) {
            // Business genuinely doesn't exist - confirm all events as orphans
            print('⚠️ [OrphanEventChecker] Business $businessId confirmed absent');
            
            for (final eventId in eventIds) {
              await _platform.invokeMethod('confirmEventAsOrphan', {
                'eventId': eventId,
              });
              print('   ✅ Event $eventId confirmed as orphan');
            }
          } else {
            // Business exists - this was an ordering race, keep retrying
            print('✅ [OrphanEventChecker] Business $businessId exists (ordering race)');
            // Events will continue to retry via normal sync
          }
        } catch (e) {
          print('⚠️ [OrphanEventChecker] Error checking business $businessId: $e');
          // Don't confirm as orphan if we can't check (network error)
        }
      }
    } catch (e) {
      print('❌ [OrphanEventChecker] Error checking orphan events: $e');
    }
  }

  /// Manual trigger (for testing or pull-to-refresh)
  static Future<void> checkNow() async {
    print('🔍 [OrphanEventChecker] Manual check triggered');
    await _checkOrphanEvents();
  }
}
