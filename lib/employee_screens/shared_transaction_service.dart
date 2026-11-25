import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../models/entitlements.dart';
import '../services/app_session.dart';
import '../services/employee_confirmed_history.dart';
import '../services/entitlements_service.dart';
import '../services/local_history_range.dart';
import 'history/transaction_model.dart';
import 'employee_main_screen/completed_transaction.dart';
import '../services/payment_limit_service.dart';
import '../owner_screens/today_payments_page.dart'
    show counterListenerMayStart, sharedTodayFromCounter;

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

// ─── O125 review 4 (owner 2026-11-18): the counter is read only when it
// changes — one document listener, no read on «ላክ», return or pull. ───

/// What the employee reads when today's limit is full: wait until
/// tomorrow, or (free shop only) ask the owner to move to Premium. Text
/// only — no Premium button or page on the employee phone.
String employeeDailyLimitFullBody({
  required bool isAmharic,
  required bool isPremium,
}) {
  if (isPremium) {
    return isAmharic
        ? 'ገደብዎን ጨርሰዋል። እባክዎ እስከ ነገ ይጠብቁ።'
        : 'You have used up your limit. Please wait until tomorrow.';
  }
  return isAmharic
      ? 'ገደብዎን ጨርሰዋል። እባክዎ እስከ ነገ ይጠብቁ፤ አለበለዚያም የንግዱን ባለቤት ወደ ፕሪሚየም እንዲያሳድግ ያነጋግሩ።'
      : 'You have used up your limit. Please wait until tomorrow, or ask '
            'the business owner to upgrade to Premium.';
}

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
  SharedTransactionService._internal() {
    _confirmedHistory.revision.addListener(() => revision.value++);
  }

  final _confirmedHistory = EmployeeConfirmedHistory.instance;

  final List<CompletedTransaction> _transactions = [];

  // The legacy, in-memory list is never written to confirmed history.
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
  Entitlements get historyDisplayPlan {
    final scope = _confirmedHistory.scope;
    if (scope == null) return Entitlements.free;
    return _entitlementsService.employeePlanView(uid: scope.uid, boundBusinessId: scope.shop).plan;
  }

  List<CompletedTransaction> get allTransactions {
    final range = LocalHistoryRange.retained(DateTime.now(), historyDisplayPlan.retentionDays);
    final confirmed = _confirmedHistory.entries.where((e) => range.contains(e.payment.time));
    if (confirmed.isEmpty) return List.unmodifiable(_transactions);
    final ids = {for (final entry in confirmed) entry.payment.id};
    return List.unmodifiable([
      for (final entry in confirmed) entry.payment,
      ..._transactions.where((t) => !ids.contains(t.id)),
    ]);
  }

  List<CompletedTransaction> get successTransactions =>
      allTransactions.where((t) => t.status == 'success').toList();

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
  // The same document the owner Home shows (Task 4 B):
  // businesses/{shop}/dailyCounters/offers, written by the owner phone in the
  // same commit as each offer, so a publish that failed (no internet, refused)
  // never counted.
  // Review 4 (owner 2026-11-18): ONE document listener instead of reads on
  // open / return / pull / «ላክ». The server sends the document once when the
  // listener starts and again only when the number really changes, so
  // "nothing new" costs no read and «ላክ» never waits for the network.
  // Only a SERVER snapshot is used (a cached copy is ignored); null = not
  // known (no server answer yet, refused, bad data, time not trusted):
  // nothing blocks — the server still refuses an offer over the limit.
  // The count only goes up within a UTC day (firestore.rules
  // countsThisOffer), so a kept "full" stays true until the day changes,
  // and the day is judged on trusted time each time the number is asked.
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _sharedTodaySub;
  String _sharedTodaySubScope = '';
  // The Home that asked for the listener: only it may stop it (a Home being
  // disposed late must not stop the listener of the Home that replaced it).
  Object? _sharedTodayOwner;
  // Last SERVER snapshot for [_sharedTodayScope] (user + shop).
  bool _sharedTodayKnown = false;
  bool _sharedTodayExists = false;
  Object? _sharedTodayDocDay;
  Object? _sharedTodayDocCount;
  String _sharedTodayScope = '';
  // Last listener failure for this user + shop: not started again at once
  // (a refused listen is a billed read too).
  String _sharedTodayFailScope = '';
  final Stopwatch _sharedTodayFailWatch = Stopwatch();
  DateTime? _sharedTodayFailWall;

  /// Bumped when the known count changes (or becomes unknown): the Home
  /// repaints its banner.
  final ValueNotifier<int> sharedTodayRevision = ValueNotifier<int>(0);

  String get _sharedTodayCurrentScope =>
      '${AppSession.authUid}|${AppSession.scopeGeneration}|'
      '${AppSession.businessId.trim()}';

  // Both clocks, the larger wins (the stopwatch skips deep sleep, the wall
  // clock may jump): unsure = older = one more try.
  Duration? _sharedTodayFailAge(String scope) {
    final DateTime? wall = _sharedTodayFailWall;
    if (wall == null || _sharedTodayFailScope != scope) return null;
    final Duration wallAge = DateTime.now().difference(wall).abs();
    final Duration watchAge = _sharedTodayFailWatch.elapsed;
    return wallAge > watchAge ? wallAge : watchAge;
  }

  /// Today's count from the last server snapshot for this user + shop;
  /// null = not known. [serverNow] = the Home's server-anchored time (null =
  /// not trusted → unknown, never the phone's own date). A document of an
  /// older day counts as 0 (nothing shared yet today) without a new read.
  int? sharedTodayOn(DateTime? serverNow) {
    final int? day = counterUtcDay(serverNow);
    if (day == null ||
        !_sharedTodayKnown ||
        _sharedTodayScope != _sharedTodayCurrentScope) {
      return null;
    }
    return sharedTodayFromCounter(
      exists: _sharedTodayExists,
      data: <String, dynamic>{
        'day': _sharedTodayDocDay,
        'count': _sharedTodayDocCount,
      },
      utcDay: day,
    );
  }

  void _forgetSharedToday({bool notify = true}) {
    final bool had = _sharedTodayKnown;
    _sharedTodayKnown = false;
    _sharedTodayExists = false;
    _sharedTodayDocDay = null;
    _sharedTodayDocCount = null;
    _sharedTodayScope = '';
    if (had && notify) sharedTodayRevision.value++;
  }

  void _cancelSharedTodaySub() {
    final sub = _sharedTodaySub;
    _sharedTodaySub = null;
    _sharedTodaySubScope = '';
    if (sub == null) return;
    debugPrint('[SharedTransactionService] O125 counter listen: stopped');
    unawaited(
      sub.cancel().catchError((Object e) {
        debugPrint(
          '[SharedTransactionService] counter listener cancel failed: ${e.runtimeType}',
        );
      }),
    );
  }

  /// Starts the one counter listener for this user + shop. Safe to call
  /// again and again (open, return to the app, pull, «ላክ»): while it is
  /// attached nothing happens and nothing is read. After a failure it is
  /// tried again only [counterListenerMayStart]'s gap later. Call after
  /// [prepareEntitlements] returned true (the employee's shop is bound).
  void startSharedTodayListening(Object owner) {
    try {
      _sharedTodayOwner = owner;
      final String? uid = FirebaseAuth.instance.currentUser?.uid;
      final String businessId = AppSession.businessId.trim();
      if (uid == null ||
          uid != AppSession.authUid ||
          AppSession.role != 'employee' ||
          businessId.isEmpty) {
        _cancelSharedTodaySub();
        _forgetSharedToday();
        return;
      }
      final String scope = _sharedTodayCurrentScope;
      final bool listening =
          _sharedTodaySub != null && _sharedTodaySubScope == scope;
      if (!counterListenerMayStart(
        listening: listening,
        sinceFailure: _sharedTodayFailAge(scope),
      )) {
        return;
      }
      // A listener of another user / shop (if any) ends here.
      _cancelSharedTodaySub();
      if (_sharedTodayScope != scope) _forgetSharedToday();
      // Phone test aid (no ids, no numbers).
      debugPrint('[SharedTransactionService] O125 counter listen: started');
      _sharedTodaySubScope = scope;
      _sharedTodaySub = FirebaseFirestore.instance
          .collection('businesses')
          .doc(businessId)
          .collection('dailyCounters')
          .doc('offers')
          .snapshots(includeMetadataChanges: true)
          .listen(
            (snap) => _onSharedTodaySnapshot(scope, uid, snap),
            onError: (Object e) => _onSharedTodayError(scope, e),
          );
    } catch (e) {
      debugPrint(
        '[SharedTransactionService] counter listener start failed: ${e.runtimeType}',
      );
    }
  }

  /// Stops the listener when [owner] is the Home that last asked for it.
  /// The number is forgotten (unknown = no banner, no block). [notify]
  /// false from dispose(): no screen may be told to repaint while the
  /// widget tree is being torn down.
  void stopSharedTodayListening(Object owner, {bool notify = true}) {
    if (!identical(_sharedTodayOwner, owner)) return;
    _sharedTodayOwner = null;
    _cancelSharedTodaySub();
    _forgetSharedToday(notify: notify);
  }

  void _onSharedTodaySnapshot(
    String scope,
    String uid,
    DocumentSnapshot<Map<String, dynamic>> snap,
  ) {
    try {
      // A late event of a listener that was already replaced or stopped.
      if (scope != _sharedTodaySubScope) return;
      // Signed out / another shop meanwhile: this number belongs to nobody.
      if (scope != _sharedTodayCurrentScope ||
          uid != FirebaseAuth.instance.currentUser?.uid) {
        _cancelSharedTodaySub();
        _forgetSharedToday();
        return;
      }
      // A cached copy (app just opened, internet gone) is not a server
      // answer: the last server number stays, the next server one replaces it.
      if (snap.metadata.isFromCache) return;
      final Map<String, dynamic>? data = snap.data();
      final Object? day = data?['day'];
      final Object? count = data?['count'];
      // The same server answer again (internet came back, nothing new).
      if (_sharedTodayKnown &&
          _sharedTodayScope == scope &&
          _sharedTodayExists == snap.exists &&
          _sharedTodayDocDay == day &&
          _sharedTodayDocCount == count) {
        return;
      }
      _sharedTodayKnown = true;
      _sharedTodayExists = snap.exists;
      _sharedTodayDocDay = day;
      _sharedTodayDocCount = count;
      _sharedTodayScope = scope;
      final bool readable =
          !snap.exists || (day is int && count is int && count >= 0);
      // Phone test aid (no ids, no numbers): one line per server change.
      debugPrint(
        '[SharedTransactionService] O125 counter update: '
        '${readable ? 'ok' : 'unknown'}',
      );
      sharedTodayRevision.value++;
    } catch (e) {
      debugPrint(
        '[SharedTransactionService] counter snapshot failed: ${e.runtimeType}',
      );
    }
  }

  // Firestore ends a listener on an error (refused, rules older than this
  // app, quota). Unknown = no block; tried again later, never in a loop.
  void _onSharedTodayError(String scope, Object e) {
    try {
      if (scope != _sharedTodaySubScope) return;
      debugPrint(
        '[SharedTransactionService] O125 counter listen: failed (${e.runtimeType})',
      );
      _cancelSharedTodaySub();
      _sharedTodayFailScope = scope;
      _sharedTodayFailWall = DateTime.now();
      _sharedTodayFailWatch
        ..reset()
        ..start();
      _forgetSharedToday();
    } catch (err) {
      debugPrint(
        '[SharedTransactionService] counter error handling failed: ${err.runtimeType}',
      );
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
      amountMinor: t.amountMinor,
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
  List<TransactionModel> toTransactionModels({bool isAmharic = false}) {
    return allTransactions.map((t) {
      Bank bank;
      if (t.bankTag.toLowerCase().contains('tele') ||
          t.bankTag.contains('ቴሌብር')) {
        bank = Bank.telebirr;
      } else if (t.bankTag.toLowerCase().contains('cbe') ||
          t.bankTag.contains('ሲቢኢ')) {
        bank = Bank.cbe;
      } else if (t.bankTag.toLowerCase().contains('boa') ||
          t.bankTag.contains('አቢሲኒያ')) {
        // O95: a BOA payment must not show as Telebirr in History.
        bank = Bank.boa;
      } else if (t.bankTag.toLowerCase().contains('awash') ||
          t.bankTag.contains('አዋሽ')) {
        // O95: an Awash payment shows as Awash (Txn ID row) in History.
        bank = Bank.awash;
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
        senderName: t.senderName.isEmpty ? (isAmharic ? 'ደንበኛ' : 'Customer') : t.senderName,
        senderPhone: t.payerAccount ?? '', // masked (O85), only after the claim
        amount: t.amount,
        amountMinor: t.amountMinor,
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
