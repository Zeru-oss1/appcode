import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../models/entitlements.dart';
import '../services/app_session.dart';
import '../services/entitlements_service.dart';
import 'history/transaction_model.dart';
import 'employee_main_screen/completed_transaction.dart';
import '../services/payment_limit_service.dart';
import '../owner_screens/today_payments_page.dart' show sharedTodayFromCounter;

/// O125: what the employee Home shows for today's shared payments.
enum EmployeeDailyLimitState { none, warning, full }

/// O125: [used] null = not known → [EmployeeDailyLimitState.none] (no banner,
/// no block; the server still enforces the limit). Warning when at most
/// [warnWhenLeft] are left; full when [used] reached [limit].
EmployeeDailyLimitState employeeDailyLimitState({
  required int? used,
  required int limit,
  int warnWhenLeft = 3,
}) {
  if (used == null || limit <= 0) return EmployeeDailyLimitState.none;
  if (used >= limit) return EmployeeDailyLimitState.full;
  if (limit - used <= warnWhenLeft) return EmployeeDailyLimitState.warning;
  return EmployeeDailyLimitState.none;
}

// ─── O125 review 3 (owner): the counter never slows «ላክ», no repeat reads ───
// Pure rules (tested in test/o125_employee_daily_counter_test.dart). [used]
// is today's last GOOD count (kept after a failed read), [limit] the shop's
// Entitlements limit. "Far" = more than [farLeft] places left.
bool _isFarFromDailyLimit(int? used, int limit, int farLeft) =>
    used != null && limit > 0 && limit - used > farLeft;

/// A return to the app reads the counter only after a real trip away (at
/// least [minAway]) and when the last ATTEMPT (good or failed) is old
/// enough: [farGap] when far from the limit, [nearGap] when [farLeft] or
/// fewer are left or the count is unknown. [sinceAttempt] null = no attempt
/// yet for this user + shop → read.
bool shouldReadSharedTodayOnResume({
  required Duration away,
  required Duration? sinceAttempt,
  required int? used,
  required int limit,
  Duration minAway = const Duration(seconds: 5),
  Duration nearGap = const Duration(minutes: 1),
  Duration farGap = const Duration(minutes: 5),
  int farLeft = 5,
}) {
  if (away < minAway) return false;
  if (sinceAttempt == null) return true;
  final bool far = _isFarFromDailyLimit(used, limit, farLeft);
  return sinceAttempt >= (far ? farGap : nearGap);
}

/// What «ላክ» does with the counter before sending.
enum SubmitCounterStep {
  /// Known, fresh enough and far from the limit: no read, no wait.
  sendNow,

  /// Unknown, older than [submitCounterStep]'s maxAge, near or at the limit:
  /// one fresh read, waited at most 2 s (no answer = unknown = no block).
  readFirst,
}

/// «ላክ»: [sinceAnswer] = age of today's last good count. Only a fresh read
/// may stop a request ("full" is never decided from a kept number).
SubmitCounterStep submitCounterStep({
  required int? used,
  required int limit,
  required Duration? sinceAnswer,
  Duration maxAge = const Duration(minutes: 10),
  int farLeft = 5,
}) {
  if (used == null || sinceAnswer == null || sinceAnswer > maxAge) {
    return SubmitCounterStep.readFirst;
  }
  return _isFarFromDailyLimit(used, limit, farLeft)
      ? SubmitCounterStep.sendNow
      : SubmitCounterStep.readFirst;
}

/// After a request was created: one background read only when the last
/// attempt is older than [minGap] (none yet = read). Never delays «ላክ».
bool shouldReadSharedTodayAfterRequest({
  required Duration? sinceAttempt,
  Duration minGap = const Duration(seconds: 60),
}) => sinceAttempt == null || sinceAttempt > minGap;

/// O125 review 2 (GPT-6.1): the counter's UTC day number, the same as
/// firestore.rules utcDay() — only from TRUSTED time (the employee Home's
/// server-anchored clock). null = time not trusted yet → the count is
/// unknown (no banner, no block), never yesterday's number.
int? counterUtcDay(DateTime? serverNow) =>
    serverNow == null ? null : serverNow.millisecondsSinceEpoch ~/ 86400000;

