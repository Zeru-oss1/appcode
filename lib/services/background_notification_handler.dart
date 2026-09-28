import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'notification_listener_service.dart';
import 'local_database.dart';
import 'sync_queue_service.dart';
import 'app_session.dart';
import 'payment_parser/parsers/telebirr_parser.dart'; // ✅ D17 fixed
import 'payment_parser/parsers/cbe_parser.dart'; // ✅ D17 fixed
import '../firebase_options.dart';

/**
 * BACKGROUND NOTIFICATION HANDLER - HEADLESS ISOLATE
 * 
 * CRITICAL ARCHITECTURE:
 * This file contains the top-level entry point for background execution.
 * When the Flutter app is KILLED (swiped away), Kotlin can still spawn a
 * headless Dart isolate to process queued notifications and sync to Firestore.
 * 
 * HOW IT WORKS:
 * 1. User registers callback handle in MainActivity (during app startup)
 * 2. Kotlin saves callback handle to SharedPreferences
 * 3. When notification arrives (app killed), Kotlin:
 *    - Validates sender/transaction filter (100% in Kotlin)
 *    - Queues to SQLite with UUID
 *    - Spawns background Flutter engine with this callback
 * 4. This function executes in headless isolate:
 *    - Reads queued notifications
 *    - Routes to parsers (TelebirrParser/CBEParser)
 *    - Saves to local SQLite
 *    - Syncs to Firestore
 *    - Deletes processed UUIDs
 * 5. Background engine shuts down (battery-efficient)
 * 
 * BENEFITS:
 * - ✅ Works when app is killed
 * - ✅ Survives Doze mode (with WakeLock)
 * - ✅ Battery-efficient (only wakes for valid payments)
 * - ✅ Offline-capable (queues sync until network returns)
 * - ✅ No data loss (SQLite persistence)
 * 
 * REQUIREMENTS:
 * - Android 8.0+ (API 26+)
 * - WAKE_LOCK permission (AndroidManifest.xml)
 * - FlutterCallbackInformation registered
 * - Firebase initialized in headless mode
 * 
 * @pragma('vm:entry-point') tells Dart compiler to NOT tree-shake this
 * function even if it's not called from Dart code (Kotlin calls it).
 */

/// Callback handle key for SharedPreferences storage
const String kCallbackHandleKey = 'paybirr_background_callback_handle';

