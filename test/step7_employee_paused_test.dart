// Step 7: the owner paused this employee — pure decision, notice text and
// the closed request form. Widgets here need no Firebase; the session
// listener itself (AppSession) is not pumpable without Firebase.
// ignore_for_file: subtype_of_sealed_class  // hand-written fakes for the Firestore classes
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/employee_screens/employee_main_screen/offer_dialog.dart';
import 'package:paybirr/employee_screens/employee_main_screen/payment_input_section.dart';
import 'package:paybirr/employee_screens/employee_main_screen/pending_payment.dart';
import 'package:paybirr/models/offer.dart';
import 'package:paybirr/services/app_session.dart';
import 'package:paybirr/services/offer_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _am = 'አገልግሎትዎ ለጊዜው ቆሟል። እባክዎ ባለቤቱን ያነጋግሩ።';
const _en = 'Your service is paused. Please contact the owner.';

Widget _host({
  required bool isAmharic,
  required VoidCallback onSubmit,
  required TextEditingController amount,
  required TextEditingController note,
  List<String> picked = const [],
}) {
  // Same wiring as EmployeeHomeTab: the section follows the session notifier.
  return MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ValueListenableBuilder<bool>(
          valueListenable: AppSession.employeePaused,
          builder: (context, paused, _) => PaymentInputSection(
            amountController: amount,
            noteController: note,
            onSubmit: onSubmit,
            paused: paused,
            isAmharic: isAmharic,
            banks: const ['telebirr', 'cbe'],
            selectedBank: null,
            onBankSelected: picked.add,
            rowBanks: PaymentInputSection.bankRow,
            lockedBanks: PaymentInputSection.lockedBanksFor(const ['telebirr', 'cbe']),
          ),
        ),
      ),
    ),
  );
}

void main() {
  tearDown(() => AppSession.employeePaused.value = false);

  group('pausedFromConnection', () {
    test('same as firestore.rules: only a missing field or bool false is not paused', () {
      expect(AppSession.pausedFromConnection({'isPaused': true}), isTrue);
      expect(AppSession.pausedFromConnection({'isPaused': false}), isFalse);
      expect(AppSession.pausedFromConnection(<String, dynamic>{}), isFalse);
      expect(AppSession.pausedFromConnection({'isPaused': null}), isTrue);
      expect(AppSession.pausedFromConnection({'isPaused': 'false'}), isTrue);
      expect(AppSession.pausedFromConnection({'isPaused': 0}), isTrue);
      expect(AppSession.pausedFromConnection(null), isFalse);
    });

    test('notifier starts false and notifies both ways', () {
      expect(AppSession.employeePaused.value, isFalse);
      final seen = <bool>[];
      void listener() => seen.add(AppSession.employeePaused.value);
      AppSession.employeePaused.addListener(listener);
      AppSession.employeePaused.value = true;
      AppSession.employeePaused.value = false;
      AppSession.employeePaused.removeListener(listener);
      expect(seen, [true, false]);
    });
  });

  test('owner-approved wording', () {
    expect(EmployeePausedNotice.message(true), _am);
    expect(EmployeePausedNotice.message(false), _en);
  });

  for (final am in [true, false]) {
    final lang = am ? 'Amharic' : 'English';

    testWidgets('not paused ($lang): form open, no notice', (tester) async {
      final amount = TextEditingController();
      final note = TextEditingController();
      addTearDown(amount.dispose);
      addTearDown(note.dispose);
      var sent = 0;
      await tester.pumpWidget(_host(
        isAmharic: am, onSubmit: () => sent++, amount: amount, note: note,
      ));
      expect(find.byKey(const ValueKey('employee-paused-notice')), findsNothing);
      expect(find.text(_am), findsNothing);
      expect(find.text(_en), findsNothing);
      await tester.tap(find.byType(ElevatedButton));
      expect(sent, 1);
      expect(tester.widget<TextField>(find.byType(TextField).first).enabled, isTrue);
    });

    testWidgets('paused ($lang): notice shown, form closed, flips live',
        (tester) async {
      final amount = TextEditingController();
      final note = TextEditingController();
      addTearDown(amount.dispose);
      addTearDown(note.dispose);
      var sent = 0;
      final picked = <String>[];
      AppSession.employeePaused.value = true;
      await tester.pumpWidget(_host(
        isAmharic: am, onSubmit: () => sent++, amount: amount, note: note,
        picked: picked,
      ));
      expect(find.byKey(const ValueKey('employee-paused-notice')), findsOneWidget);
      expect(find.text(am ? _am : _en), findsOneWidget);
      expect(tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
          isNull);
      for (final f in tester.widgetList<TextField>(find.byType(TextField))) {
        expect(f.enabled, isFalse);
      }
      await tester.tap(find.byType(ElevatedButton), warnIfMissed: false);
      await tester.tap(
        find.text(am ? 'ቴሌብር' : 'telebirr'),
        warnIfMissed: false,
      );
      expect(sent, 0);
      expect(picked, isEmpty);

      // The owner resumes him: everything re-opens without a restart.
      AppSession.employeePaused.value = false;
      await tester.pump();
      expect(find.byKey(const ValueKey('employee-paused-notice')), findsNothing);
      expect(tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
          isNotNull);
      await tester.tap(find.text(am ? 'ቴሌብር' : 'telebirr'));
      expect(picked, ['telebirr']);

      // And paused again live.
      AppSession.employeePaused.value = true;
      await tester.pump();
      expect(find.byKey(const ValueKey('employee-paused-notice')), findsOneWidget);
    });

    testWidgets('notice ($lang): no overflow at 320x568', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: EmployeePausedNotice(isAmharic: am),
          ),
        ),
      ));
      expect(tester.takeException(), isNull);
      expect(find.text(am ? _am : _en), findsOneWidget);
    });
  }

  // English is left out: the test font (Ahem) is wider than the app font and
  // already overflows the unchanged "Wait for Payment" button row at 320 px.
  testWidgets('paused form (Amharic): no overflow at 320x568', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final amount = TextEditingController();
    final note = TextEditingController();
    addTearDown(amount.dispose);
    addTearDown(note.dispose);
    AppSession.employeePaused.value = true;
    await tester.pumpWidget(_host(
      isAmharic: true, onSubmit: () {}, amount: amount, note: note,
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('employee-paused-notice')), findsOneWidget);
  });

  _pauseWaitTests();
  _serviceTests();
  _dialogTests();
  _sessionTests();
}

