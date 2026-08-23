/// Payment Notification Parser Service - Main Entry Point
///
/// This is a barrel file that exports all parser components.
/// Use this for clean imports in your app.
///
/// Usage:
/// ```dart
/// import 'package:paybirr/services/payment_parser/payment_notification_parser.dart';
///
/// final parser = TelebirrParser();
/// final result = parser.parse(notificationText);
/// ```
library;

// Models
export 'models/parse_status.dart';
export 'models/reference_type.dart';
export 'models/parsed_payment_notification.dart';

// Parsers
export 'parsers/bank_notification_parser.dart';
export 'parsers/telebirr_parser.dart';
export 'parsers/cbe_parser.dart';

// TODO: Task 1.4 - Add main PaymentNotificationParser service
