import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;

/// Reporting tier level (V1 always uses [ReportsLevel.basic] per D23).
enum ReportsLevel {
  basic,
  advanced,
}

/// Immutable business-level entitlements model.
///
/// Single source of truth for plan limits and allowed banks (`PREMIUM_SPEC.md` §2.2, §3).
/// Read from `businesses/{businessId}` (`subscriptionTier` + `premiumExpiresAt`).
///
/// Fail-closed rule (Rule 2 / RDP-47):
/// Missing document, missing fields, invalid values, or expired `premiumExpiresAt`
/// always evaluate to [Entitlements.free]. Never guess premium.
class Entitlements {
  final String tier; // 'free' | 'premium'
  final int maxEmployees;
  final int dailyPaymentLimit;
  final int retentionDays;
  final List<String> allowedBanks;
  final bool canManualEntry;
  final bool canExportData;
  final ReportsLevel reportsLevel;
  final DateTime? premiumExpiresAt;

  /// V1 settled constant: max concurrent active PaymentRequests per employee
  /// in both Free and Premium tiers (`RUNTIME_DATA_POLICY.md` §8.7).
  static const int maxConcurrentActiveRequestsPerEmployee = 3;

  static const List<String> freeBanks = <String>[
    'telebirr',
    'cbe',
  ];

  // O95 (owner 2026-11-03, done 2026-11-20): Premium = 4 banks; Dashen dropped.
  // The server checks the plan for 'awash' / 'boa' (firestore.rules
  // bankAllowedForShop) — this list alone is not the protection.
  static const List<String> premiumBanks = <String>[
    'telebirr',
    'cbe',
    'awash',
    'boa',
  ];

  const Entitlements({
    required this.tier,
    required this.maxEmployees,
    required this.dailyPaymentLimit,
    required this.retentionDays,
    required this.allowedBanks,
    required this.canManualEntry,
    required this.canExportData,
    required this.reportsLevel,
    this.premiumExpiresAt,
  });

  /// Fail-closed default: Free tier (D9=1, D18=20, retention=7, D24=2 banks, D21-D23=V2).
  static const Entitlements free = Entitlements(
    tier: 'free',
    maxEmployees: 1,
    dailyPaymentLimit: 20,
    retentionDays: 7,
    allowedBanks: freeBanks,
    canManualEntry: false,
    canExportData: false,
    reportsLevel: ReportsLevel.basic,
    premiumExpiresAt: null,
  );

  /// Active Premium tier template (D10=2, D18=50, retention=14, 4 banks, D21-D23=V2).
  factory Entitlements.premium({DateTime? expiresAt}) {
    return Entitlements(
      tier: 'premium',
      maxEmployees: 2,
      dailyPaymentLimit: 50,
      retentionDays: 14,
      allowedBanks: premiumBanks,
      canManualEntry: false,
      canExportData: false,
      reportsLevel: ReportsLevel.basic,
      premiumExpiresAt: expiresAt,
    );
  }

  bool get isPremium => tier == 'premium';

  /// Evaluates raw `businesses/{businessId}` map data fail-closed.
  ///
  /// [now] can be injected for deterministic unit testing.
  factory Entitlements.fromBusinessMap(
    Map<String, dynamic>? data, {
    DateTime? now,
  }) {
    if (data == null) return Entitlements.free;

    try {
      final rawTier = data['subscriptionTier'];
      if (rawTier is! String || rawTier.trim().toLowerCase() != 'premium') {
        return Entitlements.free;
      }

      DateTime? expiresAt;
      final rawExpires = data['premiumExpiresAt'];
      if (rawExpires != null) {
        if (rawExpires is Timestamp) {
          expiresAt = rawExpires.toDate();
        } else if (rawExpires is DateTime) {
          expiresAt = rawExpires;
        } else {
          // Malformed expiry type -> fail closed to free
          return Entitlements.free;
        }

        final referenceNow = now ?? DateTime.now();
        if (!expiresAt.isAfter(referenceNow)) {
          // Expired premium -> fail closed to free (D25 / RDP-47)
          return Entitlements.free;
        }
      }

      return Entitlements.premium(expiresAt: expiresAt);
    } catch (e) {
      debugPrint('[Entitlements] parse failed: ${e.runtimeType}');
      return Entitlements.free;
    }
  }

  /// Evaluates a Firestore `businesses/{businessId}` snapshot fail-closed.
  factory Entitlements.fromBusinessDoc(
    DocumentSnapshot<Map<String, dynamic>>? snap, {
    DateTime? now,
  }) {
    if (snap == null || !snap.exists) {
      return Entitlements.free;
    }
    return Entitlements.fromBusinessMap(snap.data(), now: now);
  }

  /// Checks whether [providerId] (e.g. 'telebirr', 'cbe', 'awash') is allowed.
  bool isBankAllowed(String providerId) {
    final normalized = providerId.trim().toLowerCase();
    if (normalized.isEmpty) return false;
    if (normalized == 'cbe_birr') {
      return allowedBanks.contains('cbe');
    }
    if (normalized == 'abyssinia') {
      return allowedBanks.contains('boa');
    }
    return allowedBanks.contains(normalized);
  }
}