// ── fakes: no Firebase instance, the transaction is scripted ──────────────

class _FakeUser extends Fake implements User {
  @override
  String get uid => 'e1';
}

class _FakeAuth extends Fake implements FirebaseAuth {
  @override
  User? get currentUser => _FakeUser();
}

typedef _Script =
    Future<dynamic> Function(Future<dynamic> Function(Transaction) handler);

class _FakeFs extends Fake implements FirebaseFirestore {
  _FakeFs(this.script);
  final _Script script;
  int transactions = 0;

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _FakeCol(path);

  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> transactionHandler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) async {
    transactions++;
    return await script((tx) => transactionHandler(tx)) as T;
  }
}

class _FakeCol extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  _FakeCol(this.name);
  final String name;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) =>
      _FakeDoc(name, path ?? '');
}

class _FakeDoc extends Fake implements DocumentReference<Map<String, dynamic>> {
  _FakeDoc(this.col, this.docId);
  final String col;
  final String docId;

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _FakeCol(path);
}

class _FakeSnap extends Fake implements DocumentSnapshot<Map<String, dynamic>> {
  _FakeSnap(this._data);
  final Map<String, dynamic>? _data;

  @override
  Map<String, dynamic>? data() => _data;

  @override
  bool get exists => _data != null;
}

class _FakeTx extends Fake implements Transaction {
  _FakeTx(this.docs);
  final Map<String, Map<String, dynamic>> docs;
  final List<String> updated = [];

  @override
  Future<DocumentSnapshot<T>> get<T extends Object?>(
    DocumentReference<T> documentReference,
  ) async {
    final d = documentReference as _FakeDoc;
    return _FakeSnap(docs['${d.col}/${d.docId}']) as DocumentSnapshot<T>;
  }

  @override
  Transaction update(DocumentReference documentReference, Map<Object, Object?> data) {
    final d = documentReference as _FakeDoc;
    updated.add('${d.col}/${d.docId}');
    return this;
  }

  @override
  Transaction set<T>(DocumentReference<T> documentReference, T data, [SetOptions? options]) {
    final d = documentReference as _FakeDoc;
    updated.add('${d.col}/${d.docId}');
    return this;
  }
}

FirebaseException _denied() =>
    FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied');

class _Probe extends ValueNotifier<bool> {
  _Probe(super.value);
  int added = 0;
  bool get listening => hasListeners;

  @override
  void addListener(VoidCallback listener) {
    added++;
    super.addListener(listener);
  }
}

