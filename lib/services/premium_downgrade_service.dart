import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'entitlements_service.dart';

/// Server-clock verification outcome for a confirmed plan snapshot.
/// Distinguishes [unverified] (offline/error — take no action) from
/// [activePremium] and [expiredOrFree].
enum PremiumExpiryVerification {
  activePremium,
  expiredOrFree,
  unverified,
}

/// Pure selection result for O54 automatic excess-employee / pending-invite
/// reduction on expiry.
@immutable
class ExcessEmployeeSelection {
  final List<Map<String, dynamic>> kept;
  final List<Map<String, dynamic>> excess;
  final List<Map<String, dynamic>> keptPending;
  final List<Map<String, dynamic>> excessPending;

  const ExcessEmployeeSelection({
    required this.kept,
    required this.excess,
    this.keptPending = const <Map<String, dynamic>>[],
    this.excessPending = const <Map<String, dynamic>>[],
  });

  bool get hasExcess => excess.isNotEmpty || excessPending.isNotEmpty;
}

/// UI model for the dismissible "You are back on the Free plan" card on Home.
@immutable
class PremiumDowngradeNotice {
  final String expiryKey;
  final List<String> removedEmployeeNames;
  final int cancelledPendingCount;

  const PremiumDowngradeNotice({
    required this.expiryKey,
    this.removedEmployeeNames = const <String>[],
    this.cancelledPendingCount = 0,
  });

