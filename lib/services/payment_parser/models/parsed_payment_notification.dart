import 'parse_status.dart';
import 'reference_type.dart';

/// Result of parsing a bank notification
///
/// Rule 1: Money as int (amountMinor in cents)
/// Rule 6: Dual timestamps (source + created)
/// Rule 9: localRawPayload for debugging only (NOT sent to Firestore)
class ParsedPaymentNotification {
  /// Parse status (success or specific error)
  final ParseStatus status;

  /// Provider ID ("telebirr", "cbe", etc.)
  final String providerId;

  /// Amount in minor units (cents)
  /// Example: 500.00 ETB = 50000 cents
  ///
  /// Rule 1: NEVER use double for money!
  final int? amountMinor;

  /// Sender name extracted from notification
  /// Can be Amharic or English: "አበበ ከበደ" or "ABEBE KEBEDE"
  /// Can be organization: "Commercial Bank of Ethiopia"
  final String? senderName;

  /// Receiver/destination account extracted from notification
  ///
  /// This is the owner's account identifier that received the payment.
  ///
  /// Examples:
  /// - CBE: "1000******1234" (masked)
  /// - Telebirr: "251900277951"
  /// - May be null if not present in notification
  ///
  /// IMPORTANT IDENTITY SEPARATION:
  /// - receiverAccount = owner's account that received money
  /// - senderName = payer who sent money
  /// - These are DIFFERENT entities
  ///
  /// PRIVACY RULE:
  /// - If full account number present, may need masking for employee
  /// - Employee-facing projection decided separately
  /// - This field stores what parser extracts
  final String? receiverAccount;

  /// Current balance in minor units (cents)
  /// Example: 206.33 ETB = 20633 cents
  ///
  /// Only available for CBE notifications
  /// Rule 1: NEVER use double for money!
  final int? currentBalanceMinor;

  /// Transaction reference ID
  ///
  /// Priority:
  /// 1. Bank reference (e.g., "TXN123456") - STRONG
  /// 2. CBE v2 receipt hash (e.g., "v2-abc123") - STRONG
  /// 3. Fallback identity (e.g., "FALLBACK_telebirr_50000_...") - WEAK
  ///
  /// CRITICAL: Fallback identity is NOT a true transaction reference!
  /// Rule 5: Reference ID is primary key for deduplication
  final String? referenceId;

  /// Type of reference (strong provider reference vs fallback identity)
  ///
  /// CRITICAL DISTINCTION:
  /// - strong: True provider transaction ID (can use for deduplication)
  /// - fallback: Generated fingerprint (NOT guaranteed unique)
  /// - missing: No reference available
  final ReferenceType referenceType;

  /// Bank's timestamp from notification text
  ///
  /// ⚠️ CRITICAL: This is the transaction time from the bank notification TEXT
  /// Example: "Date: 20/08/2026 14:30" → parsed DateTime
  ///
  /// If missing in notification → null (NOT DateTime.now())
  ///
  /// Rule 6: Source event time (when bank says payment happened)
  final DateTime? sourceEventTime;

  /// Android notification received timestamp
  ///
  /// ⚠️ DEVICE TIME: When notification arrived at device
  /// This comes from Android Notification object, NOT notification text
  ///
  /// May be inaccurate if user changed device clock
  ///
  /// Rule: Device timestamp for ordering/deduplication hints only
  final DateTime? notificationReceivedAt;

  /// Parser execution timestamp
  ///
  /// ⚠️ LOCAL PROCESSING TIME: When PayBirr parsed this notification
  /// This will be replaced by authoritative server timestamp in Firestore
  ///
  /// Rule 6: Processing time (NOT source event time, NOT server timestamp)
  final DateTime createdAt;

  /// Raw notification text (LOCAL DEBUG ONLY)
  ///
  /// ⚠️ Rule 9: NEVER send this to Firestore!
  /// Privacy violation - may contain sensitive info
  final String? localRawPayload;

  /// Constructor
  const ParsedPaymentNotification({
    required this.status,
    required this.providerId,
    required this.createdAt,
    required this.referenceType,
    this.amountMinor,
    this.senderName,
    this.receiverAccount,
    this.currentBalanceMinor,
    this.referenceId,
    this.sourceEventTime,
    this.notificationReceivedAt,
    this.localRawPayload,
  });

  /// Success check
  ///
  /// A notification is successfully parsed if:
  /// - status == parsed
  /// - Has structured payment data (amount, sender info)
  ///
  /// IMPORTANT: isSuccess does NOT mean:
  /// - "100% unique transaction"
  /// - "guaranteed deduplication"
  /// - "ready for PaymentEvent creation"
  ///
  /// It only means: "parser extracted trusted payment information"
  bool get isSuccess => status == ParseStatus.parsed && amountMinor != null;

  /// Display amount in birr (for UI only)
  ///
  /// Rule 1: Convert int to double ONLY for display
  /// WARNING: NEVER use this for financial calculations!
  double? get displayAmount {
    if (amountMinor == null) return null;
    return amountMinor! / 100.0;
  }

  /// Display balance in birr (for UI only)
  ///
  /// Rule 1: Convert int to double ONLY for display
  /// WARNING: NEVER use this for financial calculations!
  double? get displayBalance {
    if (currentBalanceMinor == null) return null;
    return currentBalanceMinor! / 100.0;
  }

  /// Check if reference is strong provider reference
  bool get hasStrongReference => referenceType == ReferenceType.strong;

  /// Check if reference is fallback identity (NOT true transaction reference)
  bool get hasFallbackIdentity => referenceType == ReferenceType.fallback;

  /// Check if reference is weak (composite fallback) - DEPRECATED
  /// Use hasFallbackIdentity instead
  @Deprecated(
    'Use hasFallbackIdentity or referenceType == ReferenceType.fallback',
  )
  bool get isWeakReference {
    return referenceId != null && referenceId!.startsWith('FALLBACK_');
  }

  @override
  String toString() {
    return 'ParsedPaymentNotification('
        'status: $status, '
        'provider: $providerId, '
        'amount: ${displayAmount?.toStringAsFixed(2)} ETB, '
        'sender: $senderName, '
        'receiver: $receiverAccount, '
        'ref: $referenceId, '
        'refType: $referenceType, '
        'sourceTime: $sourceEventTime, '
        'createdAt: $createdAt'
        ')';
  }

  /// Copy with (for testing and modifications)
  ParsedPaymentNotification copyWith({
    ParseStatus? status,
    String? providerId,
    int? amountMinor,
    String? senderName,
    String? receiverAccount,
    int? currentBalanceMinor,
    String? referenceId,
    ReferenceType? referenceType,
    DateTime? sourceEventTime,
    DateTime? notificationReceivedAt,
    DateTime? createdAt,
    String? localRawPayload,
  }) {
    return ParsedPaymentNotification(
      status: status ?? this.status,
      providerId: providerId ?? this.providerId,
      amountMinor: amountMinor ?? this.amountMinor,
      senderName: senderName ?? this.senderName,
      receiverAccount: receiverAccount ?? this.receiverAccount,
      currentBalanceMinor: currentBalanceMinor ?? this.currentBalanceMinor,
      referenceId: referenceId ?? this.referenceId,
      referenceType: referenceType ?? this.referenceType,
      sourceEventTime: sourceEventTime ?? this.sourceEventTime,
      notificationReceivedAt:
          notificationReceivedAt ?? this.notificationReceivedAt,
      createdAt: createdAt ?? this.createdAt,
      localRawPayload: localRawPayload ?? this.localRawPayload,
    );
  }
}
