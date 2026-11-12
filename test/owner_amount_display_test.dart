import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/owner_screens/widgets/employee_card.dart';
import 'package:paybirr/owner_screens/widgets/messages/message_card.dart';
import 'package:paybirr/owner_screens/widgets/messages/messages_stats_strip.dart';
import 'package:paybirr/owner_screens/widgets/notification_log_tile.dart';
import 'package:paybirr/owner_screens/widgets/recent_message_tile.dart';

Future<void> _expectText(
  WidgetTester tester,
  Widget child,
  String expected,
) async {
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  expect(find.text(expected), findsOneWidget);
}

void main() {
  test('MessageCard amount formatter preserves cents and whole amounts', () {
    expect(formatAmountEtb(10.5), '10.50');
    expect(formatAmountEtb(10), '10');
  });

  for (final isAmharic in [false, true]) {
    final locale = isAmharic ? 'Amharic' : 'English';

    testWidgets(
      'owner amount widgets display cents and whole amounts ($locale)',
      (tester) async {
        final employeeText = isAmharic ? 'ከ 10.50 ብር በታች' : 'Under 10.50 ETB';
        await _expectText(
          tester,
          EmployeeCard(
            employeeName: 'Employee',
            phone: '0900000000',
            isPending: false,
            permissionType: 'threshold',
            thresholdAmount: 10.5,
            isAmharic: isAmharic,
            onEdit: () {},
            onRemove: () {},
          ),
          employeeText,
        );
        await _expectText(
          tester,
          EmployeeCard(
            employeeName: 'Employee',
            phone: '0900000000',
            isPending: false,
            permissionType: 'threshold',
            thresholdAmount: 10,
            isAmharic: isAmharic,
            onEdit: () {},
            onRemove: () {},
          ),
          isAmharic ? 'ከ 10 ብር በታች' : 'Under 10 ETB',
        );

        await _expectText(
          tester,
          NotificationLogTile(
            customerName: 'Customer',
            amount: 10.5,
            forwardedToEmployee: 'Employee',
            time: '12:00',
            isAmharic: isAmharic,
            status: 'shared',
          ),
          isAmharic ? 'መጠን: 10.50 ብር' : 'Amount: 10.50 ETB',
        );
        await _expectText(
          tester,
          NotificationLogTile(
            customerName: 'Customer',
            amount: 10,
            forwardedToEmployee: 'Employee',
            time: '12:00',
            isAmharic: isAmharic,
            status: 'shared',
          ),
          isAmharic ? 'መጠን: 10 ብር' : 'Amount: 10 ETB',
        );

        await _expectText(
          tester,
          RecentMessageTile(
            bank: 'Bank',
            customerName: 'Customer',
            amount: 10.5,
            forwardedToEmployee: 'Employee',
            time: '12:00',
            isForwarded: true,
            isAmharic: isAmharic,
          ),
          isAmharic ? '+10.50 ብር' : '+10.50 ETB',
        );
        await _expectText(
          tester,
          RecentMessageTile(
            bank: 'Bank',
            customerName: 'Customer',
            amount: 10,
            forwardedToEmployee: 'Employee',
            time: '12:00',
            isForwarded: true,
            isAmharic: isAmharic,
          ),
          isAmharic ? '+10 ብር' : '+10 ETB',
        );

        await _expectText(
          tester,
          MessagesStatsStrip(
            isAmharic: isAmharic,
            totalIncome: 10.5,
            forwardedCount: 1,
            pendingCount: 0,
            isAmountHidden: false,
            onToggleHidden: () {},
          ),
          isAmharic ? '10.50 ብር' : '10.50 ETB',
        );
        await _expectText(
          tester,
          MessagesStatsStrip(
            isAmharic: isAmharic,
            totalIncome: 10,
            forwardedCount: 1,
            pendingCount: 0,
            isAmountHidden: false,
            onToggleHidden: () {},
          ),
          isAmharic ? '10 ብር' : '10 ETB',
        );
      },
    );
  }

  testWidgets('hidden total income stays masked', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MessagesStatsStrip(
            isAmharic: false,
            totalIncome: 10.5,
            forwardedCount: 1,
            pendingCount: 0,
            isAmountHidden: true,
            onToggleHidden: () {},
          ),
        ),
      ),
    );

    expect(find.text('•••••'), findsOneWidget);
    expect(find.text('10.50 ETB'), findsNothing);
  });
}