/// ─────────────────────────────────────────────────────────────────
/// SharedTransactionService
/// ─────────────────────────────────────────────────────────────────
/// ሁለት ሃላፊነት አለው:
///   1. In-memory transaction list (Home + History UI ለ Demo)
///   2. PaymentLimitService ጋር ማገናኘት — ክፍያ ሲጨመር Firestore ላይ ይጽፋል
///      እና limit check ይሰጣል
/// ─────────────────────────────────────────────────────────────────
class SharedTransactionService {
  // ── Singleton ──────────────────────────────────────────────────
  static final SharedTransactionService _instance =
      SharedTransactionService._internal();
  factory SharedTransactionService() => _instance;
  SharedTransactionService._internal();

  final List<CompletedTransaction> _transactions = [];

  // Owner 2026-10-31 (§7k): the list holds payer first names — another
  // account signing in on this phone must never see them. Still memory
  // only (durable per uid + shop = O87 / Task 10).
  String? _scopeUid;

  /// Bumped on every change: a visible History refreshes at once (2026-11-01).
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  void bindScope(String uid) {
    if (_scopeUid == uid) return;
    _scopeUid = uid;
    _transactions.clear();
    revision.value++;
  }

  // PaymentLimitService singleton reference
  final _limitService = PaymentLimitService();

  final _entitlementsService = EntitlementsService();

  bool get _hasEntitlementSession {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    return uid != null &&
        uid.isNotEmpty &&
        uid == AppSession.authUid &&
        (AppSession.role == 'owner' || AppSession.role == 'employee') &&
        AppSession.businessId.trim().isNotEmpty;
  }

  Entitlements get _entitlements {
    try {
      if (!_hasEntitlementSession) return Entitlements.free;
      return _entitlementsService.currentForBusiness(AppSession.businessId);
    } catch (e) {
      debugPrint(
        '[SharedTransactionService] entitlement read failed: ${e.runtimeType}',
      );
      return Entitlements.free;
    }
  }

  Future<bool> prepareEntitlements() => _limitService.prepareEntitlements();

  // ─── Getters ───────────────────────────────────────────────────
  List<CompletedTransaction> get allTransactions =>
      List.unmodifiable(_transactions);

  List<CompletedTransaction> get successTransactions =>
      _transactions.where((t) => t.status == 'success').toList();

  List<CompletedTransaction> get pendingTransactions =>
      _transactions.where((t) => t.status == 'pending').toList();

  List<CompletedTransaction> get expiredTransactions =>
      _transactions.where((t) => t.status == 'expired').toList();

  // ─── Limit delegation ──────────────────────────────────────────
  /// PaymentLimitService ላሉ properties shortcuts
  bool get isPremium => _entitlements.isPremium;
  int get usedCount => _limitService.activeCount;
  int get currentLimit => _entitlements.dailyPaymentLimit;
  int get remainingSlots => (currentLimit - usedCount).clamp(0, currentLimit);
  bool get isLimitReached => usedCount >= currentLimit;

  /// Limit ቅርብ ነው ወይ — ከ 3 ወይም ከ 5% ቀሪ ሲቀር soft warning
  bool get isLimitWarning {
    final remaining = remainingSlots;
    return !isLimitReached && remaining <= 3;
  }

  // ─── O125: today's shared payments (employee Home "N / limit") ───
  // The same document the owner Home reads (Task 4 B):
  // businesses/{shop}/dailyCounters/offers, written by the owner phone in the
  // same commit as each offer, so a publish that failed (no internet, refused)
  // never counted. Only a server answer is used; null = not known (no
  // internet, timeout, refused, bad data): nothing blocks (the server still
  // refuses an offer over the limit) and today's last good number, if any,
  // stays on the Home with its age (review 3) — never a fake 0.
  static const Duration _sharedTodayTimeout = Duration(seconds: 8);
  // Last GOOD answer: its count, user + shop scope, trusted UTC day and age.
  // O125 review 3 (owner): a failed read never erases it; only its age grows.
  int? _sharedToday;
  String _sharedTodayScope = '';
  int _sharedTodayDay = -1;
  final Stopwatch _sharedTodayAnswerWatch = Stopwatch();
  DateTime? _sharedTodayAnswerWall;
  // Last finished ATTEMPT (good or failed) for this user + shop: the
  // return-to-app gap counts from here, so a failed read is not repeated
  // at once either (O125 review 3).
  String _sharedTodayAttemptScope = '';
  final Stopwatch _sharedTodayAttemptWatch = Stopwatch();
  DateTime? _sharedTodayAttemptWall;
  // O125 review 3: one read at a time — «ላክ», open, return and pull share it.
  Future<int?>? _sharedTodayInFlight;
  String _sharedTodayInFlightScope = '';

