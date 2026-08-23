import '../models/parsed_payment_notification.dart';

/// Abstract interface for bank-specific parsers
///
/// Rule 10: Extensible architecture (easy to add new banks)
///
/// Usage:
/// ```dart
/// class TelebirrParser implements BankNotificationParser {
///   @override
///   ParsedPaymentNotification parse(String text, {DateTime? notificationReceivedAt}) {
///     // Telebirr-specific parsing logic
///   }
/// }
/// ```
abstract class BankNotificationParser {
  /// Parse notification text and extract payment data
  ///
  /// Parameters:
  /// - [notificationText]: Raw notification text from bank app
  /// - [notificationReceivedAt]: Optional Android notification timestamp (device time)
  ///
  /// Returns:
  /// - ParsedPaymentNotification with status and extracted data
  ///
  /// CRITICAL Timestamp Distinction:
  /// - sourceEventTime: From notification TEXT (null if missing)
  /// - notificationReceivedAt: From Android Notification object (device time)
  /// - createdAt: Parser processing time (will be server timestamp in Firestore)
  ///
  /// Rule 2: Fail closed - return explicit status, not null
  ParsedPaymentNotification parse(
    String notificationText, {
    DateTime? notificationReceivedAt,
  });
}