  bool sameAs(PremiumDowngradeNotice? other) {
    if (other == null ||
        expiryKey != other.expiryKey ||
        cancelledPendingCount != other.cancelledPendingCount) {
      return false;
    }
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
  final String? remindedKey;
  final String? lastRemovedKey;
  final List<String> lastRemovedNames;
  final int lastCancelledPendingCount;

  const PremiumDowngradeState({
    required this.uid,
    required this.businessId,
    this.wasPremium = false,
    this.lastPremiumExpiresAtMs,
    this.dismissedKey,
    this.remindedKey,
    this.lastRemovedKey,
    this.lastRemovedNames = const <String>[],
    this.lastCancelledPendingCount = 0,
  });

  factory PremiumDowngradeState.empty(String uid, String businessId) =>
      PremiumDowngradeState(uid: uid, businessId: businessId);

  List<String> removedNamesFor(String expiryKey) =>
      lastRemovedKey == expiryKey ? lastRemovedNames : const <String>[];

  int cancelledPendingFor(String expiryKey) =>
      lastRemovedKey == expiryKey ? lastCancelledPendingCount : 0;

  PremiumDowngradeState copyWith({
    bool? wasPremium,
    int? lastPremiumExpiresAtMs,
    bool clearLastPremiumExpiresAtMs = false,
    String? dismissedKey,
    bool clearDismissedKey = false,
    String? remindedKey,
    bool clearRemindedKey = false,
    String? lastRemovedKey,
    bool clearLastRemovedKey = false,
    List<String>? lastRemovedNames,
    int? lastCancelledPendingCount,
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
      remindedKey: clearRemindedKey
          ? null
          : (remindedKey ?? this.remindedKey),
      lastRemovedKey: clearLastRemovedKey
          ? null
          : (lastRemovedKey ?? this.lastRemovedKey),
      lastRemovedNames: lastRemovedNames ?? this.lastRemovedNames,
      lastCancelledPendingCount:
          lastCancelledPendingCount ?? this.lastCancelledPendingCount,
    );
  }

  String encode() => jsonEncode(<String, Object?>{
        'v': 1,
        'uid': uid,
        'shop': businessId,
        'wasPremium': wasPremium,
        'lastExpMs': lastPremiumExpiresAtMs,
        'dismissedKey': dismissedKey,
        'remindedKey': remindedKey,
        'lastRemovedKey': lastRemovedKey,
        'lastRemovedNames': lastRemovedNames,
        'lastCancelledPendingCount': lastCancelledPendingCount,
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
      final rawReminded = decoded['remindedKey'];
      final String? remindedKey =
          rawReminded is String && rawReminded.isNotEmpty
              ? rawReminded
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
      final rawCancelled = decoded['lastCancelledPendingCount'];
      final int cancelledCount =
          rawCancelled is int && rawCancelled > 0 ? rawCancelled : 0;
      return PremiumDowngradeState(
        uid: expectedUid,
        businessId: expectedBusinessId,
        wasPremium: wasPremium,
        lastPremiumExpiresAtMs: lastExpMs,
        dismissedKey: dismissedKey,
        remindedKey: remindedKey,
        lastRemovedKey: lastRemovedKey,
        lastRemovedNames: List<String>.unmodifiable(names),
        lastCancelledPendingCount: cancelledCount,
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
  static const Duration _serverClockCacheTtl = Duration(hours: 6);
  static Future<void> _pendingIo = Future<void>.value();

  // Session-scoped server clock anchor: at most ONE forced Auth ID-token
  // refresh per 6 hours (0 Firestore reads), advanced via monotonic Stopwatch
  // so rolling the phone clock backward or forward cannot bypass expiry.
  static DateTime? _cachedServerNowUtc;
  static String? _cachedServerClockUid;
  static final Stopwatch _sinceServerClock = Stopwatch();
  static Future<DateTime?>? _inFlightClockFetch;
  static String? _inFlightClockUid;

  @visibleForTesting
  static void clearServerClockCacheForTest() {
    _cachedServerNowUtc = null;
    _cachedServerClockUid = null;
    _sinceServerClock
      ..stop()
      ..reset();
    _inFlightClockFetch = null;
    _inFlightClockUid = null;
  }

  static Future<T> _enqueue<T>(Future<T> Function() work) {
    final next = _pendingIo.then((_) => work());
    _pendingIo = next.then<void>(
      (_) {},
      onError: (Object e) {
        debugPrint('[PremiumDowngradeService] io queue error: ${e.runtimeType}');
      },
    );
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

  /// O54 (owner rule): When stepping down to Free (`maxAllowed`), accepted
  /// employees always have priority over pending invitations:
  /// - 1 accepted + 1 pending (max 1) -> pending is cancelled; accepted stays.
  /// - 2 accepted + 0 pending (max 1) -> 1st accepted stays; 2nd is removed.
  /// - 0 accepted + 2 pending (max 1) -> oldest pending stays; 2nd is cancelled.
  static ExcessEmployeeSelection pickExcessConnections(
    List<Map<String, dynamic>> employees, {
    required int maxAllowed,
  }) {
    final safeLimit = maxAllowed < 0 ? 0 : maxAllowed;
    final acceptedSelection = pickExcessAcceptedEmployees(
      employees,
      maxAllowed: safeLimit,
    );
    final pending = <Map<String, dynamic>>[
      for (final emp in employees)
        if ((emp['status'] == 'pending' || emp['isPending'] == true) &&
            emp['status'] != 'accepted' &&
            emp['connectionId'] is String &&
            (emp['connectionId'] as String).trim().isNotEmpty)
          emp,
    ];
    pending.sort((a, b) {
      final qA = _asSortInt(a['requestedAtMs']);
      final qB = _asSortInt(b['requestedAtMs']);
      if (qA != qB) return qA.compareTo(qB);
      final idA = (a['connectionId'] as String).trim();
      final idB = (b['connectionId'] as String).trim();
      return idA.compareTo(idB);
    });
    final remainingPendingSlots = safeLimit > acceptedSelection.kept.length
        ? safeLimit - acceptedSelection.kept.length
        : 0;
    return ExcessEmployeeSelection(
      kept: acceptedSelection.kept,
      excess: acceptedSelection.excess,
      keptPending: List<Map<String, dynamic>>.unmodifiable(
        pending.take(remainingPendingSlots),
      ),
      excessPending: List<Map<String, dynamic>>.unmodifiable(
        pending.skip(remainingPendingSlots),
      ),
    );
  }

  /// True when an active timed Premium plan has <= 24 hours left (`0 < left <= 24h`)
  /// so the owner receives the last-day reminder dialog once for this expiry.
  static bool isWithinLastDayReminderWindow(
    ConfirmedRetentionPlan confirmedPlan, {
    DateTime? now,
  }) {
    if (!confirmedPlan.isPremium) return false;
    final expMs = confirmedPlan.premiumExpiresAtMs;
    if (expMs == null || expMs <= 0) return false;
    final nowMs = (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch;
    final remainingMs = expMs - nowMs;
    return remainingMs > 0 && remainingMs <= Duration.millisecondsPerDay;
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

  /// Returns the current server-anchored UTC time if already cached for [uid]
  /// in this session (0 network calls, monotonic Stopwatch); null otherwise.
  static DateTime? cachedServerNowUtc({String? uid}) {
    final activeUid = uid ?? FirebaseAuth.instance.currentUser?.uid ?? '';
    if (activeUid.isEmpty ||
        _cachedServerNowUtc == null ||
        _cachedServerClockUid != activeUid ||
        !_sinceServerClock.isRunning ||
        _sinceServerClock.elapsed >= _serverClockCacheTtl) {
      return null;
    }
    return _cachedServerNowUtc!.add(_sinceServerClock.elapsed);
  }

  /// Fetches the server UTC clock at most ONCE per session (6h TTL, single-flight,
  /// 0 Firestore reads) and advances it with a monotonic [Stopwatch].
  static Future<DateTime?> getServerNowUtc({
    String? uid,
    Future<DateTime?> Function()? fetcher,
    bool forceRefresh = false,
  }) async {
    final activeUid = uid ??
        (fetcher == null ? (FirebaseAuth.instance.currentUser?.uid ?? '') : '');
    if (fetcher == null && activeUid.isEmpty) return null;

    if (!forceRefresh &&
        activeUid.isNotEmpty &&
        _cachedServerNowUtc != null &&
        _cachedServerClockUid == activeUid &&
        _sinceServerClock.isRunning &&
        _sinceServerClock.elapsed < _serverClockCacheTtl) {
      return _cachedServerNowUtc!.add(_sinceServerClock.elapsed);
    }

    if (activeUid.isNotEmpty &&
        _inFlightClockFetch != null &&
        _inFlightClockUid == activeUid) {
      return _inFlightClockFetch!;
    }

    final future = verifyServerNowUtc(fetcher: fetcher);
    if (activeUid.isNotEmpty) {
      _inFlightClockFetch = future;
      _inFlightClockUid = activeUid;
    }
    try {
      final serverNow = await future;
      if (serverNow != null && activeUid.isNotEmpty) {
        final stillSignedIn =
            fetcher != null ||
            FirebaseAuth.instance.currentUser?.uid == activeUid;
        if (stillSignedIn) {
          _cachedServerNowUtc = serverNow.toUtc();
          _cachedServerClockUid = activeUid;
          _sinceServerClock
            ..reset()
            ..start();
        }
      }
      return serverNow;
    } finally {
      if (identical(_inFlightClockFetch, future)) {
        _inFlightClockFetch = null;
        _inFlightClockUid = null;
      }
    }
  }

  /// Three-state server-clock verification for [confirmedPlan]:
  /// - Explicit Free (`!confirmedPlan.isPremium`): immediately [expiredOrFree].
  /// - Explicit lifetime Premium (`premiumExpiresAtMs == null`): [activePremium].
  /// - Timed Premium (`premiumExpiresAtMs != null`): ALWAYS evaluates against
  ///   the session-cached server-anchored clock ([getServerNowUtc] — 1 Auth
  ///   refresh per 6h, 0 Firestore reads, monotonic Stopwatch) so rolling the
  ///   phone clock backward or forward cannot bypass expiry.
  /// - Offline / clock check failure: [unverified] (fail-closed: neither
  ///   downgrades nor overwrites persisted state).
  static Future<PremiumExpiryVerification> verifyPlanStatus(
    ConfirmedRetentionPlan confirmedPlan, {
    String? uid,
    DateTime? localNow,
    Future<DateTime?> Function()? serverClockFetcher,
  }) async {
    if (!confirmedPlan.isPremium) {
      return PremiumExpiryVerification.expiredOrFree;
    }
    final expMs = confirmedPlan.premiumExpiresAtMs;
    if (expMs == null) {
      return PremiumExpiryVerification.activePremium;
    }
    final serverNow = await getServerNowUtc(
      uid: uid,
      fetcher: serverClockFetcher,
    );
    if (serverNow == null) {
      return PremiumExpiryVerification.unverified;
    }
    return serverNow.millisecondsSinceEpoch >= expMs
        ? PremiumExpiryVerification.expiredOrFree
        : PremiumExpiryVerification.activePremium;
  }

  static Future<bool> isServerVerifiedExpiredOrFree(
    ConfirmedRetentionPlan confirmedPlan, {
    String? uid,
    DateTime? localNow,
    Future<DateTime?> Function()? serverClockFetcher,
  }) async {
    final status = await verifyPlanStatus(
      confirmedPlan,
      uid: uid,
      localNow: localNow,
      serverClockFetcher: serverClockFetcher,
    );
    return status == PremiumExpiryVerification.expiredOrFree;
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
  /// Clears prior dismissal / removed-employee state; preserves `remindedKey`
  /// while the same expiry timestamp is still active so the last-day reminder
  /// shows only once, and clears `remindedKey` when the plan is renewed/extended.
  static Future<PremiumDowngradeState> recordActivePremium(
    String uid,
    String businessId, {
    int? expiresAtMs,
  }) =>
      _enqueue(() async {
        if (uid.isEmpty || businessId.isEmpty) {
          return PremiumDowngradeState.empty(uid, businessId);
        }
        try {
          final prefs = await SharedPreferences.getInstance();
          final current = PremiumDowngradeState.decode(
                prefs.getString(_prefsKey(uid, businessId)),
                expectedUid: uid,
                expectedBusinessId: businessId,
              ) ??
              PremiumDowngradeState.empty(uid, businessId);
          final expiryChanged = expiresAtMs != current.lastPremiumExpiresAtMs;
          final next = current.copyWith(
            wasPremium: true,
            lastPremiumExpiresAtMs: expiresAtMs,
            clearLastPremiumExpiresAtMs: expiresAtMs == null,
            clearDismissedKey: true,
            clearRemindedKey: expiryChanged || expiresAtMs == null,
            clearLastRemovedKey: true,
            lastRemovedNames: const <String>[],
            lastCancelledPendingCount: 0,
          );
          await _saveState(next);
          return next;
        } catch (e) {
          debugPrint(
            '[PremiumDowngradeService] recordActivePremium failed: ${e.runtimeType}',
          );
          return PremiumDowngradeState.empty(uid, businessId);
        }
      });

  /// Persists that the last-day reminder dialog was shown for [expiryKey].
  static Future<PremiumDowngradeState> recordExpiryReminded(
    String uid,
    String businessId, {
    required String expiryKey,
  }) =>
      _enqueue(() async {
        if (uid.isEmpty || businessId.isEmpty) {
          return PremiumDowngradeState.empty(uid, businessId);
        }
        try {
          final prefs = await SharedPreferences.getInstance();
          final current = PremiumDowngradeState.decode(
                prefs.getString(_prefsKey(uid, businessId)),
                expectedUid: uid,
                expectedBusinessId: businessId,
              ) ??
              PremiumDowngradeState.empty(uid, businessId);
          final next = current.copyWith(
            wasPremium: true,
            remindedKey: expiryKey,
          );
          await _saveState(next);
          return next;
        } catch (e) {
          debugPrint(
            '[PremiumDowngradeService] recordExpiryReminded failed: ${e.runtimeType}',
          );
          return PremiumDowngradeState.empty(uid, businessId);
        }
      });

  /// Persists the name(s) of employee(s) auto-removed and pending invites
  /// auto-cancelled for [expiryKey].
  static Future<PremiumDowngradeState> recordRemovedEmployees(
    String uid,
    String businessId, {
    required String expiryKey,
    required List<String> names,
    int cancelledPendingCount = 0,
  }) =>
      _enqueue(() async {
        if (uid.isEmpty || businessId.isEmpty) {
          return PremiumDowngradeState.empty(uid, businessId);
        }
        try {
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
          final totalCancelled =
              current.cancelledPendingFor(expiryKey) +
              (cancelledPendingCount > 0 ? cancelledPendingCount : 0);
          final next = current.copyWith(
            wasPremium: true,
            lastRemovedKey: expiryKey,
            lastRemovedNames: List<String>.unmodifiable(merged),
            lastCancelledPendingCount: totalCancelled,
          );
          await _saveState(next);
          return next;
        } catch (e) {
          debugPrint(
            '[PremiumDowngradeService] recordRemovedEmployees failed: ${e.runtimeType}',
          );
          return PremiumDowngradeState.empty(uid, businessId);
        }
      });

  /// Persists dismissal of the "Back on Free plan" card for [expiryKey].
  static Future<PremiumDowngradeState> dismissNotice(
    String uid,
    String businessId, {
    required String expiryKey,
  }) =>
      _enqueue(() async {
        if (uid.isEmpty || businessId.isEmpty) {
          return PremiumDowngradeState.empty(uid, businessId);
        }
        try {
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
        } catch (e) {
          debugPrint(
            '[PremiumDowngradeService] dismissNotice failed: ${e.runtimeType}',
          );
          return PremiumDowngradeState.empty(uid, businessId);
        }
      });
}