/// Background execution entry point (called by Kotlin)
///
/// This is a TOP-LEVEL function (not a class method) because:
/// 1. FlutterCallbackInformation requires top-level or static functions
/// 2. Background isolates cannot access instance state
/// 3. Must be serializable for cross-isolate communication
///
/// @pragma prevents tree-shaking during AOT compilation
@pragma('vm:entry-point')
void backgroundNotificationCallback() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  const MethodChannel channel = MethodChannel(
    'com.example.paybirr/notification_listener',
  );

  try {
    print('[BackgroundHandler] 🚀 Headless isolate started');

    final notificationService = NotificationListenerService.instance;
    final syncQueue = SyncQueueService.instance;

    // Initialize database connection
    await LocalDatabase.database;

    print('[BackgroundHandler] 📥 Fetching queued notifications...');

    final List<dynamic>? queuedNotifications = await channel.invokeMethod(
      'getQueuedNotifications',
    );

    if (queuedNotifications == null || queuedNotifications.isEmpty) {
      print('[BackgroundHandler] ✅ No notifications to process');
      await channel.invokeMethod('backgroundProcessingComplete');
      return;
    }

    print(
      '[BackgroundHandler] 📦 Processing ${queuedNotifications.length} queued notifications',
    );

    final List<String> processedUuids = [];

    for (final notification in queuedNotifications) {
      try {
        final Map<String, dynamic> notifMap = Map<String, dynamic>.from(
          notification,
        );

        final String uuid = notifMap['uuid'] as String;
        final String providerHint = notifMap['provider_hint'] as String;
        final String text = notifMap['text'] as String;
        final String? senderId = notifMap['sender_id'] as String?;
        final int timestamp = notifMap['timestamp'] as int;
        final int retryCount = notifMap['retry_count'] as int? ?? 0;

        print(
          '[BackgroundHandler] 🔄 Processing UUID: $uuid (retry: $retryCount)',
        );

        if (retryCount >= 3) {
          print(
            '[BackgroundHandler] 🚫 Max retries reached for $uuid - deleting',
          );
          processedUuids.add(uuid);
          continue;
        }

        // Bug #2 Fix: Use correct parse() signature matching TelebirrParser/CbeParser
        final DateTime? receivedAt = DateTime.fromMillisecondsSinceEpoch(
          timestamp,
        );
        final parsedNotification = await notificationService
            .parseNotificationByHint(
              providerHint: providerHint,
              text: text,
              notificationReceivedAt: receivedAt,
            );

        if (parsedNotification == null) {
          print(
            '[BackgroundHandler] ⚠️ Parse failed for $uuid - incrementing retry count',
          );
          await channel.invokeMethod('incrementRetryCount', {'uuid': uuid});
          continue;
        }

        final validationResult = notificationService.validateParsedNotification(
          parsedNotification,
        );
        if (!validationResult['isValid']) {
          print(
            '[BackgroundHandler] ⚠️ Validation failed for $uuid: ${validationResult['reason']}',
          );
          await channel.invokeMethod('incrementRetryCount', {'uuid': uuid});
          continue;
        }

        // Save to Local SQLite (V2 with security columns)
        // Background handler: Use cached session data or fail closed
        final businessId = AppSession.businessId;
        final authUid =
            AppSession.authUid; // ✅ Using Firebase UID (primary identifier)
        final userRole = AppSession.role;

        // SECURITY: If session data missing, reject (fail closed)
        if (businessId.isEmpty || authUid.isEmpty || userRole.isEmpty) {
          print(
            '[BackgroundHandler] ❌ Missing session data - rejecting notification',
          );
          await channel.invokeMethod('incrementRetryCount', {'uuid': uuid});
          continue;
        }

        // SECURITY: Only OWNER can save PaymentEvents
        if (userRole != 'owner') {
          print(
            '[BackgroundHandler] ❌ Not owner role - rejecting notification',
          );
          await channel.invokeMethod('deleteQueuedNotifications', {
            'uuids': [uuid],
          });
          continue;
        }

        await LocalDatabase.savePaymentEvent(
          parsedNotification,
          businessId: businessId,
          authUid: authUid,
          userRole: userRole,
        );
        print(
          '[BackgroundHandler] 💾 Saved to local DB: ${parsedNotification.amountMinor} minor units',
        );

        // Trigger sync to Firestore (will queue if offline)
        print('[BackgroundHandler] 📤 Triggering Firestore sync...');
        try {
          await syncQueue.syncPendingEvents();
          print('[BackgroundHandler] ✅ Synced to Firestore');
        } catch (syncError) {
          print(
            '[BackgroundHandler] ⚠️ Sync failed (will retry later): $syncError',
          );
        }

        processedUuids.add(uuid);
      } catch (e, stackTrace) {
        print('[BackgroundHandler] ❌ Error processing notification: $e');
        print('[BackgroundHandler] Stack trace: $stackTrace');
      }
    }

    if (processedUuids.isNotEmpty) {
      await channel.invokeMethod('deleteQueuedNotifications', {
        'uuids': processedUuids,
      });
      print(
        '[BackgroundHandler] 🗑️ Deleted ${processedUuids.length} processed notifications',
      );
    }

    print('[BackgroundHandler] ✅ Background processing complete');
    await channel.invokeMethod('backgroundProcessingComplete');
  } catch (e, stackTrace) {
    print('[BackgroundHandler] ❌ Fatal error in background handler: $e');
    print('[BackgroundHandler] Stack trace: $stackTrace');
    // Signal completion even on error so WakeLock is always released in Kotlin
    await channel.invokeMethod('backgroundProcessingComplete');
  }
}

