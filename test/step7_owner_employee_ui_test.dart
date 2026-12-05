// Step 7 (O109 / O64): add-employee form keeps name, role and phone only;
// the employee card has a ⋮ menu (Edit / Pause / Remove, or Cancel request);
// the edit page keeps name, role and a read-only phone.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/owner_screens/employee_settings_page.dart';
import 'package:paybirr/owner_screens/widgets/employees/add_employee_page.dart';
import 'package:paybirr/owner_screens/widgets/employees/employee_field_limits.dart';
import 'package:paybirr/owner_screens/widgets/employees/employee_list_card.dart';

final _menuItems = find.byWidgetPredicate((w) => w is PopupMenuItem);
final _name40 = 'N' * kEmployeeNameMaxLength;
final _role30 = 'R' * kEmployeeRoleMaxLength;

Future<void> _smallScreen(WidgetTester tester) async {
  tester.view.physicalSize = const Size(320, 568);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Future<void> _pumpAddPage(
  WidgetTester tester,
  Future<InviteOutcome> Function(Map<String, dynamic>) onSubmit, {
  bool am = false,
}) async {
  await tester.pumpWidget(
    MaterialApp(home: AddEmployeePage(isAmharic: am, onSubmit: onSubmit)),
  );
  await tester.pump();
}

Map<String, dynamic> _accepted({bool paused = false, String? name, String? role}) => {
  'id': 'u1',
  'connectionId': 'c1',
  'name': name ?? 'Abebe',
  'role': role,
  'phone': '+251911223344',
  'status': 'accepted',
  'isPending': false,
  'isPaused': paused,
  // Old documents still carry these; the card must not show them.
  'allowedBanks': ['Telebirr'],
  'workStartHour': 8,
  'workStartMinute': 0,
  'workEndHour': 17,
  'workEndMinute': 0,
};

Map<String, dynamic> _pending({String name = '', String? role}) => {
  'id': 'c2',
  'connectionId': 'c2',
  'name': name,
  'role': role,
  'phone': '+251922334455',
  'status': 'pending',
  'isPending': true,
  'isPaused': false,
};

class _Calls {
  int manage = 0;
  final cancels = <String>[];
  final removes = <String>[];
  final pauses = <(String, bool)>[];
}

Future<_Calls> _pumpCard(
  WidgetTester tester,
  Map<String, dynamic> employee, {
  bool am = false,
}) async {
  final calls = _Calls();
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ListView(
          children: [
            EmployeeListCard(
              isAmharic: am,
              employee: employee,
              index: 1,
              onManage: () => calls.manage++,
              onCancel: calls.cancels.add,
              onRemove: calls.removes.add,
              onSetPaused: (id, paused) => calls.pauses.add((id, paused)),
            ),
          ],
        ),
      ),
    ),
  );
  return calls;
}

Future<void> _openMenu(WidgetTester tester, String connectionId) async {
  await tester.tap(find.byKey(ValueKey('employee-menu-$connectionId')));
  await tester.pumpAndSettle();
}

