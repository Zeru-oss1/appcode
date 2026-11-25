import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'entitlements_service.dart';

/// Pure selection result for O54 automatic excess-employee removal on expiry.
@immutable
class ExcessEmployeeSelection {
  final List<Map<String, dynamic>> kept;
  final List<Map<String, dynamic>> excess;

  const ExcessEmployeeSelection({
    required this.kept,
    required this.excess,
  });
}

/// UI model for the dismissible "You are back on the Free plan" card on Home.
@immutable
class PremiumDowngradeNotice {
  final String expiryKey;
  final List<String> removedEmployeeNames;

  const PremiumDowngradeNotice({
    required this.expiryKey,
    this.removedEmployeeNames = const <String>[],
  });

  bool sameAs(PremiumDowngradeNotice? other) {
    if (other == null || expiryKey != other.expiryKey) return false;
    if (removedEmployeeNames.length != other.removedEmployeeNames.length) {
      return false;
    }
    for (var i = 0; i < removedEmployeeNames.length; i++) {
      if (removedEmployeeNames[i] != other.removedEmployeeNames[i]) return false;
    }
    return true;
  }
}

/// Persisted per-(uid, businessId) downgrade state in SharedPreferences.
@immutable
class PremiumDowngradeState {
  final String uid;
  final String businessId;
  final bool wasPremium;
  final int? lastPremiumExpiresAtMs;
  final String? dismissedKey;
  final String? lastRemovedKey;
  final List<String> lastRemovedNames;

  const PremiumDowngradeState({
    required this.uid,
    required this.businessId,
    this.wasPremium = false,
    this.lastPremiumExpiresAtMs,
    this.dismissedKey,
    this.lastRemovedKey,
    this.lastRemovedNames = const <String>[],
  });

  factory PremiumDowngradeState.empty(String uid, String businessId) =>
      PremiumDowngradeState(uid: uid, businessId: businessId);

  List<String> removedNamesFor(String expiryKey) =>
      lastRemovedKey == expiryKey ? lastRemovedNames : const <String>[];

  PremiumDowngradeState copyWith({
    bool? wasPremium,
    int? lastPremiumExpiresAtMs,
    bool clearLastPremiumExpiresAtMs = false,
    String? dismissedKey,
    bool clearDismissedKey = false,
    String? lastRemovedKey,
    bool clearLastRemovedKey = false,
    List<String>? lastRemovedNames,
  }) {
    return PremiumDowngradeState(
      uid: uid,
      businessId: businessId,
      wasPremium: wasPremium ?? this.wasPremium,
      lastPremiumExpiresAtMs: clearLastPremiumExpiresAtMs
          ? null
          : (lastPremiumExpiresAtMs ?? this.lastPremiumExpiresAtMs),
      dismissedKey: clearDismissedKey
          ? null
          : (dismissedKey ?? this.dismissedKey),
      lastRemovedKey: clearLastRemovedKey
          ? null
          : (lastRemovedKey ?? this.lastRemovedKey),
      lastRemovedNames: lastRemovedNames ?? this.lastRemovedNames,
    );
  }

  String encode() => jsonEncode(<String, Object?>{
        'v': 1,
        'uid': uid,
        'shop': businessId,
        'wasPremium': wasPremium,
        'lastExpMs': lastPremiumExpiresAtMs,
        'dismissedKey': dismissedKey,
        'lastRemovedKey': lastRemovedKey,
        'lastRemovedNames': lastRemovedNames,
      });

  static PremiumDowngradeState? decode(
    String? raw, {
    required String expectedUid,
    required String expectedBusinessId,
  }) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic> || decoded['v'] != 1) return null;
      if (decoded['uid'] != expectedUid ||
          decoded['shop'] != expectedBusinessId) {
        return null;
      }
      final wasPremium = decoded['wasPremium'] == true;
      final rawExp = decoded['lastExpMs'];
      final int? lastExpMs =
          rawExp is int && rawExp > 0 ? rawExp : null;
      final rawDismissed = decoded['dismissedKey'];
      final String? dismissedKey =
          rawDismissed is String && rawDismissed.isNotEmpty
              ? rawDismissed
              : null;
      final rawRemovedKey = decoded['lastRemovedKey'];
      final String? lastRemovedKey =
          rawRemovedKey is String && rawRemovedKey.isNotEmpty
              ? rawRemovedKey
              : null;
      final rawNames = decoded['lastRemovedNames'];
      final names = <String>[
        if (rawNames is List)
          for (final item in rawNames)
            if (item is String && item.trim().isNotEmpty) item.trim(),
      ];
      return PremiumDowngradeState(
        uid: expectedUid,
        businessId: expectedBusinessId,
        wasPremium: wasPremium,
        lastPremiumExpiresAtMs: lastExpMs,
        dismissedKey: dismissedKey,
        lastRemovedKey: lastRemovedKey,
        lastRemovedNames: List<String>.unmodifiable(names),
      );
    } catch (e) {
      debugPrint('[PremiumDowngradeState] decode failed: ${e.runtimeType}');
      return null;
    }
  }
}