/// Register callback handle for background execution
///
/// This should be called during app startup (in main() or MainActivity).
/// The callback handle is stored in SharedPreferences so Kotlin can
/// retrieve it when spawning the background isolate.
///
/// Usage in main.dart:
/// ```dart
/// void main() async {
///   WidgetsFlutterBinding.ensureInitialized();
///   await BackgroundNotificationHandler.registerCallback();
///   runApp(MyApp());
/// }
/// ```
class BackgroundNotificationHandler {
  /// Register the background callback with platform
  static Future<void> registerCallback() async {
    print('[BackgroundHandler] 📝 Registering background callback...');

    // Get callback handle for the top-level function
    final CallbackHandle? handle = PluginUtilities.getCallbackHandle(
      backgroundNotificationCallback,
    );

    if (handle == null) {
      print('[BackgroundHandler] ❌ Failed to get callback handle');
      return;
    }

    print('[BackgroundHandler] ✅ Callback handle: ${handle.toRawHandle()}');

    // Send handle to Kotlin for storage
    const MethodChannel channel = MethodChannel(
      'com.example.paybirr/notification_listener',
    );

    try {
      await channel.invokeMethod('registerBackgroundCallback', {
        'callbackHandle': handle.toRawHandle(),
      });
      print('[BackgroundHandler] ✅ Background callback registered with Kotlin');
    } catch (e) {
      print('[BackgroundHandler] ❌ Failed to register callback: $e');
    }
  }

  /// Test background execution (for debugging)
  ///
  /// This manually triggers the background callback to verify it works.
  /// Only use this for testing - in production, Kotlin triggers it.
  static Future<void> testBackgroundExecution() async {
    print('[BackgroundHandler] 🧪 Testing background execution...');
    backgroundNotificationCallback();
  }
}

/// Extension methods for NotificationListenerService (background-specific)
extension NotificationListenerServiceBackground on NotificationListenerService {
  /// Parse notification by hint (background-safe version)
  ///
  /// This is a simplified version for background execution that doesn't
  /// depend on UI state or navigation context.
  // Bug #2 Fix: Updated signature to match TelebirrParser/CbeParser API
  Future<dynamic> parseNotificationByHint({
    required String providerHint,
    required String text,
    required DateTime? notificationReceivedAt,
  }) async {
    final parsers = _getBackgroundParsers();

    switch (providerHint) {
      case 'telebirr_127':
      case 'telebirr_app':
        return parsers['telebirr']?.parse(
          text,
          notificationReceivedAt: notificationReceivedAt,
        );

      case 'cbe_sms':
        return parsers['cbe']?.parse(
          text,
          notificationReceivedAt: notificationReceivedAt,
        );

      default:
        print('[BackgroundHandler] ⚠️ Unknown provider hint: $providerHint');
        return null;
    }
  }

  /// Validate parsed notification (defense-in-depth)
  Map<String, dynamic> validateParsedNotification(dynamic parsed) {
    // Validation logic (same as foreground)
    if (parsed == null) {
      return {'isValid': false, 'reason': 'Parse result is null'};
    }

    // Check required fields
    if (parsed.senderName == null || parsed.senderName.isEmpty) {
      return {'isValid': false, 'reason': 'Sender name required'};
    }

    if (parsed.amountMinor == null ||
        parsed.amountMinor <= 0 ||
        parsed.amountMinor > 5000000) {
      return {
        'isValid': false,
        'reason': 'Amount must be between 0-50000 ETB (0-5000000 minor units)',
      };
    }

    if (parsed.referenceId == null || parsed.referenceId.isEmpty) {
      return {'isValid': false, 'reason': 'Reference ID required'};
    }

    return {'isValid': true};
  }

  /// Get parser instances (background-safe)
  Map<String, dynamic> _getBackgroundParsers() {
    return {'telebirr': TelebirrParser(), 'cbe': CbeParser()};
  }
}
