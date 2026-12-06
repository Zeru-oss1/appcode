import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/entitlements.dart';

/// O134 (owner 2026-11-21): the last plan the SERVER confirmed for this
/// employee + shop, kept on the phone so the bank row does not start locked
/// on every open. DISPLAY ONLY — never a grant: «ክፍያ ጠብቅ» still waits for
/// the server's answer, and firestore.rules (bankAllowedForShop) refuse a
/// Premium bank for a Free shop whatever the phone shows.
///
/// Written only when the server's plan CHANGED (no write per snapshot, no
/// read of its own). Cleared when the employee leaves / is removed / signs
/// out or deletes the account — NOT when a bind fails for the network (that
/// is exactly when it is needed).
@immutable
class PlanHint {
  final String uid;
  final String businessId;
  final bool premium;

  /// Premium end (ms since epoch, UTC). null = no end (explicit null on the
  /// server, PREMIUM_SPEC §2.2). Ignored for Free.
  final int? expiresAtMs;

  /// O163: owner-disabled banks confirmed by the server (display only).
  final List<String> disabledBanks;

  const PlanHint({
    required this.uid,
    required this.businessId,
    required this.premium,
    this.expiresAtMs,
    this.disabledBanks = const <String>[],
  });

  /// From the plan the server just confirmed.
  factory PlanHint.of({
    required String uid,
    required String businessId,
    required Entitlements plan,
  }) {
    return PlanHint(
      uid: uid,
      businessId: businessId,
      premium: plan.isPremium,
      expiresAtMs: plan.isPremium
          ? plan.premiumExpiresAt?.toUtc().millisecondsSinceEpoch
          : null,
      disabledBanks: Entitlements.parseDisabledBanks(plan.disabledBanks),
    );
  }

  /// The remembered plan as of [now] (phone clock). A Premium whose end has
  /// passed is shown as Free — never a longer Premium than the server gave.
  Entitlements toEntitlements(DateTime now) {
    final disabled = Entitlements.parseDisabledBanks(disabledBanks);
    if (!premium) return Entitlements.freeWith(disabledBanks: disabled);
    final int? ms = expiresAtMs;
    if (ms == null) return Entitlements.premium(disabledBanks: disabled);
    final DateTime end = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    if (!end.isAfter(now.toUtc())) {
      return Entitlements.freeWith(disabledBanks: disabled);
    }
    return Entitlements.premium(
      expiresAt: end.toLocal(),
      disabledBanks: disabled,
    );
  }

  bool sameAs(PlanHint other) =>
      uid == other.uid &&
      businessId == other.businessId &&
      premium == other.premium &&
      expiresAtMs == other.expiresAtMs &&
      listEquals(disabledBanks, other.disabledBanks);

  String encode() => jsonEncode(<String, Object?>{
    'v': 1,
    'uid': uid,
    'shop': businessId,
    'premium': premium,
    'exp': expiresAtMs,
    'disabled': disabledBanks,
  });

  /// Fail closed: anything unexpected = no hint.
  static PlanHint? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final Object? data = jsonDecode(raw);
      if (data is! Map<String, dynamic> || data['v'] != 1) return null;
      final Object? uid = data['uid'];
      final Object? shop = data['shop'];
      final Object? premium = data['premium'];
      final Object? exp = data['exp'];
      if (uid is! String || uid.isEmpty || uid.contains('/')) return null;
      if (shop is! String || shop.isEmpty || shop.contains('/')) return null;
      if (premium is! bool || !data.containsKey('exp')) return null;
      if (exp != null && (exp is! int || exp.abs() > 8640000000000000)) {
        return null;
      }
      List<String> disabled = const <String>[];
      if (data.containsKey('disabled')) {
        final Object? rawDisabled = data['disabled'];
        if (rawDisabled is! List) return null;
        disabled = Entitlements.parseDisabledBanks(rawDisabled);
      }
      return PlanHint(
        uid: uid,
        businessId: shop,
        premium: premium,
        expiresAtMs: exp as int?,
        disabledBanks: disabled,
      );
    } catch (e) {
      debugPrint('[PlanHint] decode failed: ${e.runtimeType}');
      return null;
    }
  }
}

/// Where a display-only shop plan comes from.
enum PlanDisplayState {
  /// The server answered for the bound shop (as before O134).
  confirmed,

  /// No server answer yet; the last server-confirmed plan of this employee.
  remembered,

  /// Nothing known yet: the row says "checking", never "contact the owner".
  checking,
}

@immutable
class EmployeePlanView {
  final PlanDisplayState state;
  final Entitlements plan;
  const EmployeePlanView(this.state, this.plan);

  static const EmployeePlanView checking = EmployeePlanView(
    PlanDisplayState.checking,
    Entitlements.free,
  );
}

/// SharedPreferences storage of the one [PlanHint] (best effort; a failure
/// only means the next open starts with "checking").
class PlanHintStore {
  PlanHintStore._();

  static const String key = 'paybirr_plan_hint_v1';
  static const String ownerKey = 'paybirr_owner_plan_hint_v1';
  static Future<void> _pending = Future<void>.value();

  // Preserve save/clear ordering even when a session ends during a save.
  static Future<void> _enqueue(Future<void> Function() work) {
    return _pending = _pending.then((_) => work());
  }

  static Future<void> save(PlanHint hint, {bool forOwner = false}) => _enqueue(() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(forOwner ? ownerKey : key, hint.encode());
    } catch (e) {
      debugPrint('[PlanHintStore] save failed: ${e.runtimeType}');
    }
  });

  static Future<void> clearEmployee() => _enqueue(() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(key);
    } catch (e) {
      debugPrint('[PlanHintStore] clear employee failed: ${e.runtimeType}');
    }
  });

  static Future<void> clearOwner() => _enqueue(() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(ownerKey);
    } catch (e) {
      debugPrint('[PlanHintStore] clear owner failed: ${e.runtimeType}');
    }
  });

  static Future<void> clear() => _enqueue(() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(key);
      await prefs.remove(ownerKey);
    } catch (e) {
      debugPrint('[PlanHintStore] clear failed: ${e.runtimeType}');
    }
  });
}
