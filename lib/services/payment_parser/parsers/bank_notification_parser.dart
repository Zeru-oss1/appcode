import '../models/parsed_payment_notification.dart';

/// Abstract interface for bank-specific parsers
/// 
/// Rule 10: Extensible architecture (easy to add new banks)
/// 
/// Usage:
/// ```dart
/// class TelebirrParser implements BankNotificationParser {
///   @override
///   ParsedPaymentNotification parse(String text) {
///     // Telebirr-specific parsing logic
///   }
/// }
/// ```
abstract class BankNotificationParser {
  /// Parse notification text and extract payment data
  /// 
  /// Parameters:
  /// - [notificationText]: Raw notification text from bank app
  /// 
  /// Returns:
  /// - ParsedPaymentNotification with status and extracted data
  /// 
  /// Rule 2: Fail closed - return explicit status, not null
  ParsedPaymentNotification parse(String notificationText);
}
