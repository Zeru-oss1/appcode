import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import '../models/entitlements.dart';
import 'bank_filter_service.dart';
import 'plan_hint.dart';

/// O163: Result of toggling a bank ON/OFF on `businesses/{businessId}`.
enum BankToggleStatus {
  ok,
  notAllowedByPlan,
  networkOrTimeout,
  busy,
  invalid,
}

/// O143 + O54: Server-confirmed retention and plan expiry snapshot handed to
/// native cleanup, employee confirmed history, and O54 downgrade checks.
/// All plan day counts are derived from [Entitlements] (Rule 13 — never hardcoded).
@immutable
class ConfirmedRetentionPlan {
  final int days;
  final int freeDays;
  final int longestDays;
  final bool isPremium;
  final int? premiumExpiresAtMs;

  const ConfirmedRetentionPlan({
    required this.days,
    required this.freeDays,
    required this.longestDays,
    required this.isPremium,
    this.premiumExpiresAtMs,
  });

  /// Evaluates effective entitlements strictly against a SERVER-VERIFIED UTC
  /// timestamp (0-hour grace period). Never uses the phone's wall clock.
  Entitlements effectiveEntitlementsAt(DateTime serverNowUtc) {
    if (!isPremium) return Entitlements.free;
    final expMs = premiumExpiresAtMs;
    if (expMs == null) return Entitlements.premium();
    if (serverNowUtc.toUtc().millisecondsSinceEpoch >= expMs) {
      return Entitlements.free;
    }
    return Entitlements.premium(
      expiresAt: DateTime.fromMillisecondsSinceEpoch(expMs, isUtc: true),
    );
  }

  int effectiveRetentionDaysAt(DateTime serverNowUtc) =>
      effectiveEntitlementsAt(serverNowUtc).retentionDays;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ConfirmedRetentionPlan &&
          days == other.days &&
          freeDays == other.freeDays &&
          longestDays == other.longestDays &&
          isPremium == other.isPremium &&
          premiumExpiresAtMs == other.premiumExpiresAtMs;

  @override
  int get hashCode =>
      Object.hash(days, freeDays, longestDays, isPremium, premiumExpiresAtMs);
}

/// O143: Parse a complete, unambiguous server snapshot into a
/// [ConfirmedRetentionPlan] without trusting the local device clock.
///
/// - Ordinary Free shop (no `subscriptionTier` and no `premiumExpiresAt`, or
///   `subscriptionTier == 'free'`): returns Free plan metadata.
/// - Premium shop (`subscriptionTier == 'premium'` AND `premiumExpiresAt` key
///   present, either `null` for lifetime or a valid `Timestamp`/`DateTime` —
///   even if past on the local clock): returns Premium plan metadata with
///   `premiumExpiresAtMs` so Kotlin, employee history, and O54 can evaluate
///   step-down strictly against a SERVER-VERIFIED clock.
/// - Anything missing/malformed (O133 fail-safe: e.g. `premium` without
///   `premiumExpiresAt` key, unknown tier, non-string tier, expiry without
///   tier): returns `null` so nothing is pruned on doubt.
@visibleForTesting
ConfirmedRetentionPlan? confirmedRetentionPlanFromSnapshot(
  Map<String, dynamic>? data,
) {
  if (data == null) return null;
  try {
    final freeDays = Entitlements.free.retentionDays;
    final premiumDays = Entitlements.premium().retentionDays;
    final hasExpiry = data.containsKey('premiumExpiresAt');
    final rawExpiry = data['premiumExpiresAt'];

    if (!data.containsKey('subscriptionTier')) {
      return rawExpiry == null
          ? ConfirmedRetentionPlan(
              days: freeDays,
              freeDays: freeDays,
              longestDays: premiumDays,
              isPremium: false,
            )
          : null;
    }

    final rawTier = data['subscriptionTier'];
    if (rawTier is! String) return null;

    switch (rawTier.trim().toLowerCase()) {
      case 'free':
        return ConfirmedRetentionPlan(
          days: freeDays,
          freeDays: freeDays,
          longestDays: premiumDays,
          isPremium: false,
        );
      case 'premium':
        if (!hasExpiry) return null;
        if (rawExpiry == null) {
          return ConfirmedRetentionPlan(
            days: premiumDays,
            freeDays: freeDays,
            longestDays: premiumDays,
            isPremium: true,
            premiumExpiresAtMs: null,
          );
        }
        final DateTime expiry;
        if (rawExpiry is Timestamp) {
          expiry = rawExpiry.toDate();
        } else if (rawExpiry is DateTime) {
          expiry = rawExpiry;
        } else {
          return null;
        }
        final expiryMs = expiry.toUtc().millisecondsSinceEpoch;
        if (expiryMs <= 0) return null;
        return ConfirmedRetentionPlan(
          days: premiumDays,
          freeDays: freeDays,
          longestDays: premiumDays,
          isPremium: true,
          premiumExpiresAtMs: expiryMs,
        );
      default:
        return null;
    }
  } catch (e) {
    debugPrint(
      '[EntitlementsService] retention plan snapshot invalid: ${e.runtimeType}',
    );
    return null;
  }
}

