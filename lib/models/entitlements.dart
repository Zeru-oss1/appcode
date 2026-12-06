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
  final List<String> disabledBanks;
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

  static const List<String> supportedBanks = premiumBanks;

  /// Normalizes bank/provider IDs (including legacy aliases) to canonical IDs.
  static String normalizeBankId(String raw) {
    final normalized = raw.trim().toLowerCase();
    if (normalized == 'cbe_birr') return 'cbe';
    if (normalized == 'abyssinia') return 'boa';
    return normalized;
  }

  /// Parses Firestore/cache `disabledBanks` into an unmodifiable, deduplicated
  /// list filtered to [supportedBanks]. Missing, null, or malformed values
  /// fail closed to an empty list.
  static List<String> parseDisabledBanks(Object? raw) {
    if (raw is! List) return const <String>[];
    final seen = <String>{};
    final result = <String>[];
    for (final item in raw) {
      if (item is! String) continue;
      final normalized = normalizeBankId(item);
      if (normalized.isEmpty || !supportedBanks.contains(normalized)) continue;
      if (seen.add(normalized)) {
        result.add(normalized);
      }
    }
    if (result.isEmpty) return const <String>[];
    return List<String>.unmodifiable(result);
  }

  const Entitlements({
    required this.tier,
    required this.maxEmployees,
    required this.dailyPaymentLimit,
    required this.retentionDays,
    required this.allowedBanks,
    this.disabledBanks = const <String>[],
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
    disabledBanks: const <String>[],
    canManualEntry: false,
    canExportData: false,
    reportsLevel: ReportsLevel.basic,
    premiumExpiresAt: null,
  );

  /// Free tier preserving owner-configured [disabledBanks].
  static Entitlements freeWith({
    List<String> disabledBanks = const <String>[],
  }) {
    final parsed = parseDisabledBanks(disabledBanks);
    if (parsed.isEmpty) return Entitlements.free;
    return Entitlements(
      tier: free.tier,
      maxEmployees: free.maxEmployees,
      dailyPaymentLimit: free.dailyPaymentLimit,
      retentionDays: free.retentionDays,
      allowedBanks: free.allowedBanks,
      disabledBanks: parsed,
      canManualEntry: free.canManualEntry,
      canExportData: free.canExportData,
      reportsLevel: free.reportsLevel,
      premiumExpiresAt: null,
    );
  }

  /// Active Premium tier template (D10=2, D18=50, retention=14, 4 banks, D21-D23=V2).
  factory Entitlements.premium({
    DateTime? expiresAt,
    List<String> disabledBanks = const <String>[],
  }) {
    return Entitlements(
      tier: 'premium',
      maxEmployees: 2,
      dailyPaymentLimit: 50,
      retentionDays: 14,
      allowedBanks: premiumBanks,
      disabledBanks: parseDisabledBanks(disabledBanks),
      canManualEntry: false,
      canExportData: false,
      reportsLevel: ReportsLevel.basic,
      premiumExpiresAt: expiresAt,
    );
  }

  bool get isPremium => tier == 'premium';

  /// Plan-allowed banks minus owner-disabled banks.
  /// Keep [allowedBanks] as plan banks so history filters never hide old payments.
  List<String> get effectiveAllowedBanks => allowedBanks
      .where((b) => !disabledBanks.contains(b))
      .toList(growable: false);

  /// Evaluates raw `businesses/{businessId}` map data fail-closed.
  ///
  /// [now] can be injected for deterministic unit testing.
  factory Entitlements.fromBusinessMap(
    Map<String, dynamic>? data, {
    DateTime? now,
  }) {
    if (data == null) return Entitlements.free;

    try {
      final disabled = parseDisabledBanks(data['disabledBanks']);
      final rawTier = data['subscriptionTier'];
      if (rawTier is! String || rawTier.trim().toLowerCase() != 'premium') {
        return Entitlements.freeWith(disabledBanks: disabled);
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
          return Entitlements.freeWith(disabledBanks: disabled);
        }

        final referenceNow = now ?? DateTime.now();
        if (!expiresAt.isAfter(referenceNow)) {
          // Expired premium -> fail closed to free (D25 / RDP-47)
          return Entitlements.freeWith(disabledBanks: disabled);
        }
      }

      return Entitlements.premium(
        expiresAt: expiresAt,
        disabledBanks: disabled,
      );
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

  /// Checks whether [providerId] (e.g. 'telebirr', 'cbe', 'awash') is allowed by plan.
  bool isBankAllowed(String providerId) {
    final normalized = normalizeBankId(providerId);
    if (normalized.isEmpty) return false;
    return allowedBanks.contains(normalized);
  }

  /// Checks whether [providerId] is explicitly turned OFF by the owner.
  bool isBankDisabled(String providerId) {
    final normalized = normalizeBankId(providerId);
    if (normalized.isEmpty) return false;
    return disabledBanks.contains(normalized);
  }

  /// Checks whether [providerId] is both allowed by plan and not disabled by owner.
  bool isBankEffectivelyAllowed(String providerId) {
    final normalized = normalizeBankId(providerId);
    if (normalized.isEmpty) return false;
    return allowedBanks.contains(normalized) &&
        !disabledBanks.contains(normalized);
  }
}