final _created = DateTime.utc(2026, 10, 26, 10);
final _now = DateTime.utc(2026, 10, 26, 10, 1);

Offer _offer({String id = 'o1', OfferMode mode = OfferMode.lastFour}) => Offer(
  id: id,
  amountMinor: mode == OfferMode.oneTap ? 20000 : 50000,
  bank: 'telebirr',
  paidAt: _created.add(const Duration(seconds: 30)),
  mode: mode,
  codeKind: OfferCodeKind.phone,
  candidateRequestIds: const ['r1'],
  status: OfferStatus.open,
  payerName: mode == OfferMode.oneTap ? 'Abebe' : null,
  createdAt: _created.add(const Duration(seconds: 30)),
);

PendingPayment _payment() => PendingPayment(
  id: 'r1',
  businessId: 'shop',
  amountMinor: 50000,
  note: 'x',
  bank: 'telebirr',
  queueNumber: 1,
  createdAt: _created,
  cashierId: 'e1',
  cashierName: 'Abebe',
);

Map<String, Map<String, dynamic>> _claimDocs({OfferMode mode = OfferMode.lastFour}) => {
  'offers/o1': {
    'amountMinor': mode == OfferMode.oneTap ? 20000 : 50000,
    'bank': 'telebirr',
    'mode': mode == OfferMode.oneTap ? 'one_tap' : 'last_four',
    'codeKind': 'phone',
    'candidateRequestIds': ['r1'],
    'status': 'open',
    'payerName': 'Abebe',
    'paidAt': Timestamp.fromDate(_created.add(const Duration(seconds: 30))),
  },
  'paymentRequests/r1': {
    'status': 'pending',
    'createdAt': Timestamp.fromDate(_created),
    'attempt3': '3333',
    'attempt3At': Timestamp.fromDate(_created.add(const Duration(seconds: 40))),
  },
  'entryCounters/e1': {'day': 0, 'dayWrong': 2, 'streak': 2, 'lastRequestId': 'r1', 'lastN': 3},
};

// ── E1: the wait on the notifier ─────────────────────────────────────────

void _pauseWaitTests() {
  group('pausedWithin', () {
    test('already paused: true at once, no listener added', () async {
      final p = _Probe(true);
      expect(await OfferService.pausedWithin(p, const Duration(seconds: 5)), isTrue);
      expect(p.added, 0);
    });

    test('turns true within the wait: true, listener and timer released', () async {
      final p = _Probe(false);
      final r = OfferService.pausedWithin(p, const Duration(seconds: 5));
      expect(p.listening, isTrue);
      p.value = true;
      expect(await r, isTrue);
      expect(p.listening, isFalse);
    });

    test('stays false: false after the wait, listener released', () async {
      final p = _Probe(false);
      expect(await OfferService.pausedWithin(p, const Duration(milliseconds: 40)), isFalse);
      expect(p.listening, isFalse);
    });

    test('a flip true→false right after still answers true', () async {
      final p = _Probe(false);
      final r = OfferService.pausedWithin(p, const Duration(milliseconds: 60));
      p.value = true;
      p.value = false; // completer already took the first true
      expect(await r, isTrue);
    });
  });
}

// ── E1: service level ────────────────────────────────────────────────────