/// O54: Pure rules + server-clock verification + SharedPreferences persistence
/// for handling Premium expiry / downgrade to Free.
class PremiumDowngradeService {
  PremiumDowngradeService._();

  static const String _prefsKeyPrefix = 'paybirr_premium_downgrade_v1_';
  static const int _nullSortSentinel = 1 << 62;
  static Future<void> _pendingIo = Future<void>.value();

  static Future<T> _enqueue<T>(Future<T> Function() work) {
    final next = _pendingIo.then((_) => work());
    _pendingIo = next.then<void>((_) {}, onError: (_) {});
    return next;
  }

  static String _prefsKey(String uid, String businessId) =>
      '$_prefsKeyPrefix${uid}_$businessId';

  /// O54: Deterministically keeps the first-connected accepted employee(s) up to
  /// [maxAllowed] and returns the remaining accepted employee(s) to remove.
  ///
  /// Sort order (oldest / first-connected kept first):
  /// 1. `respondedAtMs` ascending (nulls last)
  /// 2. `requestedAtMs` ascending (nulls last)
  /// 3. `employeeSlot` ascending (nulls last)
  /// 4. `connectionId` ascending
  ///
  /// Pending invitations and rows without a valid `connectionId` are ignored.
  static ExcessEmployeeSelection pickExcessAcceptedEmployees(
    List<Map<String, dynamic>> employees, {
    required int maxAllowed,
  }) {
    final safeLimit = maxAllowed < 0 ? 0 : maxAllowed;
    final accepted = <Map<String, dynamic>>[
      for (final emp in employees)
        if (emp['status'] == 'accepted' &&
            emp['isPending'] != true &&
            emp['connectionId'] is String &&
            (emp['connectionId'] as String).trim().isNotEmpty)
          emp,
    ];

    if (accepted.length <= safeLimit) {
      return ExcessEmployeeSelection(
        kept: List<Map<String, dynamic>>.unmodifiable(accepted),
        excess: const <Map<String, dynamic>>[],
      );
    }

    accepted.sort((a, b) {
      final rA = _asSortInt(a['respondedAtMs']);
      final rB = _asSortInt(b['respondedAtMs']);
      if (rA != rB) return rA.compareTo(rB);

      final qA = _asSortInt(a['requestedAtMs']);
      final qB = _asSortInt(b['requestedAtMs']);
      if (qA != qB) return qA.compareTo(qB);

      final sA = _asSortInt(a['employeeSlot']);
      final sB = _asSortInt(b['employeeSlot']);
      if (sA != sB) return sA.compareTo(sB);

      final idA = (a['connectionId'] as String).trim();
      final idB = (b['connectionId'] as String).trim();
      return idA.compareTo(idB);
    });

    return ExcessEmployeeSelection(
      kept: List<Map<String, dynamic>>.unmodifiable(accepted.take(safeLimit)),
      excess: List<Map<String, dynamic>>.unmodifiable(accepted.skip(safeLimit)),
    );
  }

  static int _asSortInt(Object? raw) {
    if (raw is int && raw >= 0) return raw;
    return _nullSortSentinel;
  }

  /// Display name used on the downgrade card when an excess employee is removed.
  static String employeeDisplayLabel(Map<String, dynamic> emp) {
    final name = (emp['name'] as String? ?? '').trim();
    if (name.isNotEmpty && name.toLowerCase() != 'unknown') return name;
    final phone = (emp['phone'] as String? ?? '').trim();
    if (phone.isNotEmpty && phone != 'N/A') return phone;
    return '';
  }

  /// Stable key identifying one Premium expiry/downgrade event so dismissal
  /// persists for this expiry while a future renewal + expiry shows again.
  static String buildExpiryKey(
    ConfirmedRetentionPlan confirmedPlan,
    PremiumDowngradeState previous,
  ) {
    final expMs =
        confirmedPlan.premiumExpiresAtMs ?? previous.lastPremiumExpiresAtMs;
    if (expMs != null && expMs > 0) {
      return 'exp_$expMs';
    }
    return 'downgraded_free';
  }

  /// Server-clock check via forced Firebase Auth ID token refresh (`issuedAtTime`).
  /// Fail-closed: returns null when offline, signed out, or refresh fails.
  static Future<DateTime?> verifyServerNowUtc({
    Future<DateTime?> Function()? fetcher,
  }) async {
    try {
      if (fetcher != null) return (await fetcher())?.toUtc();
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return null;
      final token = await user
          .getIdTokenResult(true)
          .timeout(const Duration(seconds: 8));
      return token.issuedAtTime?.toUtc();
    } catch (e) {
      debugPrint(
        '[PremiumDowngradeService] server clock verify failed: ${e.runtimeType}',
      );
      return null;
    }
  }