/// Return retention days only when a server snapshot states a complete, unambiguous plan.
///
/// Free: clients can never write `subscriptionTier` (firestore.rules), so an ordinary Free
/// shop has no tier field at all. No tier and no expiry is therefore a clear Free plan.
/// Premium: needs the tier AND a present `premiumExpiresAt` (null = no end, or a future time),
/// exactly like the server rule.
/// Anything else (malformed field, tier without expiry, expiry without tier, or a premium
/// expiry judged expired by the local clock) returns null so the last confirmed native value
/// stays; replacing it with Free could delete the extra history.
@visibleForTesting
int? confirmedRetentionDaysFromSnapshot(
  Map<String, dynamic>? data, {
  DateTime? now,
}) {
  if (data == null) return null;
  try {
    final hasExpiry = data.containsKey('premiumExpiresAt');
    final rawExpiry = data['premiumExpiresAt'];

    if (!data.containsKey('subscriptionTier')) {
      return rawExpiry == null ? Entitlements.free.retentionDays : null;
    }

    final rawTier = data['subscriptionTier'];
    if (rawTier is! String) return null;

    switch (rawTier.trim().toLowerCase()) {
      case 'free':
        return Entitlements.free.retentionDays;
      case 'premium':
        if (!hasExpiry) return null;
        if (rawExpiry == null) return Entitlements.premium().retentionDays;
        final DateTime expiry;
        if (rawExpiry is Timestamp) {
          expiry = rawExpiry.toDate();
        } else if (rawExpiry is DateTime) {
          expiry = rawExpiry;
        } else {
          return null;
        }
        if (!expiry.isAfter(now ?? DateTime.now())) return null;
        return Entitlements.premium().retentionDays;
      default:
        return null;
    }
  } catch (e) {
    debugPrint('[EntitlementsService] retention snapshot invalid: ${e.runtimeType}');
    return null;
  }
}

/// Singleton service providing real-time business [Entitlements] (`PREMIUM_SPEC.md` §2.3, §4.1).
///
/// Lifecycle contract (`RUNTIME_DATA_POLICY.md` §10.1):
/// - Listens to a single document: `businesses/{confirmedBusinessId}`.
/// - [init(businessId)] is idempotent for the same businessId; switching businesses
///   cancels the previous listener, increments [_generation], and resets to
///   [Entitlements.free] before starting the new subscription.
/// - [stop()] must be called on logout / role switch / account switch. Cancels the
///   active Firestore subscription, increments [_generation] so stale callbacks are
///   dropped, and emits [Entitlements.free].
/// - Mandatory `onError` handler and `try/catch` inside snapshot listener (Rule 8 / C1):
///   logs sanitized `runtimeType` only (never raw payload or sensitive IDs, RDP-21)
///   and fails closed to [Entitlements.free] (Rule 2 / RDP-47).
/// Server rules remain the authorization boundary; UI countdown is display only.
class EntitlementsService with WidgetsBindingObserver {
  static final EntitlementsService _instance = EntitlementsService._internal();

  factory EntitlementsService() => _instance;

  EntitlementsService._internal()
    : _now = DateTime.now,
      _sourceForTest = null,
      _persistHints = true;

  /// Isolated service for regression tests; no Firebase or new dependency needed.
  @visibleForTesting
  EntitlementsService.forTesting({
    required Stream<Map<String, dynamic>?> Function(String) source,
    required DateTime Function() now,
  }) : _now = now,
       _sourceForTest = source,
       _persistHints = false;

  final DateTime Function() _now;
  final Stream<Map<String, dynamic>?> Function(String)? _sourceForTest;
  // O134: tests keep the hint in memory only.
  final bool _persistHints;
  final StreamController<Entitlements> _controller =
      StreamController<Entitlements>.broadcast();

  StreamSubscription<Map<String, dynamic>?>? _subscription;
  Entitlements _current = Entitlements.free;
  String? _currentBusinessId;
  int _generation = 0;
  Timer? _expiryTimer;
  Stopwatch? _expiryWatch;
  Duration? _validFor;
  bool _observingLifecycle = false;
  bool _snapshotReady = false;
  int? _serverRetentionDays;
  ConfirmedRetentionPlan? _confirmedPlan;