void main() {
  group('add employee page', () {
    testWidgets('has only name, role and phone — no hours, no banks', (
      tester,
    ) async {
      await _pumpAddPage(tester, (_) async => const InviteOutcome.sent());
      expect(find.byType(TextField), findsNWidgets(3));
      expect(find.byType(Checkbox), findsNothing);
      expect(find.byIcon(Icons.access_time_rounded), findsNothing);
      expect(find.textContaining('Work Hours'), findsNothing);
      expect(find.textContaining('Payment Message Sources'), findsNothing);
    });

    testWidgets('submit passes name, role and phone (trimmed)', (tester) async {
      Map<String, dynamic>? sent;
      await _pumpAddPage(tester, (d) async {
        sent = d;
        return const InviteOutcome.failed('stay');
      });
      await tester.enterText(find.byType(TextField).at(0), '  Abebe Kebede ');
      await tester.enterText(find.byType(TextField).at(1), ' Cashier ');
      await tester.enterText(find.byType(TextField).at(2), '0911223344');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(sent, isNotNull);
      expect(sent!['name'], 'Abebe Kebede');
      expect(sent!['role'], 'Cashier');
      expect(sent!['phone'], '+251911223344');
      expect(sent!.containsKey('allowedBanks'), isFalse);
      expect(sent!.containsKey('workStartHour'), isFalse);
    });

    testWidgets('empty role sends no role', (tester) async {
      Map<String, dynamic>? sent;
      await _pumpAddPage(tester, (d) async {
        sent = d;
        return const InviteOutcome.failed('stay');
      });
      await tester.enterText(find.byType(TextField).at(0), 'Abebe');
      await tester.enterText(find.byType(TextField).at(1), '   ');
      await tester.enterText(find.byType(TextField).at(2), '0911223344');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(sent, isNotNull);
      expect(sent!['role'], isNull);
      expect(sent!.containsKey('role'), isFalse);
    });

    testWidgets('name is required (spaces only is empty)', (tester) async {
      var calls = 0;
      await _pumpAddPage(tester, (_) async {
        calls++;
        return const InviteOutcome.sent();
      });
      await tester.enterText(find.byType(TextField).at(0), '   ');
      await tester.enterText(find.byType(TextField).at(2), '0911223344');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(calls, 0);
      expect(find.byType(AddEmployeePage), findsOneWidget);
    });

    testWidgets('a 41-character name is refused with an error, not cut', (
      tester,
    ) async {
      var calls = 0;
      await _pumpAddPage(tester, (_) async {
        calls++;
        return const InviteOutcome.sent();
      });
      await tester.enterText(find.byType(TextField).at(0), 'a' * 41);
      await tester.enterText(find.byType(TextField).at(2), '0911223344');
      await tester.pump();
      // Typed text is kept whole; the error names the limit.
      expect(
        tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text,
        'a' * 41,
      );
      expect(
        find.text('Name must be $kEmployeeNameMaxLength characters or fewer'),
        findsOneWidget,
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(calls, 0);
      expect(find.byType(AddEmployeePage), findsOneWidget);
    });

    testWidgets('a 31-character role is refused with an error, not cut', (
      tester,
    ) async {
      var calls = 0;
      await _pumpAddPage(tester, (_) async {
        calls++;
        return const InviteOutcome.sent();
      });
      await tester.enterText(find.byType(TextField).at(0), 'Abebe');
      await tester.enterText(find.byType(TextField).at(1), 'b' * 31);
      await tester.enterText(find.byType(TextField).at(2), '0911223344');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(calls, 0);
      expect(
        find.text('Role must be $kEmployeeRoleMaxLength characters or fewer'),
        findsOneWidget,
      );
    });

    testWidgets('exactly 40 / 30 characters are sent whole', (tester) async {
      Map<String, dynamic>? sent;
      await _pumpAddPage(tester, (d) async {
        sent = d;
        return const InviteOutcome.failed('stay');
      });
      await tester.enterText(find.byType(TextField).at(0), _name40);
      await tester.enterText(find.byType(TextField).at(1), _role30);
      await tester.enterText(find.byType(TextField).at(2), '0911223344');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(sent!['name'], _name40);
      expect(sent!['role'], _role30);
    });

    testWidgets('emoji count by UTF-16 length: 20 fit a name, 21 do not', (
      tester,
    ) async {
      var calls = 0;
      await _pumpAddPage(tester, (_) async {
        calls++;
        return const InviteOutcome.failed('stay');
      });
      await tester.enterText(find.byType(TextField).at(2), '0911223344');
      await tester.enterText(find.byType(TextField).at(0), '😀' * 20);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(calls, 1);
      await tester.enterText(find.byType(TextField).at(0), '😀' * 21);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(calls, 1);
    });
  });

  group('employee list card', () {
    testWidgets('accepted: menu has exactly Edit / Pause / Remove', (
      tester,
    ) async {
      await _pumpCard(tester, _accepted());
      await _openMenu(tester, 'c1');
      expect(_menuItems, findsNWidgets(3));
      expect(find.byKey(const ValueKey('employee-menu-edit')), findsOneWidget);
      expect(find.byKey(const ValueKey('employee-menu-pause')), findsOneWidget);
      expect(find.byKey(const ValueKey('employee-menu-remove')), findsOneWidget);
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Pause employee'), findsOneWidget);
      expect(find.text('Remove'), findsOneWidget);
      expect(find.byKey(const ValueKey('employee-menu-resume')), findsNothing);
      expect(find.byKey(const ValueKey('employee-menu-cancel')), findsNothing);
    });

    testWidgets('paused: menu shows Resume instead of Pause', (tester) async {
      await _pumpCard(tester, _accepted(paused: true));
      expect(find.text('Paused'), findsOneWidget);
      await _openMenu(tester, 'c1');
      expect(_menuItems, findsNWidgets(3));
      expect(find.text('Resume employee'), findsOneWidget);
      expect(find.text('Pause employee'), findsNothing);
    });

    testWidgets('pending: only Cancel request', (tester) async {
      await _pumpCard(tester, _pending());
      await _openMenu(tester, 'c2');
      expect(_menuItems, findsOneWidget);
      expect(find.text('Cancel request'), findsOneWidget);
      expect(find.byKey(const ValueKey('employee-menu-cancel')), findsOneWidget);
    });

    testWidgets('pending row shows the owner-typed name and role', (
      tester,
    ) async {
      await _pumpCard(tester, _pending(name: 'Hana', role: 'Cashier'));
      expect(find.text('Hana'), findsOneWidget);
      expect(find.text('Cashier'), findsOneWidget);
    });

    testWidgets('pending without a name keeps the placeholder', (tester) async {
      await _pumpCard(tester, _pending());
      expect(find.text('Name pending'), findsOneWidget);
    });

    testWidgets('work hours and bank lines are gone', (tester) async {
      await _pumpCard(tester, _accepted());
      expect(find.textContaining('Work hours'), findsNothing);
      expect(find.textContaining('08:00'), findsNothing);
      expect(find.byIcon(Icons.access_time_rounded), findsNothing);
      expect(find.byIcon(Icons.account_balance_rounded), findsNothing);
      expect(find.text('Telebirr'), findsNothing);
    });

    testWidgets('showActions: false hides the menu', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EmployeeListCard(
              isAmharic: false,
              employee: _accepted(),
              index: 1,
              showActions: false,
              onManage: () {},
            ),
          ),
        ),
      );
      expect(find.byIcon(Icons.more_vert), findsNothing);
    });

    testWidgets('Edit calls onManage with no confirmation', (tester) async {
      final calls = await _pumpCard(tester, _accepted());
      await _openMenu(tester, 'c1');
      await tester.tap(find.byKey(const ValueKey('employee-menu-edit')));
      await tester.pumpAndSettle();
      expect(calls.manage, 1);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('Pause: No calls nothing, Pause passes paused: true and the id', (
      tester,
    ) async {
      final calls = await _pumpCard(tester, _accepted());
      await _openMenu(tester, 'c1');
      await tester.tap(find.byKey(const ValueKey('employee-menu-pause')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Use this when the employee is off work or on a break — until you resume, they cannot request or confirm payments.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('employee-confirm-no')));
      await tester.pumpAndSettle();
      expect(calls.pauses, isEmpty);
      expect(find.byType(AlertDialog), findsNothing);

      await _openMenu(tester, 'c1');
      await tester.tap(find.byKey(const ValueKey('employee-menu-pause')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('employee-confirm-yes')));
      await tester.pumpAndSettle();
      expect(calls.pauses, [('c1', true)]);
      expect(calls.removes, isEmpty);
      expect(calls.cancels, isEmpty);
      expect(calls.manage, 0);
    });

    testWidgets('Resume asks first, then passes paused: false and the id', (tester) async {
      final calls = await _pumpCard(tester, _accepted(paused: true));
      await _openMenu(tester, 'c1');
      await tester.tap(find.byKey(const ValueKey('employee-menu-resume')));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(calls.pauses, isEmpty);
      await tester.tap(find.byKey(const ValueKey('employee-confirm-yes')));
      await tester.pumpAndSettle();
      expect(calls.pauses, [('c1', false)]);
    });

    testWidgets('Remove: No calls nothing, Yes calls onRemove with the id once', (
      tester,
    ) async {
      final calls = await _pumpCard(tester, _accepted());
      await _openMenu(tester, 'c1');
      await tester.tap(find.byKey(const ValueKey('employee-menu-remove')));
      await tester.pumpAndSettle();
      expect(find.text('Do you want to remove this employee?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('employee-confirm-no')));
      await tester.pumpAndSettle();
      expect(calls.removes, isEmpty);

      await _openMenu(tester, 'c1');
      await tester.tap(find.byKey(const ValueKey('employee-menu-remove')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('employee-confirm-yes')));
      await tester.pumpAndSettle();
      expect(calls.removes, ['c1']);
      expect(calls.cancels, isEmpty);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('Cancel request: No calls nothing, Yes calls once', (
      tester,
    ) async {
      final calls = await _pumpCard(tester, _pending());
      await _openMenu(tester, 'c2');
      await tester.tap(find.byKey(const ValueKey('employee-menu-cancel')));
      await tester.pumpAndSettle();
      expect(find.text('Do you want to cancel this request?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('employee-confirm-no')));
      await tester.pumpAndSettle();
      expect(calls.cancels, isEmpty);

      await _openMenu(tester, 'c2');
      await tester.tap(find.byKey(const ValueKey('employee-menu-cancel')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('employee-confirm-yes')));
      await tester.pumpAndSettle();
      expect(calls.cancels, ['c2']);
      expect(calls.removes, isEmpty);
    });

    testWidgets('a confirmed action goes to the row the menu was opened on', (
      tester,
    ) async {
      final calls = _Calls();
      Widget card(Map<String, dynamic> employee) => MaterialApp(
        home: Scaffold(
          body: EmployeeListCard(
            isAmharic: false,
            employee: employee,
            index: 1,
            onManage: () {},
            onCancel: calls.cancels.add,
            onRemove: calls.removes.add,
            onSetPaused: (id, paused) => calls.pauses.add((id, paused)),
          ),
        ),
      );
      await tester.pumpWidget(card(_accepted()));
      await _openMenu(tester, 'c1');
      await tester.tap(find.byKey(const ValueKey('employee-menu-pause')));
      await tester.pumpAndSettle();
      // The list changes behind the dialog: another, already paused row.
      final other = _accepted(paused: true)..['connectionId'] = 'c9';
      await tester.pumpWidget(card(other));
      await tester.tap(find.byKey(const ValueKey('employee-confirm-yes')));
      await tester.pumpAndSettle();
      expect(calls.pauses, [('c1', true)]);
    });

    testWidgets('no callback, no item: the menu offers only what can run', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EmployeeListCard(
              isAmharic: false,
              employee: _accepted(),
              index: 1,
              onManage: () {},
              onRemove: (_) {},
            ),
          ),
        ),
      );
      await _openMenu(tester, 'c1');
      expect(find.byKey(const ValueKey('employee-menu-edit')), findsOneWidget);
      expect(find.byKey(const ValueKey('employee-menu-remove')), findsOneWidget);
      expect(find.byKey(const ValueKey('employee-menu-pause')), findsNothing);
      expect(find.byKey(const ValueKey('employee-menu-cancel')), findsNothing);
    });

    testWidgets('a row that is neither pending nor accepted has no menu', (
      tester,
    ) async {
      final employee = _accepted()..['status'] = 'removed';
      await _pumpCard(tester, employee);
      expect(find.byIcon(Icons.more_vert), findsNothing);
    });

    testWidgets('Amharic wording of the menu and the pause dialog', (
      tester,
    ) async {
      await _pumpCard(tester, _accepted(), am: true);
      await _openMenu(tester, 'c1');
      expect(find.text('አስተካክል'), findsOneWidget);
      expect(find.text('ለጊዜው አቁም'), findsOneWidget);
      expect(find.text('አስወግድ'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('employee-menu-pause')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'ከስራ ውጭ ወይም እረፍት ሲወጣ ይጠቀሙበት — እስኪፈቱት ድረስ ክፍያ መጠየቅና ማረጋገጥ አይችልም',
        ),
        findsOneWidget,
      );
      expect(find.text('አይ'), findsOneWidget);
      expect(find.text('አቁም'), findsOneWidget);
    });

    testWidgets('menu button is at least 48x48', (tester) async {
      await _pumpCard(tester, _accepted());
      final size = tester.getSize(find.byKey(const ValueKey('employee-menu-c1')));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    });
  });

  group('edit page', () {
    Future<void> pumpSettings(
      WidgetTester tester,
      Map<String, dynamic> employee, {
      bool am = false,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => EmployeeSettingsPage(
                      isAmharic: am,
                      employee: employee,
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
    }

    testWidgets('only name, role and a disabled phone; no hours/banks/pause/remove', (
      tester,
    ) async {
      await pumpSettings(tester, _accepted());
      expect(find.byType(TextField), findsNWidgets(3));
      final phone = tester.widget<TextField>(
        find.byKey(const ValueKey('employee-edit-phone')),
      );
      expect(phone.enabled, isFalse);
      expect(find.byType(Checkbox), findsNothing);
      expect(find.byType(Switch), findsNothing);
      expect(find.textContaining('Work Hours'), findsNothing);
      expect(find.textContaining('Payment Message Sources'), findsNothing);
      expect(find.textContaining('Remove'), findsNothing);
      // No role stored: the field is simply empty.
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('employee-edit-role')))
            .controller!
            .text,
        '',
      );
    });

    testWidgets('a name with only spaces is refused and the page stays', (
      tester,
    ) async {
      await pumpSettings(tester, _accepted());
      await tester.enterText(
        find.byKey(const ValueKey('employee-edit-name')),
        '   ',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.byType(EmployeeSettingsPage), findsOneWidget);
    });

    testWidgets('saving unchanged values closes without a write', (
      tester,
    ) async {
      await pumpSettings(tester, _accepted(role: 'Cashier'));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.byType(EmployeeSettingsPage), findsNothing);
    });

    TextField field(WidgetTester tester, String key) =>
        tester.widget<TextField>(find.byKey(ValueKey(key)));

    testWidgets('a name edited past 40 characters shows an error, no save', (
      tester,
    ) async {
      await pumpSettings(tester, _accepted());
      await tester.enterText(
        find.byKey(const ValueKey('employee-edit-name')),
        'a' * 41,
      );
      await tester.pump();
      // Kept whole, never cut.
      expect(field(tester, 'employee-edit-name').controller!.text, 'a' * 41);
      expect(
        find.text('Name must be $kEmployeeNameMaxLength characters or fewer'),
        findsOneWidget,
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      // Nothing was written and nothing was reported: page open, no snack.
      expect(find.byType(EmployeeSettingsPage), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('a role edited past 30 characters shows an error, no save', (
      tester,
    ) async {
      await pumpSettings(tester, _accepted(role: 'Cashier'));
      await tester.enterText(
        find.byKey(const ValueKey('employee-edit-role')),
        'r' * 31,
      );
      await tester.pump();
      expect(
        find.text('Role must be $kEmployeeRoleMaxLength characters or fewer'),
        findsOneWidget,
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.byType(EmployeeSettingsPage), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('a legacy 60-character name opens whole, with no error', (
      tester,
    ) async {
      final legacy = 'L' * 60;
      await pumpSettings(tester, _accepted(name: legacy));
      expect(field(tester, 'employee-edit-name').controller!.text, legacy);
      expect(find.textContaining('characters or fewer'), findsNothing);
    });

    testWidgets('saving an untouched legacy 60-character name closes, no write', (
      tester,
    ) async {
      await pumpSettings(tester, _accepted(name: 'L' * 60, role: 'Cashier'));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.byType(EmployeeSettingsPage), findsNothing);
    });

    testWidgets('a role edit does not flag the untouched legacy name', (
      tester,
    ) async {
      await pumpSettings(tester, _accepted(name: 'L' * 60));
      await tester.enterText(
        find.byKey(const ValueKey('employee-edit-role')),
        'r' * 31,
      );
      await tester.pump();
      expect(find.textContaining('Name must be'), findsNothing);
      expect(find.textContaining('Role must be'), findsOneWidget);
      // Fixing the role leaves nothing to flag at all.
      await tester.enterText(
        find.byKey(const ValueKey('employee-edit-role')),
        'Cashier',
      );
      await tester.pump();
      expect(find.textContaining('characters or fewer'), findsNothing);
      expect(field(tester, 'employee-edit-name').controller!.text, 'L' * 60);
    });
  });

  group('320x568 screen: no overflow, Amharic and English', () {
    for (final am in [true, false]) {
      final lang = am ? 'am' : 'en';

      testWidgets('card + menu + dialog ($lang)', (tester) async {
        await _smallScreen(tester);
        await _pumpCard(tester, _accepted(name: _name40, role: _role30), am: am);
        expect(tester.takeException(), isNull);
        await _openMenu(tester, 'c1');
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const ValueKey('employee-menu-pause')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });

      testWidgets('pending card + menu ($lang)', (tester) async {
        await _smallScreen(tester);
        await _pumpCard(tester, _pending(name: _name40, role: _role30), am: am);
        await _openMenu(tester, 'c2');
        expect(tester.takeException(), isNull);
      });

      testWidgets('add employee page ($lang)', (tester) async {
        await _smallScreen(tester);
        await _pumpAddPage(tester, (_) async => const InviteOutcome.sent(), am: am);
        await tester.enterText(find.byType(TextField).at(0), _name40);
        await tester.enterText(find.byType(TextField).at(1), _role30);
        await tester.enterText(find.byType(TextField).at(2), '0911223344');
        await tester.pump();
        expect(tester.takeException(), isNull);
      });

      testWidgets('edit page ($lang)', (tester) async {
        await _smallScreen(tester);
        await tester.pumpWidget(
          MaterialApp(
            home: EmployeeSettingsPage(
              isAmharic: am,
              employee: _accepted(name: _name40, role: _role30),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    }
  });
}
