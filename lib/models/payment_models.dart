import 'package:cloud_firestore/cloud_firestore.dart';

/// Payment Models - Phase 3: Payment Flow & SMS Integration
/// ═══════════════════════════════════════════════════════════════════════════
/// Architecture:
///   1. Employee creates PaymentRequest (expected payment)
///   2. Owner phone receives SMS → creates PaymentEvent (actual payment)
///   3. Employee claims unmatched PaymentEvent
///   4. Owner verifies sender name and approves claim
///   5. PaymentRequest status: pending → matched → confirmed/rejected
/// ═══════════════════════════════════════════════════════════════════════════

// ═══════════════════════════════════════════════════════════════════════════
// ENUMS
// ═══════════════════════════════════════════════════════════════════════════

/// Supported bank providers for SMS parsing
enum BankProvider {
  telebirr('Telebirr', 'ቴሌብር'),
  cbe('CBE', 'ንግድ ባንክ'),
  awash('Awash Bank', 'አዋሽ ባንክ'),
  dashen('Dashen Bank', 'ዳሽን ባንክ'),
  unknown('Unknown', 'ያልታወቀ');

  final String nameEn;
  final String nameAm;

  const BankProvider(this.nameEn, this.nameAm);

  String getName(bool isAmharic) => isAmharic ? nameAm : nameEn;

  static BankProvider fromString(String value) {
    return BankProvider.values.firstWhere(
      (e) => e.name.toLowerCase() == value.toLowerCase(),
      orElse: () => BankProvider.unknown,
    );
  }
}

/// Payment request status
enum PaymentRequestStatus {
  pending, // Created by employee, waiting for SMS
  matched, // Matched with PaymentEvent, waiting for owner verification
  confirmed, // Owner confirmed payment
  rejected, // Owner rejected payment
  expired, // Auto-expired after 24 hours
  cancelled; // Cancelled by employee

  bool get isPending => this == PaymentRequestStatus.pending;
  bool get isMatched => this == PaymentRequestStatus.matched;
  bool get isConfirmed => this == PaymentRequestStatus.confirmed;
  bool get isRejected => this == PaymentRequestStatus.rejected;
  bool get isExpired => this == PaymentRequestStatus.expired;
  bool get isCancelled => this == PaymentRequestStatus.cancelled;
  bool get isActive => isPending || isMatched;
  bool get isFinal => isConfirmed || isRejected || isExpired || isCancelled;
}

/// Claim status
enum ClaimStatus {
  pending, // Employee claimed, waiting for owner verification
  approved, // Owner approved claim
  rejected; // Owner rejected claim

  bool get isPending => this == ClaimStatus.pending;
  bool get isApproved => this == ClaimStatus.approved;
  bool get isRejected => this == ClaimStatus.rejected;
}

// ═══════════════════════════════════════════════════════════════════════════
// PAYMENT REQUEST (Created by Employee)
// ═══════════════════════════════════════════════════════════════════════════

/// PaymentRequest - Created by employee BEFORE receiving payment
/// 
/// Purpose: Track expected payments and match with incoming SMS
/// 
/// Flow:
///   1. Employee enters amount + sender name
///   2. PaymentRequest created with status: pending
///   3. Owner phone receives SMS → PaymentEvent created
///   4. Employee claims PaymentEvent → status: matched
///   5. Owner verifies → status: confirmed/rejected
class PaymentRequest {
  final String id; // Firestore document ID
  final String employeeUid;
  final String employeeName;
  final String ownerUid;
  final String businessName;

  final int amountCents; // ✅ INTEGER CENTS (no floating point!)
  final String senderName; // Expected sender name
  final String? note; // Optional note from employee

  final PaymentRequestStatus status;
  final String? matchedEventId; // PaymentEvent ID when matched
  final String? rejectionReason; // Owner's reason for rejection

  final DateTime createdAt;
  final DateTime? matchedAt;
  final DateTime? verifiedAt;
  final DateTime expiresAt; // Auto-expire after 24 hours

  PaymentRequest({
    required this.id,
    required this.employeeUid,
    required this.employeeName,
    required this.ownerUid,
    required this.businessName,
    required this.amountCents,
    required this.senderName,
    this.note,
    required this.status,
    this.matchedEventId,
    this.rejectionReason,
    required this.createdAt,
    this.matchedAt,
    this.verifiedAt,
    required this.expiresAt,
  });

  // ✅ Amount in Birr (for display)
  double get amountBirr => amountCents / 100.0;

  // ✅ Is expired?
  bool get isExpired => DateTime.now().isAfter(expiresAt);