  // Both clocks, the larger wins (the stopwatch skips deep sleep, the wall
  // clock may jump), like the Home's "away" check: unsure = older = read.
  static Duration _sharedTodayAge(DateTime wall, Stopwatch watch) {
    final Duration wallAge = DateTime.now().difference(wall).abs();
    final Duration watchAge = watch.elapsed;
    return wallAge > watchAge ? wallAge : watchAge;
  }

  /// How old the last good answer for this user + shop + UTC day is; null
  /// when none is known (then [sharedTodayOn] is null too).
  Duration? sharedTodayAnswerAgeOn(DateTime? serverNow) {
    final DateTime? wall = _sharedTodayAnswerWall;
    if (sharedTodayOn(serverNow) == null || wall == null) return null;
    return _sharedTodayAge(wall, _sharedTodayAnswerWatch);
  }

  /// How long ago the last read for this user + shop finished (good or
  /// failed); null = none yet.
  Duration? get sharedTodayAttemptAge {
    final DateTime? wall = _sharedTodayAttemptWall;
    if (wall == null || _sharedTodayAttemptScope != _sharedTodayCurrentScope) {
      return null;
    }
    return _sharedTodayAge(wall, _sharedTodayAttemptWatch);
  }

  String get _sharedTodayCurrentScope =>
      '${AppSession.authUid}|${AppSession.scopeGeneration}|'
      '${AppSession.businessId.trim()}';

  /// Last server count for this user + shop + UTC day; otherwise null.
  /// [serverNow] = the Home's server-anchored time (null = not trusted).
  int? sharedTodayOn(DateTime? serverNow) {
    final int? day = counterUtcDay(serverNow);
    if (day == null ||
        _sharedTodayScope != _sharedTodayCurrentScope ||
        _sharedTodayDay != day) {
      return null;
    }
    return _sharedToday;
  }

  /// Reads the counter from the server (no listener). Call only after
  /// [prepareEntitlements] returned true (the employee's shop is bound).
  /// One read at a time: a caller that comes while a read for the same
  /// user + shop is running gets that same answer (no second read).
  /// Returns THIS server answer (null = unknown), never the kept older one.
  /// [serverNow] is asked before and after the read: the counter's day is
  /// judged on server-anchored time only, never on the phone's own date.
  Future<int?> refreshSharedToday(DateTime? Function() serverNow) {
    final String scope = _sharedTodayCurrentScope;
    final Future<int?>? running = _sharedTodayInFlight;
    if (running != null && _sharedTodayInFlightScope == scope) return running;
    final Future<int?> read = _readSharedTodayOnce(scope, serverNow);
    _sharedTodayInFlight = read;
    _sharedTodayInFlightScope = scope;
    // [read] never throws (it logs and answers null).
    unawaited(
      read.whenComplete(() {
        if (identical(_sharedTodayInFlight, read)) _sharedTodayInFlight = null;
      }),
    );
    return read;
  }

