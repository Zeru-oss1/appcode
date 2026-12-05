// Step 7 (O109): no owner employee action can spin forever. With a server
// call that never answers, the spinner ends after the timeout, the row /
// button is usable again and the owner is asked to check the internet.
// Pause / resume keep the outcome-unknown wording and offer Retry with the
// same explicit value, only while the row still differs from it.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/owner_screens/employee_settings_page.dart';
import 'package:paybirr/owner_screens/manage_employees_page.dart';
import 'package:paybirr/owner_screens/widgets/employees/add_employee_page.dart';
import 'package:paybirr/owner_screens/widgets/employees/connection_change_text.dart';
import 'package:paybirr/services/firebase_service.dart' show ConnectionChange;

Map<String, dynamic> _accepted(
  String connectionId,
  String name, {
  bool paused = false,
}) => {
  'id': 'u-$connectionId',
  'connectionId': connectionId,
  'ownerBusinessId': 'shop1',
  'name': name,
  'phone': '+251911223344',
  'status': 'accepted',
  'isPending': false,
  'isPaused': paused,
};

Map<String, dynamic> _pending(String connectionId, String name) => {
  'id': connectionId,
  'connectionId': connectionId,
  'ownerBusinessId': 'shop1',
  'name': name,
  'phone': '+251922334455',
  'status': 'pending',
  'isPending': true,
  'isPaused': false,
};

Finder _menuButton(String id) => find.byKey(ValueKey('employee-menu-$id'));
Finder _busy(String id) => find.byKey(ValueKey('employee-busy-$id'));
final Finder _retry = find.byKey(const ValueKey('employee-pause-retry'));

PopupMenuButton<Object?> _menu(WidgetTester tester, String id) =>
    tester.widget<PopupMenuButton<Object?>>(_menuButton(id));

/// A few frames without pumpAndSettle: a spinner never settles.
Future<void> _frames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

/// Lets the action timeout fire, then the result animate in.
Future<void> _afterTimeout(WidgetTester tester, Duration timeout) async {
  await tester.pump(timeout);
  await _frames(tester);
}

Future<void> _smallScreen(WidgetTester tester) async {
  tester.view.physicalSize = const Size(320, 568);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// A server call that never answers.
Future<ConnectionChange> _never(String _) => Completer<ConnectionChange>().future;

Future<void> _pumpManage(
  WidgetTester tester,
  List<Map<String, dynamic>> employees, {
  bool am = false,
  Future<ConnectionChange> Function(
    String connectionId,
    bool paused, {
    required String shopId,
  })? setPaused,
  Future<ConnectionChange> Function(String connectionId)? remove,
  Future<ConnectionChange> Function(String connectionId)? cancel,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ManageEmployeesPage(
          isAmharic: am,
          businessName: 'Shop',
          employees: employees,
          setPausedOverride: setPaused,
          removeOverride: remove,
          cancelOverride: cancel,
        ),
      ),
    ),
  );
  await tester.pump();
}

/// Opens the ⋮ menu of [id], picks [item] and confirms with the yes button.
Future<void> _confirmAction(
  WidgetTester tester,
  String id,
  String item,
) async {
  await tester.tap(_menuButton(id));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey(item)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('employee-confirm-yes')));
  await _frames(tester);
}

/// Opens the add page, fills a valid name and phone and taps Save.
Future<void> _openAddAndSubmit(
  WidgetTester tester,
  Future<InviteOutcome> Function(Map<String, dynamic>) onSubmit, {
  bool am = false,
}) async {
  await tester.pumpWidget(
    MaterialApp(home: AddEmployeePage(isAmharic: am, onSubmit: onSubmit)),
  );
  await tester.pump();
  await tester.enterText(find.byType(TextField).at(0), 'Abebe');
  await tester.enterText(find.byType(TextField).at(2), '0911223344');
  await tester.pump();
  await tester.tap(find.text(am ? 'አስቀምጥ' : 'Save'));
  await _frames(tester);
}

TextButton _addSaveButton(WidgetTester tester) => tester.widget<TextButton>(
  find.descendant(of: find.byType(AppBar), matching: find.byType(TextButton)),
);