  /// O143 + O54: Latest server-confirmed plan snapshot for [businessId], or
  /// null when the snapshot is missing, unconfirmed, or malformed (fail-closed).
  ConfirmedRetentionPlan? confirmedPlanFor(String businessId) {
    final trimmed = businessId.trim();
    if (trimmed.isEmpty || !isConfirmedFor(trimmed)) return null;
    return _confirmedPlan;
  }

  /// O143: Server-confirmed retention plan for employee confirmed history.
  /// Evaluated strictly against the employee history's server clock.
  ConfirmedRetentionPlan? employeeConfirmedRetentionPlan(
    String uid,
    String shop,
  ) {
    final plan = _confirmedPlan;
    if (plan == null ||
        _rememberForOwner ||
        _rememberUid != uid ||
        !isConfirmedFor(shop)) {
      return null;
    }
    return plan;
  }

  /// Retention must not inherit a synthetic Free or display-only plan hint.
  /// Scope/authorization is independently checked by AppSession.
  Entitlements? employeeHistoryRetentionPlan(String uid, String shop) {
    final days = _serverRetentionDays;
    if (days == null || _rememberForOwner || _rememberUid != uid ||
        !isConfirmedFor(shop)) return null;
    final premium = Entitlements.premium();
    if (days == premium.retentionDays) return premium;
    return days == Entitlements.free.retentionDays ? Entitlements.free : null;
  }
  Completer<bool>? _readiness;

  // O134: a listener that ended with an error never answers again. It is
  // attached again only when a caller WAITS for the plan ([ensureReady]:
  // a send, a pull, a bounded retry) and not sooner than [reattachGap] after
  // the failure — never from a plain init(), so a refused read cannot loop.
  bool _listenerFailed = false;
  bool _terminalPlanFailure = false;

  bool hasTerminalPlanFailureFor(String businessId) =>
      _terminalPlanFailure && _currentBusinessId == businessId.trim();
  final Stopwatch _failedWatch = Stopwatch();
  @visibleForTesting
  Duration reattachGap = const Duration(seconds: 3);

  // ─── O134: last server-confirmed plan (display only) ───────────────────
  // Survives stop() on purpose: a bind that failed for the network is when
  // the bank row needs it. Cleared only by [forgetHint].
  PlanHint? _hint;
  PlanHint? _ownerHint;
  Timer? _ownerHintExpiry;
  bool _rememberForOwner = false;

  // Owner hints never accept an unknown shop. A local hint cannot make
  // currentForBusiness() or ensureReady() return a server-confirmed plan.
  EmployeePlanView ownerPlanView({required String uid, required String businessId}) {
    final shop = businessId.trim();
    if (uid.isEmpty || shop.isEmpty) return EmployeePlanView.checking;
    if (_rememberForOwner && _rememberUid == uid && isConfirmedFor(shop)) {
      return EmployeePlanView(PlanDisplayState.confirmed, current);
    }
    final hint = _ownerHint;
    if (hint == null || hint.uid != uid || hint.businessId != shop) {
      return EmployeePlanView.checking;
    }
    return EmployeePlanView(PlanDisplayState.remembered, hint.toEntitlements(_now()));
  }

  /// Resolves the owner's bank/plan display state with zero extra disk or
  /// network reads:
  /// 1. Live server-confirmed `businesses/{businessId}` snapshot (`confirmed`),
  /// 2. Last server-confirmed [PlanHint] for `(uid, businessId)` (`remembered`,
  ///    preserving cached `disabledBanks` & `premium` on cold start / offline),
  /// 3. Injected test service state or `checking` on first-ever open.
  EmployeePlanView resolveOwnerPlanView({
    required String uid,
    required String businessId,
    bool fallbackIsPremium = false,
    bool isInjectedTestService = false,
  }) {
    final shop = businessId.trim();
    if (shop.isNotEmpty && isConfirmedFor(shop)) {
      return EmployeePlanView(
        PlanDisplayState.confirmed,
        currentForBusiness(shop),
      );
    }
    if (uid.isNotEmpty && shop.isNotEmpty) {
      final hinted = ownerPlanView(uid: uid, businessId: shop);
      if (hinted.state != PlanDisplayState.checking) {
        return hinted;
      }
    }
    if (isInjectedTestService) {
      final base = shop.isNotEmpty ? currentForBusiness(shop) : current;
      return EmployeePlanView(PlanDisplayState.remembered, base);
    }
    if (fallbackIsPremium && !current.isPremium) {
      return EmployeePlanView(
        PlanDisplayState.checking,
        Entitlements.premium(disabledBanks: current.disabledBanks),
      );
    }
    return EmployeePlanView(PlanDisplayState.checking, current);
  }

