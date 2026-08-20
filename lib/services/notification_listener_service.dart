import 'dart:async';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'sms_parser_service.dart';
import 'firebase_service.dart';
import 'app_session.dart';

/// Notification Listener Service - Android SMS Background Listener
/// ═══════════════════════════════════════════════════════════════════════════
/// 
/// Purpose: Listen to incoming SMS in background and create PaymentEvents
/// 
/// Architecture:
///   1. Android NotificationListenerService (Kotlin) listens to SMS
///   2. Filters bank SMS (Telebirr, CBE, etc.)
///   3. Sends SMS to Flutter via MethodChannel
///   4. Flutter parses SMS and creates PaymentEvent in Firestore
///   5. Push notification sent to owner
/// 
/// Platform: Android only (iOS doesn't allow SMS reading)
/// 
/// Required Permissions:
///   - android.permission.RECEIVE_SMS
///   - android.permission.READ_SMS
///   - NotificationListener permission (user must enable in settings)
/// 
/// ═══════════════════════════════════════════════════════════════════════════

class NotificationListenerService {
  // ── Singleton ──────────────────────────────────────────────────
  static final NotificationListenerService _instance =
      NotificationListenerService._internal();
  factory NotificationListenerService() => _instance;
  NotificationListenerService._internal();

  // ── MethodChannel for Android communication ────────────────────
  static const MethodChannel _channel =
      MethodChannel('com.paybirr.app/sms_listener');

  // ── Firestore ──────────────────────────────────────────────────
  final _db = FirebaseFirestore.instance;

  // ── Internal state ─────────────────────────────────────────────
  bool _isInitialized = false;
  bool _isListening = false;

  // ── Event stream for UI ────────────────────────────────────────
  final _smsReceivedController =
      StreamController<ParsedSms>.broadcast();

  Stream<ParsedSms> get smsReceivedStream => _smsReceivedController.stream;

  // ═══════════════════════════════════════════════════════════════════════════
  // INITIALIZATION
  // ═══════════════════════════════════════════════════════════════════════════

  /// Initialize SMS listener
  /// Call this when owner logs in
  Future<void> initialize() async {
    if (_isInitialized) return;

    // Set up method call handler
    _channel.setMethodCallHandler(_handleMethodCall);

    _isInitialized = true;
    print('✅ NotificationListenerService initialized');
  }

  /// Start listening to SMS (owner only)
  /// Call this after owner completes profile setup
  Future<bool> startListening() async {
    if (_isListening) return true;

    // Check if user is owner
    if (AppSession.role != 'owner') {
      print('❌ SMS listener only for owners');
      return false;
    }

    try {
      // Request permissions and start Android service
      final result = await _channel.invokeMethod('startSmsListener');
      _isListening = result == true;

      if (_isListening) {
        print('✅ SMS listener started');
      } else {
        print('❌ SMS listener failed to start');
      }

      return _isListening;
    } catch (e) {
      print('❌ Error starting SMS listener: $e');
      return false;
    }
  }

  /// Stop listening to SMS
  Future<void> stopListening() async {
    if (!_isListening) return;

    try {
      await _channel.invokeMethod('stopSmsListener');
      _isListening = false;
      print('✅ SMS listener stopped');
    } catch (e) {
      print('❌ Error stopping SMS listener: $e');
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // ANDROID METHOD CALL HANDLER
  // ═══════════════════════════════════════════════════════════════════════════

  /// Handle incoming method calls from Android
  Future<dynamic> _handleMethodCall(MethodCall call) async {
    switch (call.method) {
      case 'onSmsReceived':
        await _onSmsReceived(call.arguments);
        return true;

      case 'onPermissionDenied':
        print('⚠️ SMS permission denied');
        return true;

      default:
        print('⚠️ Unknown method: ${call.method}');
        return false;
    }
  }

  /// Handle SMS received from Android
  Future<void> _onSmsReceived(dynamic arguments) async {
    try {
      final smsText = arguments['message'] as String;
      final sender = arguments['sender'] as String;
      final timestamp = arguments['timestamp'] as int?;

      print('📩 SMS received from $sender');

      // Parse SMS
      final parsed = SmsParserService.parse(smsText, sender);

      if (parsed == null) {
        print('   ℹ️ Not a payment SMS, ignoring');
        return;
      }

      print('   ✅ Payment SMS detected: ${parsed.amountBirr} ETB from ${parsed.senderName}');

      // Create PaymentEvent in Firestore
      await _createPaymentEvent(parsed);

      // Notify UI
      _smsReceivedController.add(parsed);
    } catch (e, stack) {
      print('❌ Error processing SMS: $e');
      print(stack);
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // PAYMENT EVENT CREATION
  // ═══════════════════════════════════════════════════════════════════════════

  /// Create PaymentEvent from parsed SMS
  Future<void> _createPaymentEvent(ParsedSms parsed) async {
    try {
      // Get current owner info
      final ownerUid = FirebaseService.currentUserId;
      if (ownerUid == null) {
        print('❌ Cannot create PaymentEvent: No user logged in');
        return;
      }

      final businessName = AppSession.businessName;
      if (businessName.isEmpty) {
        print('❌ Cannot create PaymentEvent: No business name');
        return;
      }

      // Convert to PaymentEvent
      final event = parsed.toPaymentEvent(
        ownerUid: ownerUid,
        businessName: businessName,
      );

      // Save to Firestore (using reference ID as document ID for deduplication)
      await _db
          .collection('paymentEvents')
          .doc(event.referenceId)
          .set(event.toFirestore(), SetOptions(merge: true));

      print('✅ PaymentEvent created: ${event.referenceId}');
    } catch (e, stack) {
      print('❌ Error creating PaymentEvent: $e');
      print(stack);
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // PERMISSION MANAGEMENT
  // ═══════════════════════════════════════════════════════════════════════════

  /// Check if SMS permission is granted
  Future<bool> hasPermission() async {
    try {
      final result = await _channel.invokeMethod('checkSmsPermission');
      return result == true;
    } catch (e) {
      print('❌ Error checking permission: $e');
      return false;
    }
  }

  /// Request SMS permission
  Future<bool> requestPermission() async {
    try {
      final result = await _channel.invokeMethod('requestSmsPermission');
      return result == true;
    } catch (e) {
      print('❌ Error requesting permission: $e');
      return false;
    }
  }

  /// Open notification listener settings
  /// User must manually enable notification access for the app
  Future<void> openNotificationSettings() async {
    try {
      await _channel.invokeMethod('openNotificationSettings');
    } catch (e) {
      print('❌ Error opening settings: $e');
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // TEST MODE (Development)
  // ═══════════════════════════════════════════════════════════════════════════

  /// Simulate receiving SMS (for testing without real SMS)
  Future<void> simulateSms({
    required String smsText,
    required String sender,
  }) async {
    print('🧪 Simulating SMS from $sender');
    await _onSmsReceived({
      'message': smsText,
      'sender': sender,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // CLEANUP
  // ═══════════════════════════════════════════════════════════════════════════

  /// Dispose resources
  Future<void> dispose() async {
    await stopListening();
    await _smsReceivedController.close();
    _isInitialized = false;
  }
}