  Future<int?> _readSharedTodayOnce(
    String scope,
    DateTime? Function() serverNow,
  ) async {
    try {
      final String? uid = FirebaseAuth.instance.currentUser?.uid;
      final String businessId = AppSession.businessId.trim();
      if (uid == null ||
          uid != AppSession.authUid ||
          AppSession.role != 'employee' ||
          businessId.isEmpty) {
        return null;
      }
      // O125 review 2 (GPT-6.1): a phone dated yesterday would read
      // yesterday's full count as today's and block all day. Time not
      // trusted yet = unknown = no block (owner decision 2), no read spent.
      if (counterUtcDay(serverNow()) == null) {
        debugPrint(
          '[SharedTransactionService] O125 counter read: skipped (time not trusted)',
        );
        return null;
      }
      int? value;
      int? answerDay;
      try {
        final snap = await FirebaseFirestore.instance
            .collection('businesses')
            .doc(businessId)
            .collection('dailyCounters')
            .doc('offers')
            .get(const GetOptions(source: Source.server))
            .timeout(_sharedTodayTimeout);
        answerDay = counterUtcDay(serverNow());
        value = answerDay == null
            ? null
            : sharedTodayFromCounter(
                exists: snap.exists,
                data: snap.data(),
                utcDay: answerDay,
              );
      } catch (e) {
        debugPrint(
          '[SharedTransactionService] daily counter read failed: ${e.runtimeType}',
        );
        value = null;
      }
      // Phone test aid (no ids, no numbers): one line per server read.
      debugPrint(
        '[SharedTransactionService] O125 counter read: '
        '${value == null ? 'unknown' : 'ok'}',
      );
      // Signed out / another shop meanwhile: this answer belongs to nobody.
      if (scope != _sharedTodayCurrentScope ||
          uid != FirebaseAuth.instance.currentUser?.uid) {
        return null;
      }
      _sharedTodayAttemptScope = scope;
      _sharedTodayAttemptWall = DateTime.now();
      _sharedTodayAttemptWatch
        ..reset()
        ..start();
      // Only a good answer replaces the kept one (review 3: a failed read
      // keeps today's good number; its age simply grows).
      if (value != null && answerDay != null) {
        _sharedToday = value;
        _sharedTodayScope = scope;
        _sharedTodayDay = answerDay;
        _sharedTodayAnswerWall = DateTime.now();
        _sharedTodayAnswerWatch
          ..reset()
          ..start();
      }
      return value;
    } catch (e) {
      debugPrint(
        '[SharedTransactionService] daily counter refresh failed: ${e.runtimeType}',
      );
      return null;
    }
  }

  // ─── Streams ───────────────────────────────────────────────────
  Stream<bool> get isPremiumStream => _limitService.isPremiumStream;
  Stream<int> get paymentCountStream => _limitService.paymentCountStream;

  // ─────────────────────────────────────────────────────────────
  /// ዋና ክፍያ ጨምር — limit ካለፈ LimitReached ይመልሳል
  /// [ownerUid] — null ከሆነ (Demo mode) Firestore skip ያደርጋል
  // ─────────────────────────────────────────────────────────────
  Future<TransactionAddResult> addTransaction(
    CompletedTransaction transaction, {
    String? ownerUid,
  }) async {
    final startingUid = FirebaseAuth.instance.currentUser?.uid;
    final startingGeneration = AppSession.scopeGeneration;
    final startingRole = AppSession.role;
    if (!await prepareEntitlements()) return TransactionAddResult.notReady;
    if (startingUid != FirebaseAuth.instance.currentUser?.uid ||
        startingUid != AppSession.authUid ||
        startingGeneration != AppSession.scopeGeneration ||
        startingRole != AppSession.role) {
      return TransactionAddResult.notReady;
    }
    // ── 1. Limit check ─────────────────────────────────────────
    if (isLimitReached) {
      return TransactionAddResult.limitReached;
    }

    // ── 2. In-memory insert (UI ወዲያውኑ ያሳያል) ─────────────────
    _transactions.insert(0, transaction);

    // ── 3. Firestore write (ownerUid ካለ) ──────────────────────
    if (ownerUid != null) {
      final result = await _limitService.addPayment(
        ownerUid: ownerUid,
        senderName: transaction.senderName,
        refNumber: transaction.refNumber,
        bankTag: transaction.bankTag,
        amount: transaction.amount,
        cashierId: transaction.cashierId,
        cashierName: transaction.cashierName,
      );

      if (result == PaymentAddResult.limitReached ||
          result == PaymentAddResult.notReady) {
        // The entitlement may have changed between the two checks.
        // Remove only this optimistic insertion, not a same-id older record.
        final index = _transactions.indexWhere(
          (t) => identical(t, transaction),
        );
        if (index >= 0) _transactions.removeAt(index);
        return result == PaymentAddResult.notReady
            ? TransactionAddResult.notReady
            : TransactionAddResult.limitReached;
      }
      if (result == PaymentAddResult.error) {
        // Firestore write ቢሳካ — in-memory ውስጥ አለ፣ UI ይሰራል
        // ግን Firestore count ቆጠራ ላይ ስህተት ሊኖር ስለሚችል
        // error ን ወደ caller ማሳወቅ ተገቢ ነው
        return TransactionAddResult.firestoreError;
      }
    }

    return TransactionAddResult.success;
  }