void _serviceTests() {
  OfferService make(_FakeFs fs, ValueNotifier<bool> paused, {int ms = 40}) =>
      OfferService(
        firestore: fs,
        auth: _FakeAuth(),
        paused: paused,
        pauseWait: Duration(milliseconds: ms),
      );

  Future<OfferEntryResult> enter(OfferService s) => s.enterCode(
    businessId: 'shop', requestId: 'r1', entry: '3333', serverNow: _now,
  );
  Future<OfferClaimResult> claim(OfferService s, {List<Offer>? targets}) =>
      s.claimWithEntry(
        businessId: 'shop', requestId: 'r1', entryNumber: 3,
        targets: targets ?? [_offer()], serverNow: _now,
      );
  Future<OfferClaimOutcome> oneTap(OfferService s) =>
      s.confirmOneTap(businessId: 'shop', requestId: 'r1', offerId: 'o1');

  group('permission-denied while paused is its own outcome', () {
    test('already paused: no write is attempted at all (same outcome)', () async {
      final fs = _FakeFs((_) async => throw _denied());
      final s = make(fs, ValueNotifier(true));
      expect((await enter(s)).outcome, OfferEntryOutcome.paused);
      expect((await claim(s)).outcome, OfferClaimOutcome.paused);
      expect(await oneTap(s), OfferClaimOutcome.paused);
      expect(fs.transactions, 0);
    });

    test('entry denied, pause arrives during the wait → paused, not refused', () async {
      final p = _Probe(false);
      final s = make(_FakeFs((_) async {
        Future<void>.delayed(const Duration(milliseconds: 10), () => p.value = true);
        throw _denied();
      }), p, ms: 500);
      expect((await enter(s)).outcome, OfferEntryOutcome.paused);
      expect(p.listening, isFalse);
    });

    test('entry denied, already paused by then → paused', () async {
      final p = _Probe(false);
      final s = make(_FakeFs((_) async {
        p.value = true;
        throw _denied();
      }), p);
      expect((await enter(s)).outcome, OfferEntryOutcome.paused);
    });

    test('entry denied, NOT paused through the wait → refused as before', () async {
      final p = _Probe(false);
      final s = make(_FakeFs((_) async => throw _denied()), p);
      expect((await enter(s)).outcome, OfferEntryOutcome.refused);
      expect(p.listening, isFalse);
    });

    test('entry network failure is never paused', () async {
      final s = make(
        _FakeFs((_) async => throw FirebaseException(plugin: 'x', code: 'unavailable')),
        ValueNotifier(false),
      );
      expect((await enter(s)).outcome, OfferEntryOutcome.failed);
    });

    test('claim denied, pause during the wait → paused, nothing refused', () async {
      final p = _Probe(false);
      final s = make(_FakeFs((_) async {
        Future<void>.delayed(const Duration(milliseconds: 10), () => p.value = true);
        throw _denied();
      }), p, ms: 500);
      final r = await claim(s);
      expect(r.outcome, OfferClaimOutcome.paused);
      expect(r.refused, isEmpty);
    });

    test('claim denied, NOT paused → notMatched with the refusal (old behaviour)', () async {
      final p = _Probe(false);
      final s = make(_FakeFs((_) async => throw _denied()), p);
      final r = await claim(s);
      expect(r.outcome, OfferClaimOutcome.notMatched);
      expect(r.refused, {'o1'});
    });

    test('claim: the wait is spent once for several wrong-number targets', () async {
      final p = _Probe(false);
      final fs = _FakeFs((_) async => throw _denied());
      final s = make(fs, p);
      final r = await claim(s, targets: [_offer(id: 'o1'), _offer(id: 'o2'), _offer(id: 'o3')]);
      expect(r.outcome, OfferClaimOutcome.notMatched);
      expect(r.refused, {'o1', 'o2', 'o3'});
      expect(fs.transactions, 3);
      expect(p.added, 2); // the call-long observer + ONE wait
      expect(p.listening, isFalse);
    });

    test('claim: pause lands between two targets → paused, earlier refusal dropped', () async {
      final p = _Probe(false);
      var calls = 0;
      final s = make(_FakeFs((_) async {
        calls++;
        if (calls == 2) p.value = true;
        throw _denied();
      }), p);
      final r = await claim(s, targets: [_offer(id: 'o1'), _offer(id: 'o2')]);
      expect(r.outcome, OfferClaimOutcome.paused);
      expect(r.refused, isEmpty);
    });

    test('claim: A refused, B denied, the pause arrives only AFTER B → paused, no wrong code', () async {
      final p = _Probe(false);
      var calls = 0;
      final s = make(_FakeFs((_) async {
        calls++;
        if (calls == 2) {
          Future<void>.delayed(const Duration(milliseconds: 20), () => p.value = true);
        }
        throw _denied();
      }), p, ms: 500);
      final r = await claim(s, targets: [_offer(id: 'o1'), _offer(id: 'o2')]);
      expect(r.outcome, OfferClaimOutcome.paused);
      expect(r.refused, isEmpty);
    });

    test('claim control: A refused, B succeeds without a pause → claimed, no wait', () async {
      final p = _Probe(false);
      var calls = 0;
      final tx = _FakeTx(_claimDocs());
      final s = make(_FakeFs((handler) {
        calls++;
        if (calls == 1) throw _denied();
        return handler(tx);
      }), p);
      final r = await claim(s, targets: [_offer(id: 'ox'), _offer()]);
      expect(r.outcome, OfferClaimOutcome.claimed);
      expect(r.offerId, 'o1');
      expect(r.refused, {'ox'});
      expect(p.added, 1); // only the call-long observer, no wait
      expect(p.listening, isFalse);
    });

    test('claim: a closed request is reported as closed even if a pause was seen after an earlier refusal', () async {
      final p = _Probe(false);
      var calls = 0;
      final docs = _claimDocs();
      docs['paymentRequests/r1'] = {...docs['paymentRequests/r1']!, 'status': 'confirmed'};
      final tx = _FakeTx(docs);
      final s = make(_FakeFs((handler) {
        calls++;
        if (calls == 1) {
          p.value = true;
          p.value = false;
          throw _denied();
        }
        return handler(tx);
      }), p);
      final r = await claim(s, targets: [_offer(id: 'ox'), _offer()]);
      expect(r.outcome, OfferClaimOutcome.requestClosed);
      expect(p.listening, isFalse);
    });

    test('claim: a pause that starts AND ends while targets are tried → paused, no wrong code', () async {
      final p = _Probe(false);
      var calls = 0;
      final s = make(_FakeFs((_) async {
        calls++;
        if (calls == 1) {
          p.value = true; // the denial below is this pause…
          p.value = false; // …already lifted when the answer is read
        }
        throw _denied();
      }), p);
      final r = await claim(s, targets: [_offer(id: 'o1'), _offer(id: 'o2')]);
      expect(r.outcome, OfferClaimOutcome.paused);
      expect(r.refused, isEmpty);
      expect(p.listening, isFalse);
    });

    test('one-tap denied: pause → paused; not paused → failed as before', () async {
      final p = _Probe(false);
      final s1 = make(_FakeFs((_) async {
        Future<void>.delayed(const Duration(milliseconds: 10), () => p.value = true);
        throw _denied();
      }), p, ms: 500);
      expect(await oneTap(s1), OfferClaimOutcome.paused);
      final s2 = make(_FakeFs((_) async => throw _denied()), _Probe(false));
      expect(await oneTap(s2), OfferClaimOutcome.failed);
    });

    test('after the owner resumes the SAME entry/number confirms with the server', () async {
      final p = ValueNotifier<bool>(true);
      final tx = _FakeTx(_claimDocs());
      final fs = _FakeFs((handler) => handler(tx));
      final s = make(fs, p);
      expect((await claim(s)).outcome, OfferClaimOutcome.paused);
      expect(fs.transactions, 0); // nothing was sent while paused
      p.value = false;
      final r = await claim(s);
      expect(r.outcome, OfferClaimOutcome.claimed);
      expect(r.offerId, 'o1');
      expect(tx.updated, contains('offers/o1'));
      expect(tx.updated, contains('paymentRequests/r1'));
      expect(tx.updated, contains('entryCounters/e1'));
    });

    test('one-tap confirms after resume', () async {
      final p = ValueNotifier<bool>(true);
      final tx = _FakeTx(_claimDocs(mode: OfferMode.oneTap));
      final s = make(_FakeFs((handler) => handler(tx)), p);
      expect(await oneTap(s), OfferClaimOutcome.paused);
      p.value = false;
      expect(await oneTap(s), OfferClaimOutcome.claimed);
    });
  });
}