void main() {
  group('employee rows: a call that never answers', () {
    testWidgets(
      'pause: spinner ends, menu usable, unknown wording; Retry re-sends pause',
      (tester) async {
        final calls = <(String, bool, String)>[];
        await _pumpManage(
          tester,
          [_accepted('c1', 'Abebe'), _accepted('c3', 'Hana')],
          setPaused: (id, paused, {required shopId}) {
            calls.add((id, paused, shopId));
            return Completer<ConnectionChange>().future;
          },
        );
        await _confirmAction(tester, 'c1', 'employee-menu-pause');
        expect(_busy('c1'), findsOneWidget);
        expect(_menu(tester, 'c1').enabled, isFalse);

        // Just before the timeout it is still waiting.
        await tester.pump(
          kEmployeeActionTimeout - const Duration(milliseconds: 400),
        );
        expect(_busy('c1'), findsOneWidget);

        await _afterTimeout(tester, const Duration(milliseconds: 400));
        expect(_busy('c1'), findsNothing);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(_menu(tester, 'c1').enabled, isTrue);
        expect(
          find.text(
            "Could not confirm the change was saved. Check your internet and the employee's status.",
          ),
          findsOneWidget,
        );
        expect(_retry, findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);

        // The row still shows "running": Retry sends the same pause again.
        await tester.tap(_retry);
        await _frames(tester);
        expect(calls, [('c1', true, 'shop1'), ('c1', true, 'shop1')]);
        expect(_busy('c1'), findsOneWidget);

        // The retry never answers either: it ends the same way.
        await _afterTimeout(tester, kEmployeeActionTimeout);
        expect(_busy('c1'), findsNothing);
        expect(_menu(tester, 'c1').enabled, isTrue);
        expect(find.text(pauseUnconfirmedText(false)), findsOneWidget);
      },
    );

    testWidgets('resume: Retry sends the explicit resume value, not a toggle', (
      tester,
    ) async {
      final calls = <(String, bool)>[];
      await _pumpManage(
        tester,
        [_accepted('c1', 'Abebe', paused: true)],
        setPaused: (id, paused, {required shopId}) {
          calls.add((id, paused));
          return Completer<ConnectionChange>().future;
        },
      );
      await _confirmAction(tester, 'c1', 'employee-menu-resume');
      await _afterTimeout(tester, kEmployeeActionTimeout);
      expect(_busy('c1'), findsNothing);
      expect(_menu(tester, 'c1').enabled, isTrue);

      await tester.tap(_retry);
      await _frames(tester);
      expect(calls, [('c1', false), ('c1', false)]);
      await _afterTimeout(tester, kEmployeeActionTimeout);
      expect(_busy('c1'), findsNothing);
    });

    testWidgets('Retry sends nothing when the row already shows the change', (
      tester,
    ) async {
      final employees = [_accepted('c1', 'Abebe'), _accepted('c3', 'Hana')];
      final calls = <String>[];
      await _pumpManage(
        tester,
        employees,
        setPaused: (id, paused, {required shopId}) {
          calls.add(id);
          return Completer<ConnectionChange>().future;
        },
      );
      await _confirmAction(tester, 'c1', 'employee-menu-pause');
      await _afterTimeout(tester, kEmployeeActionTimeout);
      expect(_retry, findsOneWidget);

      // The first try landed after all: the listener delivered the paused row.
      employees[0]['isPaused'] = true;
      await tester.tap(_retry);
      await _frames(tester);
      expect(calls, ['c1']);
      expect(_busy('c1'), findsNothing);
      expect(_menu(tester, 'c1').enabled, isTrue);
    });

    testWidgets('pause timeout in Amharic', (tester) async {
      await _pumpManage(
        tester,
        [_accepted('c1', 'አበበ')],
        am: true,
        setPaused: (id, paused, {required shopId}) =>
            Completer<ConnectionChange>().future,
      );
      await _confirmAction(tester, 'c1', 'employee-menu-pause');
      await _afterTimeout(tester, kEmployeeActionTimeout);
      expect(_busy('c1'), findsNothing);
      expect(
        find.text(
          'ለውጡ መቀመጡን ማረጋገጥ አልተቻለም። ኢንተርኔትዎን አረጋግጠው የሰራተኛውን ሁኔታ ይመልከቱ።',
        ),
        findsOneWidget,
      );
      expect(find.text('እንደገና ሞክር'), findsOneWidget);
    });

    testWidgets('remove: spinner ends, menu usable, internet message', (
      tester,
    ) async {
      await _pumpManage(
        tester,
        [_accepted('c1', 'Abebe'), _accepted('c3', 'Hana')],
        remove: _never,
      );
      await _confirmAction(tester, 'c1', 'employee-menu-remove');
      expect(_busy('c1'), findsOneWidget);
      expect(_menu(tester, 'c1').enabled, isFalse);

      await _afterTimeout(tester, kEmployeeActionTimeout);
      expect(_busy('c1'), findsNothing);
      // The "Removing…" progress snack is gone too.
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(_menu(tester, 'c1').enabled, isTrue);
      expect(
        find.text(
          'Internet is slow or unavailable. Check your connection and try again.',
        ),
        findsOneWidget,
      );
      // Not removed from the list: nothing was confirmed.
      expect(find.text('Abebe'), findsOneWidget);
    });

    testWidgets('cancel request: spinner ends, menu usable, internet message', (
      tester,
    ) async {
      await _pumpManage(
        tester,
        [_accepted('c1', 'Abebe'), _pending('c2', 'Hana')],
        am: true,
        cancel: _never,
      );
      await _confirmAction(tester, 'c2', 'employee-menu-cancel');
      expect(_busy('c2'), findsOneWidget);

      await _afterTimeout(tester, kEmployeeActionTimeout);
      expect(_busy('c2'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(_menu(tester, 'c2').enabled, isTrue);
      expect(
        find.text('ኢንተርኔት ቀርፋፋ ነው ወይም የለም። ኢንተርኔትዎን አረጋግጠው እንደገና ይሞክሩ።'),
        findsOneWidget,
      );
    });
  });

  group('edit page Save: a save that never answers', () {
    testWidgets('spinner ends, Save and Back enabled, internet message', (
      tester,
    ) async {
      var saves = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: EmployeeSettingsPage(
            isAmharic: false,
            employee: _accepted('c1', 'Abebe'),
            saveOverride: (_) {
              saves++;
              return Completer<void>().future;
            },
          ),
        ),
      );
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('employee-edit-name')),
        'Abebe Kebede',
      );
      await tester.tap(find.byKey(const ValueKey('employee-edit-save')));
      await _frames(tester);
      expect(find.byKey(const ValueKey('employee-edit-saving')), findsOneWidget);

      await _afterTimeout(tester, kEmployeeActionTimeout);
      expect(find.byKey(const ValueKey('employee-edit-saving')), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Save'), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(find.byKey(const ValueKey('employee-edit-save')))
            .onPressed,
        isNotNull,
      );
      expect(
        tester
            .widget<IconButton>(find.byKey(const ValueKey('employee-edit-back')))
            .onPressed,
        isNotNull,
      );
      expect(find.text(slowInternetText(false)), findsOneWidget);
      // Still open with the owner's edit, ready for another try.
      expect(find.byType(EmployeeSettingsPage), findsOneWidget);
      expect(find.text('Abebe Kebede'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('employee-edit-save')));
      await _frames(tester);
      expect(saves, 2);
      await _afterTimeout(tester, kEmployeeActionTimeout);
      expect(find.byKey(const ValueKey('employee-edit-saving')), findsNothing);
    });
  });

  group('add employee submit: an invitation that never answers', () {
    testWidgets('spinner ends, Save enabled, internet message', (tester) async {
      var calls = 0;
      await _openAddAndSubmit(tester, (_) {
        calls++;
        return Completer<InviteOutcome>().future;
      });
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(_addSaveButton(tester).onPressed, isNull);

      await _afterTimeout(tester, kInviteSubmitTimeout);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Save'), findsOneWidget);
      expect(_addSaveButton(tester).onPressed, isNotNull);
      expect(find.text(slowInternetText(false)), findsOneWidget);
      expect(find.byType(AddEmployeePage), findsOneWidget);
      expect(calls, 1);
    });
  });

  group('320x568: timeout messages do not overflow', () {
    for (final am in [true, false]) {
      final lang = am ? 'am' : 'en';

      testWidgets('pause unknown + Retry snack ($lang)', (tester) async {
        await _smallScreen(tester);
        await _pumpManage(
          tester,
          [_accepted('c1', 'N' * 40)..['role'] = 'R' * 30],
          am: am,
          setPaused: (id, paused, {required shopId}) =>
              Completer<ConnectionChange>().future,
        );
        await _confirmAction(tester, 'c1', 'employee-menu-pause');
        await _afterTimeout(tester, kEmployeeActionTimeout);
        expect(find.text(pauseUnconfirmedText(am)), findsOneWidget);
        expect(_retry, findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('remove internet snack ($lang)', (tester) async {
        await _smallScreen(tester);
        await _pumpManage(
          tester,
          [_accepted('c1', 'N' * 40)],
          am: am,
          remove: _never,
        );
        await _confirmAction(tester, 'c1', 'employee-menu-remove');
        await _afterTimeout(tester, kEmployeeActionTimeout);
        expect(find.text(slowInternetText(am)), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('add employee internet snack ($lang)', (tester) async {
        await _smallScreen(tester);
        await _openAddAndSubmit(
          tester,
          (_) => Completer<InviteOutcome>().future,
          am: am,
        );
        await _afterTimeout(tester, kInviteSubmitTimeout);
        expect(find.text(slowInternetText(am)), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