  // ✅ Can be cancelled?
  bool get canBeCancelled => status.isPending;

  // ✅ Can be claimed?
  bool get canBeClaimed => status.isPending && !isExpired;

  /// Create from Firestore document
  factory PaymentRequest.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data()!;
    return PaymentRequest(
      id: doc.id,
      employeeUid: data['employeeUid'] as String,
      employeeName: data['employeeName'] as String,
      ownerUid: data['ownerUid'] as String,
      businessName: data['businessName'] as String,
      amountCents: data['amountCents'] as int,
      senderName: data['senderName'] as String,
      note: data['note'] as String?,
      status: PaymentRequestStatus.values.byName(data['status'] as String),
      matchedEventId: data['matchedEventId'] as String?,
      rejectionReason: data['rejectionReason'] as String?,
      createdAt: (data['createdAt'] as Timestamp).toDate(),
      matchedAt: data['matchedAt'] != null
          ? (data['matchedAt'] as Timestamp).toDate()
          : null,
      verifiedAt: data['verifiedAt'] != null
          ? (data['verifiedAt'] as Timestamp).toDate()
          : null,
      expiresAt: (data['expiresAt'] as Timestamp).toDate(),
    );
  }

  /// Convert to Firestore document
  Map<String, dynamic> toFirestore() {
    return {
      'employeeUid': employeeUid,
      'employeeName': employeeName,
      'ownerUid': ownerUid,
      'businessName': businessName,
      'amountCents': amountCents,
      'senderName': senderName,
      'note': note,
      'status': status.name,
      'matchedEventId': matchedEventId,
      'rejectionReason': rejectionReason,
      'createdAt': Timestamp.fromDate(createdAt),
      'matchedAt': matchedAt != null ? Timestamp.fromDate(matchedAt!) : null,
      'verifiedAt':
          verifiedAt != null ? Timestamp.fromDate(verifiedAt!) : null,
      'expiresAt': Timestamp.fromDate(expiresAt),
    };
  }

  /// Create new PaymentRequest (for employee)
  factory PaymentRequest.create({
    required String employeeUid,
    required String employeeName,
    required String ownerUid,
    required String businessName,
    required int amountCents,
    required String senderName,
    String? note,
  }) {
    final now = DateTime.now();
    return PaymentRequest(
      id: '', // Firestore will generate
      employeeUid: employeeUid,
      employeeName: employeeName,
      ownerUid: ownerUid,
      businessName: businessName,
      amountCents: amountCents,
      senderName: senderName,
      note: note,
      status: PaymentRequestStatus.pending,
      matchedEventId: null,
      rejectionReason: null,
      createdAt: now,
      matchedAt: null,
      verifiedAt: null,
      expiresAt: now.add(const Duration(hours: 24)), // 24 hour expiry
    );
  }

  /// Copy with modified fields
  PaymentRequest copyWith({
    String? id,
    PaymentRequestStatus? status,
    String? matchedEventId,
    String? rejectionReason,
    DateTime? matchedAt,
    DateTime? verifiedAt,
  }) {
    return PaymentRequest(
      id: id ?? this.id,
      employeeUid: employeeUid,
      employeeName: employeeName,
      ownerUid: ownerUid,
      businessName: businessName,
      amountCents: amountCents,
      senderName: senderName,
      note: note,
      status: status ?? this.status,
      matchedEventId: matchedEventId ?? this.matchedEventId,
      rejectionReason: rejectionReason ?? this.rejectionReason,
      createdAt: createdAt,
      matchedAt: matchedAt ?? this.matchedAt,
      verifiedAt: verifiedAt ?? this.verifiedAt,
      expiresAt: expiresAt,
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// PAYMENT EVENT (Created by SMS Parser on Owner Phone)
// ═══════════════════════════════════════════════════════════════════════════

/// PaymentEvent - Created automatically when SMS is received
/// 
/// Purpose: Represent actual payment detected from bank SMS
/// 
/// Flow:
///   1. Owner phone receives SMS from bank
///   2. SMS parsed → PaymentEvent created
///   3. Employee sees unclaimed events → creates Claim
///   4. Owner verifies claim → links to PaymentRequest
class PaymentEvent {
  final String id; // Firestore document ID
  final String ownerUid;
  final String businessName;

  final BankProvider bank; // Which bank sent the SMS
  final int amountCents; // ✅ INTEGER CENTS
  final String senderName; // Extracted from SMS
  final String referenceId; // Bank reference/transaction ID
  final String? rawSmsText; // Full SMS text (for debugging)

  final DateTime sourceEventTime; // ✅ Time from SMS (bank timestamp)
  final DateTime createdAt; // When parsed by app

  final bool isClaimed; // Has any employee claimed?
  final String? claimedByRequestId; // Linked PaymentRequest (if matched)
  final DateTime? claimedAt;

  PaymentEvent({
    required this.id,
    required this.ownerUid,
    required this.businessName,
    required this.bank,
    required this.amountCents,
    required this.senderName,
    required this.referenceId,
    this.rawSmsText,
    required this.sourceEventTime,
    required this.createdAt,
    required this.isClaimed,
    this.claimedByRequestId,
    this.claimedAt,
  });

  // ✅ Amount in Birr
  double get amountBirr => amountCents / 100.0;

  // ✅ Can be claimed?
  bool get canBeClaimed => !isClaimed;

  // ✅ Is recent? (within last 7 days)
  bool get isRecent {
    final daysSinceEvent = DateTime.now().difference(sourceEventTime).inDays;
    return daysSinceEvent <= 7;
  }

  /// Create from Firestore document
  factory PaymentEvent.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data()!;
    return PaymentEvent(
      id: doc.id,
      ownerUid: data['ownerUid'] as String,
      businessName: data['businessName'] as String,
      bank: BankProvider.fromString(data['bank'] as String),
      amountCents: data['amountCents'] as int,
      senderName: data['senderName'] as String,
      referenceId: data['referenceId'] as String,
      rawSmsText: data['rawSmsText'] as String?,
      sourceEventTime: (data['sourceEventTime'] as Timestamp).toDate(),
      createdAt: (data['createdAt'] as Timestamp).toDate(),
      isClaimed: data['isClaimed'] as bool? ?? false,
      claimedByRequestId: data['claimedByRequestId'] as String?,
      claimedAt: data['claimedAt'] != null
          ? (data['claimedAt'] as Timestamp).toDate()
          : null,
    );
  }

  /// Convert to Firestore document
  Map<String, dynamic> toFirestore() {
    return {
      'ownerUid': ownerUid,
      'businessName': businessName,
      'bank': bank.name,
      'amountCents': amountCents,
      'senderName': senderName,
      'referenceId': referenceId,
      'rawSmsText': rawSmsText,
      'sourceEventTime': Timestamp.fromDate(sourceEventTime),
      'createdAt': Timestamp.fromDate(createdAt),
      'isClaimed': isClaimed,
      'claimedByRequestId': claimedByRequestId,
      'claimedAt': claimedAt != null ? Timestamp.fromDate(claimedAt!) : null,
    };
  }

  /// Create new PaymentEvent (from SMS parser)
  factory PaymentEvent.create({
    required String ownerUid,
    required String businessName,
    required BankProvider bank,
    required int amountCents,
    required String senderName,
    required String referenceId,
    String? rawSmsText,
    required DateTime sourceEventTime,
  }) {
    return PaymentEvent(
      id: referenceId, // ✅ Use reference ID as document ID (deduplication!)
      ownerUid: ownerUid,
      businessName: businessName,
      bank: bank,
      amountCents: amountCents,
      senderName: senderName,
      referenceId: referenceId,
      rawSmsText: rawSmsText,
      sourceEventTime: sourceEventTime,
      createdAt: DateTime.now(),
      isClaimed: false,
      claimedByRequestId: null,
      claimedAt: null,
    );
  }

  /// Copy with modified fields
  PaymentEvent copyWith({
    bool? isClaimed,
    String? claimedByRequestId,
    DateTime? claimedAt,
  }) {
    return PaymentEvent(
      id: id,
      ownerUid: ownerUid,
      businessName: businessName,
      bank: bank,
      amountCents: amountCents,
      senderName: senderName,
      referenceId: referenceId,
      rawSmsText: rawSmsText,
      sourceEventTime: sourceEventTime,
      createdAt: createdAt,
      isClaimed: isClaimed ?? this.isClaimed,
      claimedByRequestId: claimedByRequestId ?? this.claimedByRequestId,
      claimedAt: claimedAt ?? this.claimedAt,
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// CLAIM (Employee claims a PaymentEvent)
// ═══════════════════════════════════════════════════════════════════════════

/// Claim - Employee claims ownership of a PaymentEvent
/// 
/// Purpose: Link PaymentRequest to PaymentEvent with owner verification
/// 
/// Flow:
///   1. Employee sees unclaimed PaymentEvent
///   2. Employee creates Claim (links requestId + eventId)
///   3. Owner sees Claim with sender name verification
///   4. Owner approves/rejects Claim
///   5. If approved → PaymentRequest.status = confirmed
class Claim {
  final String id; // Firestore document ID
  final String requestId; // PaymentRequest ID
  final String eventId; // PaymentEvent ID

  final String employeeUid;
  final String employeeName;
  final String ownerUid;

  final int amountCents; // From PaymentRequest
  final String expectedSenderName; // From PaymentRequest
  final String actualSenderName; // From PaymentEvent
  final BankProvider bank; // From PaymentEvent

  final ClaimStatus status;
  final String? verificationNote; // Owner's note on approval/rejection

  final DateTime createdAt;
  final DateTime? verifiedAt;

  Claim({
    required this.id,
    required this.requestId,
    required this.eventId,
    required this.employeeUid,
    required this.employeeName,
    required this.ownerUid,
    required this.amountCents,
    required this.expectedSenderName,
    required this.actualSenderName,
    required this.bank,
    required this.status,
    this.verificationNote,
    required this.createdAt,
    this.verifiedAt,
  });

  // ✅ Amount in Birr
  double get amountBirr => amountCents / 100.0;

  // ✅ Do names match? (fuzzy comparison)
  bool get namesMatch {
    final expected = expectedSenderName.toLowerCase().trim();
    final actual = actualSenderName.toLowerCase().trim();
    return expected == actual || actual.contains(expected);
  }

  // ✅ Needs owner verification?
  bool get needsVerification => status.isPending;

  /// Create from Firestore document
  factory Claim.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data()!;
    return Claim(
      id: doc.id,
      requestId: data['requestId'] as String,
      eventId: data['eventId'] as String,
      employeeUid: data['employeeUid'] as String,
      employeeName: data['employeeName'] as String,
      ownerUid: data['ownerUid'] as String,
      amountCents: data['amountCents'] as int,
      expectedSenderName: data['expectedSenderName'] as String,
      actualSenderName: data['actualSenderName'] as String,
      bank: BankProvider.fromString(data['bank'] as String),
      status: ClaimStatus.values.byName(data['status'] as String),
      verificationNote: data['verificationNote'] as String?,
      createdAt: (data['createdAt'] as Timestamp).toDate(),
      verifiedAt: data['verifiedAt'] != null
          ? (data['verifiedAt'] as Timestamp).toDate()
          : null,
    );
  }

  /// Convert to Firestore document
  Map<String, dynamic> toFirestore() {
    return {
      'requestId': requestId,
      'eventId': eventId,
      'employeeUid': employeeUid,
      'employeeName': employeeName,
      'ownerUid': ownerUid,
      'amountCents': amountCents,
      'expectedSenderName': expectedSenderName,
      'actualSenderName': actualSenderName,
      'bank': bank.name,
      'status': status.name,
      'verificationNote': verificationNote,
      'createdAt': Timestamp.fromDate(createdAt),
      'verifiedAt':
          verifiedAt != null ? Timestamp.fromDate(verifiedAt!) : null,
    };
  }

  /// Create new Claim (employee claims event)
  factory Claim.create({
    required String requestId,
    required String eventId,
    required String employeeUid,
    required String employeeName,
    required String ownerUid,
    required int amountCents,
    required String expectedSenderName,
    required String actualSenderName,
    required BankProvider bank,
  }) {
    return Claim(
      id: '', // Firestore will generate
      requestId: requestId,
      eventId: eventId,
      employeeUid: employeeUid,
      employeeName: employeeName,
      ownerUid: ownerUid,
      amountCents: amountCents,
      expectedSenderName: expectedSenderName,
      actualSenderName: actualSenderName,
      bank: bank,
      status: ClaimStatus.pending,
      verificationNote: null,
      createdAt: DateTime.now(),
      verifiedAt: null,
    );
  }

  /// Copy with modified fields
  Claim copyWith({
    ClaimStatus? status,
    String? verificationNote,
    DateTime? verifiedAt,
  }) {
    return Claim(
      id: id,
      requestId: requestId,
      eventId: eventId,
      employeeUid: employeeUid,
      employeeName: employeeName,
      ownerUid: ownerUid,
      amountCents: amountCents,
      expectedSenderName: expectedSenderName,
      actualSenderName: actualSenderName,
      bank: bank,
      status: status ?? this.status,
      verificationNote: verificationNote ?? this.verificationNote,
      createdAt: createdAt,
      verifiedAt: verifiedAt ?? this.verifiedAt,
    );
  }
}
