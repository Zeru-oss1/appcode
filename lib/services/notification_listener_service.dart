import 'dart:async';
import 'package:flutter/services.dart';
import 'local_database.dart';
import 'sync_queue_service.dart';
import 'payment_parser/parsers/telebirr_parser.dart';
import 'payment_parser/parsers/cbe_parser.dart';
import 'payment_parser/models/parsed_payment_notification.dart';
import 'payment_parser/models/parse_status.dart';

/// Flutter NotificationListener Service
///
/// Purpose:
/// - Receive bank SMS/notification data from Android native layer
/// - Select appropriate parser (CBE/Telebirr)
/// - Parse payment data
/// - Save to LocalDatabase (offline-safe)
/// - Queue for Firestore sync
///
/// Architecture:
/// ```
/// Android NotificationListener (Kotlin)
///   ↓ MethodChannel
/// Flutter NotificationListenerService
///   ↓ Parser selection
/// TelebirrParser / CbeParser
///   ↓ ParsedPaymentNotification
/// LocalDatabase.savePaymentEvent()
///   ↓ Auto-trigger
/// SyncQueueService.syncPendingEvents()
/// ```
///
/// MethodChannel Protocol:
/// - Channel: 'paybirr/notifications'
/// - Method: 'onNotificationReceived'
/// - Arguments: {
///     'packageName': String,
///     'title': String?,
///     'text': String,
///     'timestamp': int (millisecondsSinceEpoch)
///   }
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
  static const MethodChannel _channel = MethodChannel('paybirr/notifications');

  // Parsers (lazy-initialized)
  TelebirrParser? _telebirrParser;
  CbeParser? _cbeParser;

  // Notification handler callback (for testing/debugging)
  Function(ParsedPaymentNotification)? onNotificationParsed;

  /// Initialize notification listener
  ///
  /// Sets up MethodChannel handler to receive notifications from Android
  /// Must be called early in app lifecycle (e.g., main.dart)
  Future<void> initialize() async {
    _channel.setMethodCallHandler(_handleMethodCall);

    // Initialize parsers
    _telebirrParser = TelebirrParser();
    _cbeParser = CbeParser();
  }

  /// Handle method calls from Android native layer
  Future<dynamic> _handleMethodCall(MethodCall call) async {
    if (call.method == 'onNotificationReceived') {
      return await _handleNotification(call.arguments);
    }

    throw PlatformException(
      code: 'METHOD_NOT_IMPLEMENTED',
      message: 'Method ${call.method} not implemented',
    );
  }

  /// Handle incoming notification from Android
  ///
  /// Strategy:
  /// 1. Extract notification data from arguments
  /// 2. Select parser based on packageName
  /// 3. Parse notification text
  /// 4. Save to LocalDatabase (offline-safe)
  /// 5. Trigger sync queue (if network available)
  ///
  /// Returns: Map with result status for Android layer
  Future<Map<String, dynamic>> _handleNotification(dynamic arguments) async {
    try {
      // Validate arguments
      if (arguments is! Map) {
        return {'success': false, 'error': 'Invalid arguments type'};
      }

      final Map<String, dynamic> data = Map<String, dynamic>.from(arguments);

      // Extract required fields
      final String? packageName = data['packageName'] as String?;
      final String? text = data['text'] as String?;
      final int? timestamp = data['timestamp'] as int?;

      // Validate required fields
      if (packageName == null || packageName.isEmpty) {
        return {'success': false, 'error': 'Missing packageName'};
      }

      if (text == null || text.isEmpty) {
        return {'success': false, 'error': 'Missing notification text'};
      }

      // Parse timestamp
      final DateTime? notificationReceivedAt = timestamp != null
          ? DateTime.fromMillisecondsSinceEpoch(timestamp)
          : null;

      // Select parser based on package name and content
      final parser = _selectParser(packageName, text);

      if (parser == null) {
        // Unknown provider - cannot determine parser
        return {
          'success': true,
          'status': 'ignored',
          'reason':
              'Unknown provider (no Telebirr/CBE indicators): $packageName',
        };
      }

      // Parse notification
      final ParsedPaymentNotification event = parser.parse(
        text,
        notificationReceivedAt: notificationReceivedAt,
      );

      // Debug callback (if registered)
      onNotificationParsed?.call(event);

      // Check parse status
      if (event.status != ParseStatus.parsed) {
        // Parse failed - log but don't crash
        return {
          'success': true,
          'status': 'parse_failed',
          'parseStatus': event.status.name,
          'providerId': event.providerId,
        };
      }

      // Validate critical fields (Rule 8: sender mandatory)
      if (event.senderName == null || event.senderName!.isEmpty) {
        return {
          'success': true,
          'status': 'validation_failed',
          'reason': 'Missing sender name',
        };
      }

      if (event.amountMinor == null || event.amountMinor! <= 0) {
        return {
          'success': true,
          'status': 'validation_failed',
          'reason': 'Invalid amount',
        };
      }

      // Check amount limit (Rule 8: max 50K ETB = 5,000,000 cents)
      const int maxAmountMinor = 5000000; // 50,000 ETB
      if (event.amountMinor! > maxAmountMinor) {
        return {
          'success': true,
          'status': 'validation_failed',
          'reason': 'Amount exceeds limit (50K ETB)',
        };
      }

      // Save to local database (idempotent, crash-safe)
      final bool saved = await LocalDatabase.savePaymentEvent(event);

      if (!saved) {
        return {'success': false, 'error': 'Failed to save to local database'};
      }

      // Trigger sync queue (non-blocking, best-effort)
      // This will sync to Firestore if network is available
      // If network unavailable, event remains in local DB for later sync
      _triggerSyncQueue();

      return {
        'success': true,
        'status': 'saved',
        'providerId': event.providerId,
        'amountMinor': event.amountMinor,
        'senderName': event.senderName,
        'referenceId': event.referenceId,
        'referenceType': event.referenceType.name,
      };
    } catch (e, stackTrace) {
      // Log error but return success to Android (prevent crash)
      print('❌ NotificationListener error: $e');
      print(stackTrace);

      return {'success': false, 'error': 'Exception: $e'};
    }
  }

  /// Select appropriate parser based on content analysis
  ///
  /// Strategy (Multi-Factor Security):
  /// 1. Known package → fast path (trusted source)
  /// 2. Unknown package → validate BOTH provider indicators AND structure
  /// 3. Provider keywords alone NOT sufficient
  /// 4. Structure validation required (received + amount + sender)
  /// 5. Return null if cannot confidently detect provider
  ///
  /// Provider Detection (based on REAL SMS samples):
  /// - Telebirr: "telebirr", "ethio telecom", "ኢትዮ ቴሌኮም", "ቴሌብር"
  /// - CBE: "cbe", "commercial bank", "banking with cbe"
  ///
  /// Structure Validation:
  /// - Must have incoming indicator: "received" or "ተቀበሉ"
  /// - Must have amount pattern: "ETB X" or "X ብር"
  /// - Must have sender name pattern
  ///
  /// IMPORTANT:
  /// - "127" alone NOT used (not in real samples)
  /// - Keywords alone NOT sufficient (multi-factor)
  /// - Parser does final validation (two-layer security)
  ///
  /// Rule 10: Extensible architecture (easy to add new banks)
  dynamic _selectParser(String packageName, String text) {
    // Fast path: Known bank app packages (trusted source)
    if (packageName == TelebirrParser.packageName ||
        packageName == 'com.ethiotelecom.telebirr') {
      return _telebirrParser;
    }

    if (packageName == CbeParser.packageName ||
        packageName == 'com.cbe.mobile') {
      return _cbeParser;
    }

    // Unknown package (likely SMS app)
    // Require BOTH provider indicators AND valid structure

    final lowerText = text.toLowerCase();

    // Check if message has payment structure
    final hasIncomingIndicator =
        lowerText.contains('received') ||
        lowerText.contains('ተቀበሉ') ||
        text.contains('ተቀበሉ');

    // Basic amount pattern check
    final hasAmountPattern =
        RegExp(r'ETB\s+\d+\.?\d*', caseSensitive: false).hasMatch(text) ||
        RegExp(r'\d+\.?\d*\s+ብር').hasMatch(text);

    // If no payment structure, reject immediately
    if (!hasIncomingIndicator || !hasAmountPattern) {
      return null;
    }

    // Detect Telebirr indicators (from real samples)
    final hasTelebirrIndicator =
        lowerText.contains('telebirr') ||
        lowerText.contains('ethio telecom') ||
        lowerText.contains('ኢትዮ ቴሌኮም') ||
        lowerText.contains('ቴሌብር') ||
        lowerText.contains('transactioninfo.ethiotelecom.et');

    if (hasTelebirrIndicator && hasIncomingIndicator) {
      return _telebirrParser;
    }

    // Detect CBE indicators (from real samples)
    final hasCBEIndicator =
        lowerText.contains('cbe') ||
        lowerText.contains('commercial bank') ||
        lowerText.contains('banking with cbe') ||
        lowerText.contains('ንግድ ባንክ') ||
        lowerText.contains('mbreciept.cbe.com.et');

    if (hasCBEIndicator && hasIncomingIndicator) {
      return _cbeParser;
    }

    // No confident provider detection → return null
    // Examples that reach here:
    // - "Please send 500 Birr" (no provider)
    // - "I received 300 ETB" (personal message)
    // - "Telebirr promotion! Win 1000 ETB" (promo, but caught by native filter)
    return null;
  }

  /// Trigger sync queue (non-blocking)
  ///
  /// Best-effort sync to Firestore
  /// If network unavailable, events remain in local DB for later sync
  /// If network available, syncs immediately
  ///
  /// Does NOT block notification processing
  void _triggerSyncQueue() {
    // Fire-and-forget sync
    // SyncQueue handles network check, retry logic, etc.
    SyncQueueService.instance.syncPendingEvents().catchError((e) {
      // Log but don't crash
      print('⚠️ Sync queue trigger failed: $e');
      // Return dummy result to satisfy catchError
      return SyncResult(
        success: false,
        message: 'Trigger failed',
        syncedCount: 0,
        failedCount: 0,
      );
    });
  }

  /// Dispose resources
  void dispose() {
    _telebirrParser = null;
    _cbeParser = null;
    onNotificationParsed = null;
  }

  // ==================== TESTING/DEBUG METHODS ====================

  /// Simulate notification (for testing)
  ///
  /// TEST ONLY - allows testing notification flow without Android layer
  Future<Map<String, dynamic>> simulateNotification({
    required String packageName,
    required String text,
    DateTime? timestamp,
  }) async {
    return await _handleNotification({
      'packageName': packageName,
      'text': text,
      'timestamp':
          timestamp?.millisecondsSinceEpoch ??
          DateTime.now().millisecondsSinceEpoch,
    });
  }

  /// Get provider from text content (for debugging/testing)
  ///
  /// Returns: 'telebirr', 'cbe', or null
  ///
  /// NOTE: This uses same logic as _selectParser but without structure validation
  /// For production use, _selectParser is called (with structure checks)
  String? detectProvider(String text) {
    final lowerText = text.toLowerCase();

    // Telebirr indicators (from real samples)
    if (lowerText.contains('telebirr') ||
        lowerText.contains('ethio telecom') ||
        lowerText.contains('ኢትዮ ቴሌኮም') ||
        lowerText.contains('ቴሌብር') ||
        lowerText.contains('transactioninfo.ethiotelecom.et')) {
      return 'telebirr';
    }

    // CBE indicators (from real samples)
    if (lowerText.contains('cbe') ||
        lowerText.contains('commercial bank') ||
        lowerText.contains('banking with cbe') ||
        lowerText.contains('ንግድ ባንክ') ||
        lowerText.contains('mbreciept.cbe.com.et')) {
      return 'cbe';
    }

    return null;
  }

  /// Get notification statistics (for debugging)
  Future<NotificationStats> getStats() async {
    final pendingCount = await LocalDatabase.getPendingCount();
    final syncStatus = await SyncQueueService.instance.getSyncStatus();

    return NotificationStats(
      pendingSync: pendingCount,
      failedSync: syncStatus.failedCount,
      isSyncing: syncStatus.isSyncing,
    );
  }
}

/// Notification statistics (for debugging)
class NotificationStats {
  final int pendingSync;
  final int failedSync;
  final bool isSyncing;

  NotificationStats({
    required this.pendingSync,
    required this.failedSync,
    required this.isSyncing,
  });

  @override
  String toString() {
    return 'NotificationStats(pending: $pendingSync, failed: $failedSync, syncing: $isSyncing)';
  }
}