  void _scheduleOwnerHintExpiry() {
    _ownerHintExpiry?.cancel();
    final hint = _ownerHint;
    final ms = hint?.expiresAtMs;
    if (!_rememberForOwner || hint == null || ms == null ||
        hint.uid != _rememberUid || hint.businessId != _currentBusinessId) return;
    final remaining = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true)
        .difference(_now());
    if (remaining > Duration.zero) {
      _ownerHintExpiry = Timer(remaining, () => _emit(current));
    }
  }
  // The account whose server answers are remembered (null = none).
  String? _rememberUid;

  /// True only after a SERVER snapshot of [businessId] (the bound shop).
  bool isConfirmedFor(String businessId) {
    final trimmed = businessId.trim();
    return trimmed.isNotEmpty &&
        _snapshotReady &&
        trimmed == _currentBusinessId;
  }

  /// Last server-confirmed shop ID remembered for [uid] (local display/cache only).
  String? rememberedEmployeeBusinessId(String uid) {
    final hint = _hint;
    if (uid.isEmpty || hint == null || hint.uid != uid) return null;
    return hint.businessId;
  }

  /// Called once from AppSession.load() with the stored value (no extra I/O).
  void restoreHint(String? raw, {String? ownerRaw}) {
    _hint = PlanHint.decode(raw);
    _ownerHint = PlanHint.decode(ownerRaw);
  }

  /// Leave / removed / sign-out / delete account: the hint goes with it.
  void forgetHint() {
    _hint = null;
    _ownerHint = null;
    _ownerHintExpiry?.cancel();
    _rememberUid = null;
    if (identical(this, _instance)) {
      BankFilterService().reset();
    }
    if (_persistHints) unawaited(PlanHintStore.clear());
  }

  void forgetEmployeeHint() {
    final hadHint = _hint != null;
    _hint = null;
    if (hadHint) _emit(_current);
    if (_persistHints && hadHint) unawaited(PlanHintStore.clearEmployee());
  }

  void _clearOwnerHint() {
    _ownerHint = null;
    _ownerHintExpiry?.cancel();
    if (_persistHints) unawaited(PlanHintStore.clearOwner());
  }

  /// O134: what the employee's bank row shows. The server's answer for the
  /// bound shop wins; before it, this employee's last confirmed plan (even
  /// while the bind is still running, [boundBusinessId] empty); otherwise
  /// "checking". Never used to decide a request — prepareEntitlements() is.
  EmployeePlanView employeePlanView({
    required String uid,
    required String boundBusinessId,
  }) {
    try {
      final bound = boundBusinessId.trim();
      if (!_rememberForOwner && uid.isNotEmpty && _rememberUid == uid &&
          isConfirmedFor(bound)) {
        return EmployeePlanView(PlanDisplayState.confirmed, current);
      }
      final hint = _hint;
      if (hint != null &&
          uid.isNotEmpty &&
          hint.uid == uid &&
          (bound.isEmpty || bound == hint.businessId)) {
        return EmployeePlanView(
          PlanDisplayState.remembered,
          hint.toEntitlements(_now()),
        );
      }
    } catch (e) {
      debugPrint('[EntitlementsService] plan view failed: ${e.runtimeType}');
    }
    return EmployeePlanView.checking;
  }

  // Saved only when the confirmed plan differs from the kept one.
  void _rememberConfirmed(String businessId) {
    final uid = _rememberUid;
    if (uid == null || uid.isEmpty) return;
    final next = PlanHint.of(uid: uid, businessId: businessId, plan: _current);
    final previous = _rememberForOwner ? _ownerHint : _hint;
    if (previous != null && previous.sameAs(next)) return;
    if (_rememberForOwner) {
      _ownerHint = next;
      _scheduleOwnerHintExpiry();
    } else {
      _hint = next;
    }
    if (_persistHints) {
      unawaited(PlanHintStore.save(next, forOwner: _rememberForOwner));
    }
  }

  // ─── Retention R1: history length for the native cleanup ───────────────
  // The owner's phone deletes old payments in Kotlin, which does not know the
  // plan. The length is handed over ONLY from a server snapshot (owner D-R1) —
  // never from the synthetic Free of init() / stop() / _failClosed() — so an
  // offline phone keeps the last confirmed value. Kotlin accepts it only for
  // this phone's own owner scope; an employee's phone is refused there.
  static const MethodChannel _nativeChannel = MethodChannel(
    'com.example.paybirr/notification_listener',
  );

  // Deduplicates platform-channel + EncryptedSharedPreferences writes when an
  // unrelated field on `businesses/{bid}` updates. Cleared in [stop].
  String? _lastSentRetentionSignature;
  String? _lastSentAllowedSignature;
  String? _lastSentDisabledSignature;

  void _sendRetentionPlan(String businessId, ConfirmedRetentionPlan plan) {
    if (!_persistHints) return; // tests: no platform channel
    final sig =
        '$businessId|${plan.days}|${plan.freeDays}|${plan.longestDays}|${plan.isPremium}|${plan.premiumExpiresAtMs}';
    if (_lastSentRetentionSignature == sig) return;
    _lastSentRetentionSignature = sig;
    try {
      unawaited(
        _nativeChannel
            .invokeMethod<bool>('setRetentionDays', <String, dynamic>{
              'businessId': businessId,
              'days': plan.days,
              'freeDays': plan.freeDays,
              'longestDays': plan.longestDays,
              'isPremium': plan.isPremium,
              'premiumExpiresAtMs': plan.premiumExpiresAtMs,
            })
            .then<void>((ok) {
              if (ok != true && _lastSentRetentionSignature == sig) {
                _lastSentRetentionSignature = null;
              }
            })
            .catchError((Object e) {
              if (_lastSentRetentionSignature == sig) {
                _lastSentRetentionSignature = null;
              }
              debugPrint(
                '[EntitlementsService] retention days not sent: ${e.runtimeType}',
              );
            }),
      );
    } catch (e) {
      if (_lastSentRetentionSignature == sig) {
        _lastSentRetentionSignature = null;
      }
      debugPrint(
        '[EntitlementsService] retention days failed: ${e.runtimeType}',
      );
    }
  }

  // Task 9 (PREMIUM_SPEC §4.6): hand server-confirmed allowedBanks to Kotlin so
  // remote bank regexes outside this shop's plan are never compiled/activated.
  void _sendAllowedBanks(String businessId, List<String> allowedBanks) {
    if (!_persistHints) return; // tests: no platform channel
    final sig = '$businessId|${allowedBanks.join(',')}';
    if (_lastSentAllowedSignature == sig) return;
    _lastSentAllowedSignature = sig;
    try {
      unawaited(
        _nativeChannel
            .invokeMethod<bool>('setAllowedBanks', <String, dynamic>{
              'businessId': businessId,
              'banks': allowedBanks,
            })
            .then<void>((ok) {
              if (ok != true && _lastSentAllowedSignature == sig) {
                _lastSentAllowedSignature = null;
              }
            })
            .catchError((Object e) {
              if (_lastSentAllowedSignature == sig) {
                _lastSentAllowedSignature = null;
              }
              debugPrint(
                '[EntitlementsService] allowedBanks not sent: ${e.runtimeType}',
              );
            }),
      );
    } catch (e) {
      if (_lastSentAllowedSignature == sig) {
        _lastSentAllowedSignature = null;
      }
      debugPrint(
        '[EntitlementsService] allowedBanks failed: ${e.runtimeType}',
      );
    }
  }

  // O163: hand server-confirmed disabledBanks to Kotlin so owner-disabled banks
  // are skipped at native capture time (never from synthetic/offline Free state).
  void _sendDisabledBanks(String businessId, List<String> disabledBanks) {
    if (!_persistHints) return; // tests: no platform channel
    final sig = '$businessId|${disabledBanks.join(',')}';
    if (_lastSentDisabledSignature == sig) return;
    _lastSentDisabledSignature = sig;
    try {
      unawaited(
        _nativeChannel
            .invokeMethod<bool>('setDisabledBanks', <String, dynamic>{
              'businessId': businessId,
              'banks': disabledBanks,
            })
            .then<void>((ok) {
              if (ok != true && _lastSentDisabledSignature == sig) {
                _lastSentDisabledSignature = null;
              }
            })
            .catchError((Object e) {
              if (_lastSentDisabledSignature == sig) {
                _lastSentDisabledSignature = null;
              }
              debugPrint(
                '[EntitlementsService] disabledBanks not sent: ${e.runtimeType}',
              );
            }),
      );
    } catch (e) {
      if (_lastSentDisabledSignature == sig) {
        _lastSentDisabledSignature = null;
      }
      debugPrint(
        '[EntitlementsService] disabledBanks failed: ${e.runtimeType}',
      );
    }
  }

  // ─── O163: owner bank ON/OFF toggle ────────────────────────────────────
  final Set<String> _togglingBanks = <String>{};

  /// Exposes normalized bank IDs currently being toggled so Home and Settings
  /// show loading and block double-taps simultaneously.
  final ValueNotifier<Set<String>> togglingBanksNotifier =
      ValueNotifier<Set<String>>(const <String>{});

  bool isBankToggling(String bankId) {
    final normalized = Entitlements.normalizeBankId(bankId);
    if (normalized.isEmpty) return false;
    return _togglingBanks.contains(normalized);
  }

  /// Persists owner's bank ON/OFF choice on `businesses/{businessId}` via a
  /// Firestore transaction. Never mutates [_current] optimistically — the
  /// existing `businesses/{businessId}` listener updates UI on server confirm.
  Future<BankToggleStatus> setBankEnabled({
    required String businessId,
    required String bankId,
    required bool enabled,
    FirebaseFirestore? firestore,
    Duration timeout = const Duration(seconds: 7),
    Future<void> Function(
      String businessId,
      String normalizedBank,
      bool enabled,
    )? writerForTest,
  }) async {
    final trimmedBusinessId = businessId.trim();
    final normalizedBank = Entitlements.normalizeBankId(bankId);
    if (trimmedBusinessId.isEmpty ||
        trimmedBusinessId.contains('/') ||
        normalizedBank.isEmpty ||
        !Entitlements.supportedBanks.contains(normalizedBank) ||
        timeout <= Duration.zero) {
      return BankToggleStatus.invalid;
    }

    if (!_togglingBanks.add(normalizedBank)) {
      return BankToggleStatus.busy;
    }
    togglingBanksNotifier.value = Set<String>.unmodifiable(_togglingBanks);

    try {
      if (writerForTest == null && !isConfirmedFor(trimmedBusinessId)) {
        final readyTimeout = timeout < const Duration(seconds: 4)
            ? timeout
            : const Duration(seconds: 4);
        final ready = await ensureReady(
          trimmedBusinessId,
          timeout: readyTimeout,
        );
        if (!ready || !isConfirmedFor(trimmedBusinessId)) {
          return BankToggleStatus.networkOrTimeout;
        }
      }

      final entitlements = currentForBusiness(trimmedBusinessId);
      if (!entitlements.isBankAllowed(normalizedBank)) {
        return BankToggleStatus.notAllowedByPlan;
      }

      if (writerForTest != null) {
        await writerForTest(trimmedBusinessId, normalizedBank, enabled)
            .timeout(timeout);
      } else {
        final db = firestore ?? FirebaseFirestore.instance;
        final docRef = db.collection('businesses').doc(trimmedBusinessId);
        bool disallowedOnServer = false;
        await db.runTransaction<void>((transaction) async {
          final snap = await transaction.get(docRef);
          if (!snap.exists) {
            throw StateError('business document missing');
          }
          final data = snap.data();
          final serverPlan = Entitlements.fromBusinessMap(data, now: _now());
          if (!serverPlan.isBankAllowed(normalizedBank)) {
            disallowedOnServer = true;
            return;
          }
          final currentDisabled = Entitlements.parseDisabledBanks(
            data?['disabledBanks'],
          ).toList();
          if (enabled) {
            currentDisabled.remove(normalizedBank);
          } else if (!currentDisabled.contains(normalizedBank)) {
            currentDisabled.add(normalizedBank);
          }
          transaction.update(docRef, <String, dynamic>{
            'disabledBanks': currentDisabled,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }).timeout(timeout);
        if (disallowedOnServer) {
          return BankToggleStatus.notAllowedByPlan;
        }
      }
      return BankToggleStatus.ok;
    } catch (e) {
      debugPrint(
        '[EntitlementsService] setBankEnabled failed: ${e.runtimeType}',
      );
      return BankToggleStatus.networkOrTimeout;
    } finally {
      if (_togglingBanks.remove(normalizedBank)) {
        togglingBanksNotifier.value = Set<String>.unmodifiable(_togglingBanks);
      }
    }
  }

  /// Wait for a real snapshot, never the synthetic Free emitted by init().
  /// Concurrent callers share the existing listener; timeout never grants a plan.
  Future<bool> ensureReady(
    String businessId, {
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final trimmed = businessId.trim();
    if (trimmed.isEmpty || timeout <= Duration.zero ||
        hasTerminalPlanFailureFor(trimmed)) return false;
    if (_listenerFailed &&
        trimmed == _currentBusinessId &&
        _failedWatch.elapsed >= reattachGap) {
      // Dead listener: one new attach (same shop, same remembered employee).
      final rememberUid = _rememberUid;
      final forOwner = _rememberForOwner;
      _detachSubscription();
      _listenerFailed = false;
      init(trimmed, rememberForUid: rememberUid, forOwner: forOwner);
    } else {
      init(trimmed);
    }
    final generation = _generation;
    if (_snapshotReady) return trimmed == _currentBusinessId;
    final pending = _readiness;
    if (pending == null) return false;
    try {
      final ready = await pending.future.timeout(
        timeout,
        onTimeout: () => false,
      );
      return ready &&
          _snapshotReady &&
          generation == _generation &&
          trimmed == _currentBusinessId;
    } catch (e) {
      debugPrint('[EntitlementsService] readiness failed: ${e.runtimeType}');
      return false;
    }
  }

  void _resolveReadiness(bool ready) {
    _snapshotReady = ready;
    if (!ready) {
      _serverRetentionDays = null;
      _confirmedPlan = null;
    }
    final pending = _readiness;
    if (pending != null && !pending.isCompleted) pending.complete(ready);
  }

  /// Re-check on reads as timers can be delayed while the app is suspended.
  Entitlements get current {
    _revalidate();
    return _current;
  }

  Stream<Entitlements> get stream => _controller.stream;

  /// Widgets must read the latest scoped value, not a queued stream payload.
  /// Session/auth validation remains the caller's responsibility.
  Entitlements currentForBusiness(String businessId) {
    final trimmed = businessId.trim();
    if (trimmed.isEmpty || trimmed != _currentBusinessId) {
      return Entitlements.free;
    }
    return current;
  }

  void _emit(Entitlements value) {
    _current = value;
    if (!_controller.isClosed) _controller.add(value);
  }

  void _cancelExpiry() {
    _expiryTimer?.cancel();
    _expiryTimer = null;
    _expiryWatch?.stop();
    _expiryWatch = null;
    _validFor = null;
  }

  void _failClosed() {
    _cancelExpiry();
    _emit(Entitlements.free);
  }

  void _expireToFree() {
    _cancelExpiry();
    _emit(Entitlements.freeWith(disabledBanks: _current.disabledBanks));
  }

  void _revalidate() {
    if (!_current.isPremium) return;
    final expiry = _current.premiumExpiresAt;
    // Explicit null is a no-expiry plan (PREMIUM_SPEC §2.2).
    if (expiry == null) return;
    try {
      final elapsed = _expiryWatch?.elapsed;
      final validFor = _validFor;
      if (!expiry.isAfter(_now()) ||
          (elapsed != null && validFor != null && elapsed >= validFor)) {
        _expireToFree();
      }
    } catch (e) {
      debugPrint('[EntitlementsService] expiry check failed: ${e.runtimeType}');
      _failClosed();
    }
  }

  void _publishMap(Map<String, dynamic>? data, {DateTime? referenceNow}) {
    _cancelExpiry();
    if (data == null) {
      _emit(Entitlements.free);
      return;
    }
    final disabled = Entitlements.parseDisabledBanks(data['disabledBanks']);
    // Missing expiry != explicit null. Do not guess a plan from partial data,
    // but still preserve owner-configured disabledBanks on Free shops.
    if (!data.containsKey('premiumExpiresAt')) {
      _emit(Entitlements.freeWith(disabledBanks: disabled));
      return;
    }
    final now = referenceNow ?? _now();
    final resolved = Entitlements.fromBusinessMap(data, now: now);
    final expiry = resolved.premiumExpiresAt;
    if (resolved.isPremium && expiry != null) {
      final remaining = expiry.difference(now);
      if (remaining <= Duration.zero) {
        _emit(Entitlements.freeWith(disabledBanks: resolved.disabledBanks));
        return;
      }
      _validFor = remaining;
      _expiryWatch = Stopwatch()..start();
      final capturedGeneration = _generation;
      // One expiry timer. Wall-clock rollback cannot extend this loaded grant.
      _expiryTimer = Timer(remaining, () {
        if (capturedGeneration != _generation) return;
        _expireToFree();
      });
    }
    _emit(resolved);
  }

  Future<void> _cancelSubscription(
    StreamSubscription<Map<String, dynamic>?> subscription,
  ) async {
    try {
      await subscription.cancel();
    } catch (e) {
      debugPrint('[EntitlementsService] cancel error: ${e.runtimeType}');
    }
  }

  void _detachSubscription() {
    final previous = _subscription;
    _subscription = null;
    if (previous != null) unawaited(_cancelSubscription(previous));
  }

  /// Idempotent for the same active business. No polling or extra document read.
  /// [rememberForUid] binds server answers to a verified account for display.
  void init(
    String businessId, {
    FirebaseFirestore? firestore,
    String? rememberForUid,
    bool forOwner = false,
  }) {
    final trimmed = businessId.trim();
    if (trimmed.isEmpty) {
      stop();
      return;
    }
    final sameShop = _currentBusinessId == trimmed;
    final sameAccount = rememberForUid == null ||
        (_rememberUid == rememberForUid && _rememberForOwner == forOwner);
    if (sameShop && sameAccount && (_subscription != null || _listenerFailed)) {
      _revalidate();
      return;
    }

    _resolveReadiness(false);
    _readiness = Completer<bool>();
    _generation++;
    final capturedGeneration = _generation;
    _detachSubscription();
    _listenerFailed = false;
    _terminalPlanFailure = false;
    _currentBusinessId = trimmed;
    _rememberUid = rememberForUid;
    _rememberForOwner = forOwner;
    _scheduleOwnerHintExpiry();
    _failClosed();

    try {
      if (!_observingLifecycle) {
        WidgetsBinding.instance.addObserver(this);
        _observingLifecycle = true;
      }
      final source = _sourceForTest != null
          ? _sourceForTest(trimmed)
          : (firestore ?? FirebaseFirestore.instance)
                .collection('businesses')
                .doc(trimmed)
                .snapshots(includeMetadataChanges: true)
                // Cached membership/grants are not proof of current access.
                .where((snap) => !snap.metadata.isFromCache &&
                    !snap.metadata.hasPendingWrites)
                .map((snap) => snap.exists ? snap.data() : null);
      _subscription = source.listen(
        (data) {
          if (capturedGeneration != _generation) return;
          try {
            final confirmedPlan = confirmedRetentionPlanFromSnapshot(data);
            final retentionDays = confirmedRetentionDaysFromSnapshot(
              data,
              now: _now(),
            );
            _confirmedPlan = confirmedPlan;
            _serverRetentionDays = retentionDays;
            _publishMap(data);
            _terminalPlanFailure = data == null;
            _resolveReadiness(data != null);
            if (data != null) {
              _rememberConfirmed(trimmed);
              if (identical(this, _instance)) {
                BankFilterService().syncFromEntitlements(_current);
              }
              _sendAllowedBanks(trimmed, _current.allowedBanks);
              _sendDisabledBanks(trimmed, _current.disabledBanks);
              if (confirmedPlan != null) {
                _sendRetentionPlan(trimmed, confirmedPlan);
              }
            } else if (_rememberForOwner) {
              _clearOwnerHint();
            } else {
              forgetEmployeeHint();
            }
          } catch (e) {
            debugPrint('[EntitlementsService] mapping error: ${e.runtimeType}');
            _resolveReadiness(false);
            _failClosed();
          }
        },
        onError: (Object error, StackTrace stackTrace) {
          if (capturedGeneration != _generation) return;
          debugPrint(
            '[EntitlementsService] listener error: ${error.runtimeType}',
          );
          if (error is FirebaseException && error.code == 'permission-denied') {
            _terminalPlanFailure = true;
            if (_rememberForOwner) {
              _clearOwnerHint();
            } else {
              forgetEmployeeHint();
            }
          }
          _listenerFailed = true;
          _failedWatch
            ..reset()
            ..start();
          _resolveReadiness(false);
          _failClosed();
        },
        onDone: () {
          if (capturedGeneration != _generation) return;
          _subscription = null;
          if (!_listenerFailed) {
            _listenerFailed = true;
            _failedWatch
              ..reset()
              ..start();
          }
          _resolveReadiness(false);
          _failClosed();
        },
      );
    } catch (e) {
      debugPrint('[EntitlementsService] init failed: ${e.runtimeType}');
      _listenerFailed = true;
      _failedWatch
        ..reset()
        ..start();
      _resolveReadiness(false);
      _failClosed();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _revalidate();
    // Also refresh display-only countdowns after suspension, without a read.
    _emit(_current);
  }

  /// Invalidate queued callbacks before cancellation; never close shared stream.
  void stop() {
    _resolveReadiness(false);
    _readiness = null;
    _generation++;
    _currentBusinessId = null;
    _rememberUid = null;
    _rememberForOwner = false;
    _ownerHintExpiry?.cancel();
    _listenerFailed = false;
    _terminalPlanFailure = false;
    _lastSentRetentionSignature = null;
    _lastSentAllowedSignature = null;
    _lastSentDisabledSignature = null;
    if (_togglingBanks.isNotEmpty) {
      _togglingBanks.clear();
      togglingBanksNotifier.value = const <String>{};
    }
    _failClosed();
    if (_observingLifecycle) {
      WidgetsBinding.instance.removeObserver(this);
      _observingLifecycle = false;
    }
    _detachSubscription();
  }

  @visibleForTesting
  void applyBusinessMapForTest(Map<String, dynamic>? data, {DateTime? now}) {
    stop();
    try {
      _publishMap(data, referenceNow: now);
      if (identical(this, _instance)) {
        BankFilterService().syncFromEntitlements(_current);
      }
    } catch (e) {
      debugPrint('[EntitlementsService] test mapping error: ${e.runtimeType}');
      _failClosed();
    }
  }
}