  /// Decides whether [confirmedPlan] is SERVER-VERIFIED expired / Free.
  ///
  /// - Explicit Free (`!confirmedPlan.isPremium`): immediately `true`.
  /// - Explicit no-expiry Premium (`premiumExpiresAtMs == null`): `false`.
  /// - Premium with `premiumExpiresAtMs`: checks local clock first as a fast
  ///   pre-filter; if local clock >= expiry, verifies with [verifyServerNowUtc]
  ///   and returns `true` ONLY when `serverNowUtc >= premiumExpiresAtMs`.
  static Future<bool> isServerVerifiedExpiredOrFree(
    ConfirmedRetentionPlan confirmedPlan, {
    DateTime? localNow,
    Future<DateTime?> Function()? serverClockFetcher,
  }) async {
    if (!confirmedPlan.isPremium) return true;
    final expMs = confirmedPlan.premiumExpiresAtMs;
    if (expMs == null) return false;
    final nowUtcMs = (localNow ?? DateTime.now()).toUtc().millisecondsSinceEpoch;
    if (nowUtcMs < expMs) return false;
    final serverNow = await verifyServerNowUtc(fetcher: serverClockFetcher);
    if (serverNow == null) return false;
    return serverNow.millisecondsSinceEpoch >= expMs;
  }

  static Future<PremiumDowngradeState> loadState(
    String uid,
    String businessId,
  ) =>
      _enqueue(() async {
        if (uid.isEmpty || businessId.isEmpty) {
          return PremiumDowngradeState.empty(uid, businessId);
        }
        try {
          final prefs = await SharedPreferences.getInstance();
          final raw = prefs.getString(_prefsKey(uid, businessId));
          return PremiumDowngradeState.decode(
                raw,
                expectedUid: uid,
                expectedBusinessId: businessId,
              ) ??
              PremiumDowngradeState.empty(uid, businessId);
        } catch (e) {
          debugPrint('[PremiumDowngradeService] load failed: ${e.runtimeType}');
          return PremiumDowngradeState.empty(uid, businessId);
        }
      });

  static Future<void> _saveState(PremiumDowngradeState state) async {
    if (state.uid.isEmpty || state.businessId.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefsKey(state.uid, state.businessId),
        state.encode(),
      );
    } catch (e) {
      debugPrint('[PremiumDowngradeService] save failed: ${e.runtimeType}');
    }
  }

  /// Records that this shop currently has an active Premium subscription.
  /// Clears any prior dismissal / removed-employee notice so a future expiry
  /// can notify the owner cleanly.
  static Future<PremiumDowngradeState> recordActivePremium(
    String uid,
    String businessId, {
    int? expiresAtMs,
  }) =>
      _enqueue(() async {
        final prefs = await SharedPreferences.getInstance();
        final current = PremiumDowngradeState.decode(
              prefs.getString(_prefsKey(uid, businessId)),
              expectedUid: uid,
              expectedBusinessId: businessId,
            ) ??
            PremiumDowngradeState.empty(uid, businessId);
        final next = current.copyWith(
          wasPremium: true,
          lastPremiumExpiresAtMs: expiresAtMs,
          clearLastPremiumExpiresAtMs: expiresAtMs == null,
          clearDismissedKey: true,
          clearLastRemovedKey: true,
          lastRemovedNames: const <String>[],
        );
        await _saveState(next);
        return next;
      });

  /// Persists the name(s) of employee(s) auto-removed for [expiryKey].
  static Future<PremiumDowngradeState> recordRemovedEmployees(
    String uid,
    String businessId, {
    required String expiryKey,
    required List<String> names,
  }) =>
      _enqueue(() async {
        final prefs = await SharedPreferences.getInstance();
        final current = PremiumDowngradeState.decode(
              prefs.getString(_prefsKey(uid, businessId)),
              expectedUid: uid,
              expectedBusinessId: businessId,
            ) ??
            PremiumDowngradeState.empty(uid, businessId);
        final merged = <String>[
          ...current.removedNamesFor(expiryKey),
        ];
        for (final n in names) {
          final trimmed = n.trim();
          if (trimmed.isNotEmpty && !merged.contains(trimmed)) {
            merged.add(trimmed);
          }
        }
        final next = current.copyWith(
          wasPremium: true,
          lastRemovedKey: expiryKey,
          lastRemovedNames: List<String>.unmodifiable(merged),
        );
        await _saveState(next);
        return next;
      });

  /// Persists dismissal of the "Back on Free plan" card for [expiryKey].
  static Future<PremiumDowngradeState> dismissNotice(
    String uid,
    String businessId, {
    required String expiryKey,
  }) =>
      _enqueue(() async {
        final prefs = await SharedPreferences.getInstance();
        final current = PremiumDowngradeState.decode(
              prefs.getString(_prefsKey(uid, businessId)),
              expectedUid: uid,
              expectedBusinessId: businessId,
            ) ??
            PremiumDowngradeState.empty(uid, businessId);
        final next = current.copyWith(dismissedKey: expiryKey);
        await _saveState(next);
        return next;
      });
}
