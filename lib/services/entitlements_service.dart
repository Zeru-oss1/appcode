import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import '../models/entitlements.dart';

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

  EntitlementsService._internal() : _now = DateTime.now, _sourceForTest = null;

  /// Isolated service for regression tests; no Firebase or new dependency needed.
  @visibleForTesting
  EntitlementsService.forTesting({
    required Stream<Map<String, dynamic>?> Function(String) source,
    required DateTime Function() now,
  }) : _now = now,
       _sourceForTest = source;

  final DateTime Function() _now;
  final Stream<Map<String, dynamic>?> Function(String)? _sourceForTest;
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
  Completer<bool>? _readiness;

  /// Wait for a real snapshot, never the synthetic Free emitted by init().
  /// Concurrent callers share the existing listener; timeout never grants a plan.
  Future<bool> ensureReady(
    String businessId, {
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final trimmed = businessId.trim();
    if (trimmed.isEmpty || timeout <= Duration.zero) return false;
    init(trimmed);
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
        _failClosed();
      }
    } catch (e) {
      debugPrint('[EntitlementsService] expiry check failed: ${e.runtimeType}');
      _failClosed();
    }
  }

  void _publishMap(Map<String, dynamic>? data, {DateTime? referenceNow}) {
    _cancelExpiry();
    // Missing expiry != explicit null. Do not guess a plan from partial data.
    if (data == null || !data.containsKey('premiumExpiresAt')) {
      _emit(Entitlements.free);
      return;
    }
    final now = referenceNow ?? _now();
    final resolved = Entitlements.fromBusinessMap(data, now: now);
    final expiry = resolved.premiumExpiresAt;
    if (resolved.isPremium && expiry != null) {
      final remaining = expiry.difference(now);
      if (remaining <= Duration.zero) {
        _emit(Entitlements.free);
        return;
      }
      _validFor = remaining;
      _expiryWatch = Stopwatch()..start();
      final capturedGeneration = _generation;
      // One expiry timer. Wall-clock rollback cannot extend this loaded grant.
      _expiryTimer = Timer(remaining, () {
        if (capturedGeneration != _generation) return;
        _failClosed();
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
  void init(String businessId, {FirebaseFirestore? firestore}) {
    final trimmed = businessId.trim();
    if (trimmed.isEmpty) {
      stop();
      return;
    }
    if (_currentBusinessId == trimmed && _subscription != null) {
      _revalidate();
      return;
    }

    _resolveReadiness(false);
    _readiness = Completer<bool>();
    _generation++;
    final capturedGeneration = _generation;
    _detachSubscription();
    _currentBusinessId = trimmed;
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
                .where((snap) => !snap.metadata.isFromCache)
                .map((snap) => snap.exists ? snap.data() : null);
      _subscription = source.listen(
        (data) {
          if (capturedGeneration != _generation) return;
          try {
            _publishMap(data);
            _resolveReadiness(data != null);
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
          _resolveReadiness(false);
          _failClosed();
        },
        onDone: () {
          if (capturedGeneration != _generation) return;
          _subscription = null;
          _resolveReadiness(false);
          _failClosed();
        },
      );
    } catch (e) {
      debugPrint('[EntitlementsService] init failed: ${e.runtimeType}');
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
    } catch (e) {
      debugPrint('[EntitlementsService] test mapping error: ${e.runtimeType}');
      _failClosed();
    }
  }
}