// ── E1 + E10: the two dialogs ────────────────────────────────────────────

class _ScriptedService extends OfferService {
  _ScriptedService(this._offers, {List<String?>? attempts})
    : _attempts = attempts ?? List<String?>.filled(3, null),
      super(
        firestore: _FakeFs((_) async => throw StateError('no network here')),
        auth: _FakeAuth(),
      );

  final List<Offer> _offers;
  final List<String?> _attempts;
  final List<String> entered = [];
  final List<({int n, List<String> targets})> claims = [];
  int oneTapCalls = 0;
  Future<OfferEntryResult> Function(String entry) onEnter =
      (_) async => const OfferEntryResult(OfferEntryOutcome.failed);
  Future<OfferClaimResult> Function(int n) onClaim =
      (_) async => const OfferClaimResult(OfferClaimOutcome.failed);
  Future<OfferClaimOutcome> Function() onOneTap =
      () async => OfferClaimOutcome.failed;

  @override
  List<Offer> get offers => _offers;
  @override
  bool listCompleteFor(DateTime requestCreatedAt) => true;
  @override
  List<String?>? cachedAttempts(String requestId) => _attempts;
  @override
  bool lockKnownOn(DateTime serverNow) => true;
  @override
  bool isEntryLockedOn(DateTime serverNow) => false;
  @override
  void loadHints({required String businessId, required Iterable<Offer> offers}) {}
  @override
  String? hintFor(String offerId) => null;

