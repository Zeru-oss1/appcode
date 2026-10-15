import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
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
class EntitlementsService {
  static final EntitlementsService _instance = EntitlementsService._internal();

  factory EntitlementsService() => _instance;

  EntitlementsService._internal();

  final StreamController<Entitlements> _controller =
      StreamController<Entitlements>.broadcast();

  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _subscription;
  Entitlements _current = Entitlements.free;
  String? _currentBusinessId;
  int _generation = 0;

  /// Current fail-closed entitlements snapshot (defaults to [Entitlements.free]).
  Entitlements get current => _current;

  /// Broadcast stream of entitlement updates.
  Stream<Entitlements> get stream => _controller.stream;

  void _emit(Entitlements value) {
    _current = value;
    if (!_controller.isClosed) {
      _controller.add(value);
    }
  }

  /// Starts or switches the single `businesses/{businessId}` document listener.
  ///
  /// Empty [businessId] fails closed via [stop()].
  void init(String businessId, {FirebaseFirestore? firestore}) {
    final trimmed = businessId.trim();
    if (trimmed.isEmpty) {
      stop();
      return;
    }

    if (_currentBusinessId == trimmed && _subscription != null) {
      return;
    }

    _generation++;
    final int capturedGeneration = _generation;
    _subscription?.cancel();
    _subscription = null;
    _currentBusinessId = trimmed;

    // Reset to fail-closed Free immediately while waiting for the new business doc
    _emit(Entitlements.free);

    try {
      final db = firestore ?? FirebaseFirestore.instance;
      _subscription = db
          .collection('businesses')
          .doc(trimmed)
          .snapshots()
          .listen(
            (DocumentSnapshot<Map<String, dynamic>> snap) {
              if (capturedGeneration != _generation) return;
              try {
                final resolved = Entitlements.fromBusinessDoc(snap);
                _emit(resolved);
              } catch (e) {
                debugPrint(
                  '[EntitlementsService] mapping error: ${e.runtimeType}',
                );
                _emit(Entitlements.free);
              }
            },
            onError: (Object error, StackTrace stackTrace) {
              if (capturedGeneration != _generation) return;
              debugPrint(
                '[EntitlementsService] listener error: ${error.runtimeType}',
              );
              _emit(Entitlements.free);
            },
          );
    } catch (e) {
      debugPrint('[EntitlementsService] init failed: ${e.runtimeType}');
      _emit(Entitlements.free);
    }
  }

  /// Cancels active Firestore listener, invalidates in-flight callbacks, and resets
  /// to [Entitlements.free]. Does not close the broadcast stream controller.
  void stop() {
    _generation++;
    try {
      _subscription?.cancel();
    } catch (e) {
      debugPrint('[EntitlementsService] cancel error: ${e.runtimeType}');
    }
    _subscription = null;
    _currentBusinessId = null;
    _emit(Entitlements.free);
  }

  /// Synchronous evaluation helper for unit tests or pre-fetched maps.
  @visibleForTesting
  void applyBusinessMapForTest(
    Map<String, dynamic>? data, {
    DateTime? now,
  }) {
    _generation++;
    _emit(Entitlements.fromBusinessMap(data, now: now));
  }
}
