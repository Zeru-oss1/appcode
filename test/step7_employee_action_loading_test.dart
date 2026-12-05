// Step 7 (O109): owner employee actions show a loading state. A confirmed
// pause / resume / remove / cancel puts a spinner on that row's ⋮ button and
// disables only that row's menu until the server answers; the edit page's
// Save shows a spinner and keeps the page open while saving.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/owner_screens/employee_settings_page.dart';
import 'package:paybirr/owner_screens/manage_employees_page.dart';
import 'package:paybirr/owner_screens/widgets/employees/connection_change_text.dart'
    show kEmployeeActionTimeout, pauseUnconfirmedText;
import 'package:paybirr/owner_screens/widgets/employees/employee_list_card.dart';
import 'package:paybirr/services/firebase_service.dart' show ConnectionChange;

Map<String, dynamic> _accepted(String connectionId, String name) => {
  'id': 'u-$connectionId',
  'connectionId': connectionId,
  'ownerBusinessId': 'shop1',
  'name': name,
  'phone': '+251911223344',
  'status': 'accepted',
  'isPending': false,
  'isPaused': false,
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

PopupMenuButton<Object?> _menu(WidgetTester tester, String id) =>
    tester.widget<PopupMenuButton<Object?>>(_menuButton(id));

/// A few frames without pumpAndSettle: a spinner never settles.
Future<void> _frames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _pumpManage(
  WidgetTester tester,
  List<Map<String, dynamic>> employees, {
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
          isAmharic: false,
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

/// Opens the ⋮ menu of [id], picks [item] and confirms with Yes.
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

void main() {
  group('employee rows: per-row loading state', () {
    testWidgets(
      'pause: spinner and disabled menu on that row only, until the server answers',
      (tester) async {
        final answer = Completer<ConnectionChange>();
        final calls = <(String, bool, String)>[];
        await _pumpManage(
          tester,
          [_accepted('c1', 'Abebe'), _accepted('c3', 'Hana')],
          setPaused: (id, paused, {required shopId}) {
            calls.add((id, paused, shopId));
            return answer.future;
          },
        );
        expect(_busy('c1'), findsNothing);
        expect(_menu(tester, 'c1').enabled, isTrue);

        await _confirmAction(tester, 'c1', 'employee-menu-pause');

        expect(calls, [('c1', true, 'shop1')]);
        expect(_busy('c1'), findsOneWidget);
        expect(_menu(tester, 'c1').enabled, isFalse);
        // The other employee stays usable.
        expect(_busy('c3'), findsNothing);
        expect(_menu(tester, 'c3').enabled, isTrue);

        // A second tap on the busy row opens nothing, sends nothing and does
        // not fall through to the edit page.
        await tester.tap(_menuButton('c1'));
        await _frames(tester);
        expect(find.byKey(const ValueKey('employee-menu-pause')), findsNothing);
        expect(find.byType(EmployeeSettingsPage), findsNothing);
        expect(calls, hasLength(1));

        // The other row's menu still opens.
        await tester.tap(_menuButton('c3'));
        await _frames(tester);
        expect(find.byKey(const ValueKey('employee-menu-pause')), findsOneWidget);
        await tester.tapAt(const Offset(5, 5)); // close it
        await _frames(tester);
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byKey(const ValueKey('employee-menu-pause')), findsNothing);

        answer.complete(ConnectionChange.saved);
        await _frames(tester);
        expect(_busy('c1'), findsNothing);
        expect(_menu(tester, 'c1').enabled, isTrue);
        expect(find.text('Employee paused'), findsOneWidget);
      },
    );

    testWidgets('pause timeout: spinner ends and the could-not-confirm text shows', (
      tester,
    ) async {
      final answer = Completer<ConnectionChange>();
      await _pumpManage(
        tester,
        [_accepted('c1', 'Abebe'), _accepted('c3', 'Hana')],
        setPaused: (id, paused, {required shopId}) => answer.future,
      );
      await _confirmAction(tester, 'c1', 'employee-menu-pause');
      expect(_busy('c1'), findsOneWidget);

      answer.complete(ConnectionChange.unknown);
      await _frames(tester);
      expect(_busy('c1'), findsNothing);
      expect(_menu(tester, 'c1').enabled, isTrue);
      // Pause / resume use their own outcome-unknown wording with Retry.
      expect(find.text(pauseUnconfirmedText(false)), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('remove: spinner and disabled menu on that row only', (
      tester,
    ) async {
      final answer = Completer<ConnectionChange>();
      final removes = <String>[];
      await _pumpManage(
        tester,
        [_accepted('c1', 'Abebe'), _accepted('c3', 'Hana')],
        remove: (id) {
          removes.add(id);
          return answer.future;
        },
      );
      await _confirmAction(tester, 'c1', 'employee-menu-remove');

      expect(removes, ['c1']);
      expect(_busy('c1'), findsOneWidget);
      expect(_menu(tester, 'c1').enabled, isFalse);
      expect(_menu(tester, 'c3').enabled, isTrue);

      await tester.tap(_menuButton('c1'));
      await _frames(tester);
      expect(find.byKey(const ValueKey('employee-menu-remove')), findsNothing);
      expect(removes, hasLength(1));

      answer.complete(ConnectionChange.saved);
      await _frames(tester);
      expect(_busy('c1'), findsNothing);
      expect(find.text('Employee removed'), findsOneWidget);
    });

    testWidgets('cancel request: spinner and disabled menu on that row only', (
      tester,
    ) async {
      final answer = Completer<ConnectionChange>();
      final cancels = <String>[];
      await _pumpManage(
        tester,
        [_accepted('c1', 'Abebe'), _pending('c2', 'Hana')],
        cancel: (id) {
          cancels.add(id);
          return answer.future;
        },
      );
      await _confirmAction(tester, 'c2', 'employee-menu-cancel');

      expect(cancels, ['c2']);
      expect(_busy('c2'), findsOneWidget);
      expect(_menu(tester, 'c2').enabled, isFalse);
      expect(_busy('c1'), findsNothing);
      expect(_menu(tester, 'c1').enabled, isTrue);

      answer.complete(ConnectionChange.stateChanged);
      await _frames(tester);
      expect(_busy('c2'), findsNothing);
      expect(_menu(tester, 'c2').enabled, isTrue);
      expect(
        find.text("The employee's status has changed — check the list."),
        findsOneWidget,
      );
    });
  });

  group('edit page: Save loading state', () {
    testWidgets('Save shows a spinner, is disabled and Back waits while saving', (
      tester,
    ) async {
      final answer = Completer<void>();
      var saves = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => EmployeeSettingsPage(
                      isAmharic: false,
                      employee: _accepted('c1', 'Abebe'),
                      saveOverride: (_) {
                        saves++;
                        return answer.future;
                      },
                    ),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('employee-edit-name')),
        'Abebe Kebede',
      );
      await tester.tap(find.text('Save'));
      await _frames(tester);

      expect(saves, 1);
      expect(find.byKey(const ValueKey('employee-edit-saving')), findsOneWidget);
      expect(find.text('Saving…'), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(find.byKey(const ValueKey('employee-edit-save')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<IconButton>(find.byKey(const ValueKey('employee-edit-back')))
            .onPressed,
        isNull,
      );

      // A second tap does not save twice.
      await tester.tap(find.byKey(const ValueKey('employee-edit-save')));
      await _frames(tester);
      expect(saves, 1);

      // System Back keeps the page open until the answer.
      await tester.state<NavigatorState>(find.byType(Navigator)).maybePop();
      await _frames(tester);
      expect(find.byType(EmployeeSettingsPage), findsOneWidget);

      answer.complete();
      await _frames(tester);
      expect(find.byKey(const ValueKey('employee-edit-saving')), findsNothing);
      expect(find.text('Save'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(find.byKey(const ValueKey('employee-edit-back')))
            .onPressed,
        isNotNull,
      );
    });
  });

  group('320x568 screen while busy: no overflow', () {
    Future<void> smallScreen(WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
    }

    for (final am in [true, false]) {
      final lang = am ? 'am' : 'en';

      testWidgets('busy card ($lang)', (tester) async {
        await smallScreen(tester);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ListView(
                children: [
                  EmployeeListCard(
                    isAmharic: am,
                    employee: _accepted('c1', 'N' * 40)..['role'] = 'R' * 30,
                    index: 1,
                    busy: true,
                    onManage: () {},
                    onRemove: (_) {},
                    onSetPaused: (id, paused) {},
                  ),
                ],
              ),
            ),
          ),
        );
        await _frames(tester);
        expect(_busy('c1'), findsOneWidget);
        expect(tester.takeException(), isNull);
        final size = tester.getSize(_menuButton('c1'));
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
      });

      testWidgets('edit page while saving ($lang)', (tester) async {
        await smallScreen(tester);
        await tester.pumpWidget(
          MaterialApp(
            home: EmployeeSettingsPage(
              isAmharic: am,
              employee: _accepted('c1', 'N' * 40),
              saveOverride: (_) => Completer<void>().future,
            ),
          ),
        );
        await tester.pump();
        await tester.enterText(
          find.byKey(const ValueKey('employee-edit-name')),
          'Abebe',
        );
        await tester.tap(find.byKey(const ValueKey('employee-edit-save')));
        await _frames(tester);
        expect(find.byKey(const ValueKey('employee-edit-saving')), findsOneWidget);
        expect(tester.takeException(), isNull);
        // The save never answers: let the timeout end it (no pending timer).
        await tester.pump(kEmployeeActionTimeout);
        await _frames(tester);
        expect(find.byKey(const ValueKey('employee-edit-saving')), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