  @override
  Future<OfferEntryResult> enterCode({
    required String businessId,
    required String requestId,
    required String entry,
    required DateTime serverNow,
    Offer? forOffer,
  }) {
    entered.add(entry);
    return onEnter(entry);
  }

  @override
  Future<OfferClaimResult> claimWithEntry({
    required String businessId,
    required String requestId,
    required int entryNumber,
    required List<Offer> targets,
    required DateTime serverNow,
  }) {
    claims.add((n: entryNumber, targets: [for (final t in targets) t.id]));
    return onClaim(entryNumber);
  }

  @override
  Future<OfferClaimOutcome> confirmOneTap({
    required String businessId,
    required String requestId,
    required String offerId,
  }) {
    oneTapCalls++;
    return onOneTap();
  }
}

class _Harness {
  _Harness(this.service, {required this.am});
  final _ScriptedService service;
  final bool am;
  int calls = 0;
  final List<VerificationFailReason> failed = [];
  OfferDialogResult? result;
  bool closed = false;

  Widget get app => MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: TextButton(
            key: const ValueKey('open'),
            onPressed: () async {
              final r = await showOfferDialog(
                context: context,
                payment: _payment(),
                offers: service.offers,
                isAmharic: am,
                service: service,
                serverNow: () => _now,
                onCallOwner: () => calls++,
                otherOpenRequests: () => [_payment()],
                onVerificationFailed: (p, reason) => failed.add(reason),
              );
              result = r;
              closed = true;
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(app);
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }
}

const _pausedKey = ValueKey('offer_paused_message');
const _submitKey = ValueKey('offer_code_submit');
const _fieldKey = ValueKey('offer_code_field_phone');
const _confirmKey = ValueKey('offer_one_tap_confirm');

bool _enabled(WidgetTester tester, Finder f) {
  final w = tester.widget(f);
  if (w is ElevatedButton) return w.onPressed != null;
  if (w is TextButton) return w.onPressed != null;
  if (w is OutlinedButton) return w.onPressed != null;
  throw StateError('not a button: ${w.runtimeType}');
}

void _dialogTests() {
  tearDown(() => AppSession.employeePaused.value = false);

  Future<void> settle(WidgetTester tester) async {
    // The "slow check" timer (4 s) and the 1 s ticker must not outlive a test.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  group('last-four dialog', () {
    testWidgets('LAST attempt: pause denial on the entry spends nothing, then the same entry confirms',
        (tester) async {
      // Two of three tries already used: one left.
      final svc = _ScriptedService([_offer()], attempts: ['1111', '2222', null]);
      final h = _Harness(svc, am: false);
      var denied = true;
      svc.onEnter = (entry) async {
        if (denied) {
          AppSession.employeePaused.value = true; // the listener caught up
          return const OfferEntryResult(OfferEntryOutcome.paused);
        }
        return const OfferEntryResult(OfferEntryOutcome.saved, entryNumber: 3);
      };
      svc.onClaim = (n) async =>
          const OfferClaimResult(OfferClaimOutcome.claimed, offerId: 'o1');
      await h.open(tester);

      await tester.enterText(find.byKey(_fieldKey), '3333');
      await tester.pump();
      await tester.tap(find.byKey(_submitKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(svc.entered, ['3333']);
      expect(svc.claims, isEmpty);
      expect(h.failed, isEmpty, reason: 'not tries-used, not locked');
      expect(h.closed, isFalse);
      expect(find.byKey(_pausedKey), findsOneWidget);
      expect(find.text(_en), findsOneWidget);
      expect(find.textContaining('No match'), findsNothing);
      expect(find.textContaining('No tries left'), findsNothing);
      expect(find.textContaining('not accepted'), findsNothing);
      expect(tester.widget<TextField>(find.byKey(_fieldKey)).controller!.text, '3333');
      expect(_enabled(tester, find.byKey(_submitKey)), isFalse);

      // Resumed: the paused text goes, the same entry is sent again.
      denied = false;
      AppSession.employeePaused.value = false;
      await tester.pump();
      expect(find.byKey(_pausedKey), findsNothing);
      expect(_enabled(tester, find.byKey(_submitKey)), isTrue);
      await tester.tap(find.byKey(_submitKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(svc.entered, ['3333', '3333']);
      expect(svc.claims.single.n, 3, reason: 'same attempt number as before the pause');
      expect(h.closed, isTrue);
      expect(h.result?.offerId, 'o1');
      expect(h.failed, isEmpty);
      await settle(tester);
    });

    testWidgets('entry already saved (no tries left): pause denial of the claim keeps it retryable',
        (tester) async {
      final svc = _ScriptedService([_offer()], attempts: ['1111', '2222', null]);
      final h = _Harness(svc, am: true);
      svc.onEnter = (_) async =>
          const OfferEntryResult(OfferEntryOutcome.saved, entryNumber: 3);
      var denied = true;
      svc.onClaim = (n) async {
        if (denied) {
          AppSession.employeePaused.value = true;
          return const OfferClaimResult(OfferClaimOutcome.paused);
        }
        return const OfferClaimResult(OfferClaimOutcome.claimed, offerId: 'o1');
      };
      await h.open(tester);
      await tester.enterText(find.byKey(_fieldKey), '3333');
      await tester.pump();
      await tester.tap(find.byKey(_submitKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(h.failed, isEmpty, reason: 'tries are now 3/3 but this is no wrong number');
      expect(h.closed, isFalse);
      expect(find.text(_am), findsOneWidget);
      expect(find.textContaining('ሙከራ አልቀረም'), findsNothing);
      expect(find.textContaining('አልገጠመም'), findsNothing);
      expect(_enabled(tester, find.byKey(_submitKey)), isFalse);

      denied = false;
      AppSession.employeePaused.value = false;
      await tester.pump();
      expect(find.text(_am), findsNothing);
      expect(_enabled(tester, find.byKey(_submitKey)), isTrue);
      await tester.tap(find.byKey(_submitKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(svc.entered, ['3333'], reason: 'the saved entry is not written again');
      expect(svc.claims.map((c) => c.n), [3, 3]);
      expect(svc.claims.last.targets, ['o1'], reason: 'nothing was remembered as refused');
      expect(h.result?.offerId, 'o1');
      expect(h.failed, isEmpty);
      await settle(tester);
    });

    for (final am in [false, true]) {
      testWidgets('open dialog follows the pause live (${am ? 'am' : 'en'}): Verify off, call + close stay',
          (tester) async {
        final svc = _ScriptedService([_offer()]);
        final h = _Harness(svc, am: am);
        await h.open(tester);
        final call = find.text(am ? '📞 ለባለቤቱ ይደውሉ' : '📞 Call owner');
        final close = find.text(am ? 'ዝጋ' : 'Close');
        expect(find.byKey(_pausedKey), findsNothing);
        expect(_enabled(tester, find.byKey(_submitKey)), isTrue);
        expect(call, findsNothing);

        AppSession.employeePaused.value = true;
        await tester.pump();
        expect(find.text(am ? _am : _en), findsOneWidget);
        expect(_enabled(tester, find.byKey(_submitKey)), isFalse);
        expect(call, findsOneWidget);
        expect(_enabled(tester, find.ancestor(of: call, matching: find.byType(TextButton))), isTrue);
        expect(_enabled(tester, find.ancestor(of: close, matching: find.byType(TextButton))), isTrue);
        await tester.tap(call);
        expect(h.calls, 1);

        AppSession.employeePaused.value = false;
        await tester.pump();
        expect(find.byKey(_pausedKey), findsNothing);
        expect(_enabled(tester, find.byKey(_submitKey)), isTrue);

        AppSession.employeePaused.value = true;
        await tester.pump();
        expect(_enabled(tester, find.byKey(_submitKey)), isFalse);
        await settle(tester);
      });

      testWidgets('paused code step has no overflow at 320x568 (${am ? 'am' : 'en'})',
          (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        AppSession.employeePaused.value = true;
        final h = _Harness(_ScriptedService([_offer()]), am: am);
        await h.open(tester);
        expect(find.byKey(_pausedKey), findsOneWidget);
        expect(tester.takeException(), isNull);
        await settle(tester);
      });
    }
  });

  group('one-tap dialog', () {
    for (final am in [false, true]) {
      testWidgets('Confirm follows the pause live (${am ? 'am' : 'en'}); call and close stay',
          (tester) async {
        final svc = _ScriptedService([_offer(mode: OfferMode.oneTap)]);
        final h = _Harness(svc, am: am);
        await h.open(tester);
        final call = find.text(am ? '📞 ባለቤቱ' : '📞 Owner');
        final close = find.byKey(const ValueKey('offer_one_tap_close'));
        expect(_enabled(tester, find.byKey(_confirmKey)), isTrue);
        expect(find.byKey(_pausedKey), findsNothing);

        AppSession.employeePaused.value = true;
        await tester.pump();
        expect(find.text(am ? _am : _en), findsOneWidget);
        expect(_enabled(tester, find.byKey(_confirmKey)), isFalse);
        expect(_enabled(tester, find.ancestor(of: call, matching: find.byType(TextButton))), isTrue);
        expect(_enabled(tester, close), isTrue);
        await tester.tap(call);
        expect(h.calls, 1);
        expect(svc.oneTapCalls, 0);

        AppSession.employeePaused.value = false;
        await tester.pump();
        expect(find.byKey(_pausedKey), findsNothing);
        expect(_enabled(tester, find.byKey(_confirmKey)), isTrue);
        await settle(tester);
      });

      testWidgets('paused one-tap has no overflow at 320x568 (${am ? 'am' : 'en'})',
          (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        AppSession.employeePaused.value = true;
        final h = _Harness(_ScriptedService([_offer(mode: OfferMode.oneTap)]), am: am);
        await h.open(tester);
        expect(find.byKey(_pausedKey), findsOneWidget);
        expect(tester.takeException(), isNull);
        await settle(tester);
      });
    }

    testWidgets('server says paused after the tap: dialog stays, no "changed", confirms after resume',
        (tester) async {
      final svc = _ScriptedService([_offer(mode: OfferMode.oneTap)]);
      final h = _Harness(svc, am: false);
      var denied = true;
      svc.onOneTap = () async {
        if (denied) {
          AppSession.employeePaused.value = true;
          return OfferClaimOutcome.paused;
        }
        return OfferClaimOutcome.claimed;
      };
      await h.open(tester);
      await tester.tap(find.byKey(_confirmKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(h.closed, isFalse);
      expect(find.textContaining('changed'), findsNothing);
      expect(find.textContaining('Could not confirm'), findsNothing);
      expect(find.text(_en), findsOneWidget);

      denied = false;
      AppSession.employeePaused.value = false;
      await tester.pump();
      await tester.tap(find.byKey(_confirmKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(svc.oneTapCalls, 2);
      expect(h.closed, isTrue);
      expect(h.result?.offerId, 'o1');
      await settle(tester);
    });
  });
}

// ── E9: an uncertain denial keeps the pause ──────────────────────────────

void _sessionTests() {
  group('pause survives only uncertain denials of the same account/session', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      AppSession.debugStopEmployeeScope();
    });
    tearDown(() {
      AppSession.debugStopEmployeeScope();
      AppSession.employeePaused.value = false;
    });

    test('decision table', () {
      bool keep({bool revoked = false, (String, int)? key = const ('u1', 3), String? uid = 'u1', int gen = 3}) =>
          AppSession.keepsPauseOnDeny(revoked: revoked, pausedKey: key, scopeUid: uid, generation: gen);
      expect(keep(), isTrue);
      expect(keep(revoked: true), isFalse);
      expect(keep(key: null), isFalse);
      expect(keep(uid: null), isFalse);
      expect(keep(uid: 'u2'), isFalse, reason: 'another account');
      expect(keep(gen: 4), isFalse, reason: 'another session generation');
    });

    test('non-revoked denial keeps the pause (more than one invitation, bad scope, refused read)', () {
      AppSession.debugBindPausedScope('u1');
      AppSession.debugDenyEmployeeScope();
      expect(AppSession.employeePaused.value, isTrue);
      AppSession.debugDenyEmployeeScope();
      expect(AppSession.employeePaused.value, isTrue);
    });

    test('confirmed revocation clears the pause', () {
      AppSession.debugBindPausedScope('u1');
      AppSession.debugDenyEmployeeScope(revoked: true);
      expect(AppSession.employeePaused.value, isFalse);
    });

    test('a denial in another session generation does not keep it', () {
      AppSession.debugBindPausedScope('u1');
      AppSession.scopeGeneration++;
      addTearDown(() => AppSession.scopeGeneration--);
      AppSession.debugDenyEmployeeScope();
      expect(AppSession.employeePaused.value, isFalse);
    });

    test('stop path: kept only when asked (uncertain end), cleared otherwise (logout / switch)', () {
      AppSession.debugBindPausedScope('u1');
      AppSession.debugStopEmployeeScope(keepPaused: true);
      expect(AppSession.employeePaused.value, isTrue);
      AppSession.debugStopEmployeeScope(); // logout, lock, account switch
      expect(AppSession.employeePaused.value, isFalse);
    });
  });
}