  // ─────────────────────────────────────────────────────────────
  /// Legacy addTransaction (backward compat — Firebase ሳያስፈልግ)
  /// ► EmployeeHomeTab: server-confirmed offers (Task 6 B2-2)
  // ─────────────────────────────────────────────────────────────
  void addTransactionDirect(CompletedTransaction transaction) {
    _transactions.insert(0, transaction);
    revision.value++;
  }

  /// O85 (2026-11-03): the receipt came late (2G) — fill in name, reference
  /// and masked account of an already listed confirmation, nothing else.
  void fillReceipt(String id, {String? senderName, String? refNumber, String? payerAccount}) {
    final i = _transactions.indexWhere((t) => t.id == id);
    if (i == -1) return;
    final t = _transactions[i];
    _transactions[i] = CompletedTransaction(
      id: t.id,
      senderName: senderName ?? t.senderName,
      refNumber: refNumber ?? t.refNumber,
      bankTag: t.bankTag,
      amount: t.amount,
      time: t.time,
      paidAt: t.paidAt,
      payerAccount: payerAccount ?? t.payerAccount,
      cashierId: t.cashierId,
      cashierName: t.cashierName,
      status: t.status,
    );
    revision.value++;
  }

  void deleteTransaction(String id) {
    _transactions.removeWhere((t) => t.id == id);
  }

  void deleteAllPending() {
    _transactions.removeWhere((t) => t.status == 'pending');
  }

  void deleteAllExpired() {
    _transactions.removeWhere((t) => t.status == 'expired');
  }

  // ─────────────────────────────────────────────────────────────
  /// seedDemoData — DISABLED. Dummy data removed.
  /// Employee UI calls this method; keeping signature to avoid
  /// compile errors. No data is injected.
  // ─────────────────────────────────────────────────────────────
  void seedDemoData(String employeeName, String employeePhone) {
    // intentionally empty — no dummy data
  }

  // ─────────────────────────────────────────────────────────────
  /// TransactionModel ለ History page — UI mapping
  // ─────────────────────────────────────────────────────────────
  List<TransactionModel> toTransactionModels() {
    return _transactions.map((t) {
      Bank bank;
      if (t.bankTag.toLowerCase().contains('tele') ||
          t.bankTag.contains('ቴሌብር')) {
        bank = Bank.telebirr;
      } else if (t.bankTag.toLowerCase().contains('cbe') ||
          t.bankTag.contains('ሲቢኢ')) {
        bank = Bank.cbe;
      } else {
        bank = Bank.telebirr;
      }

      TransactionStatus status;
      if (t.status == 'success') {
        status = TransactionStatus.success;
      } else if (t.status == 'pending') {
        status = TransactionStatus.expired;
      } else {
        status = TransactionStatus.failed;
      }

      return TransactionModel(
        id: t.id,
        senderName: t.senderName,
        senderPhone: t.payerAccount ?? '', // masked (O85), only after the claim
        amount: t.amount,
        dateTime: t.time,
        paidAt: t.paidAt,
        refNumber: t.refNumber,
        bank: bank,
        status: status,
        cashierName: t.cashierName,
      );
    }).toList();
  }
}

// ─────────────────────────────────────────────────────────────────
/// addTransaction() ውጤት
// ─────────────────────────────────────────────────────────────────
enum TransactionAddResult {
  notReady, // Retryable: do not consume or remove a pending request.
  success, // ሙሉ ስኬት
  limitReached, // Limit ደርሷል — ክፍያ አልተቀበለም
  firestoreError, // In-memory ተቀብሏል ግን Firestore write ሳይሳካ
}
