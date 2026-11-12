import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/employee_screens/more/employee_more_profile_card.dart';
import 'package:paybirr/employee_screens/widgets/employee_internet_pill.dart';
import 'package:paybirr/owner_screens/widgets/home/status_indicators/connection_badge.dart';

Widget _screen(InternetConnectionMonitor monitor, {bool isAmharic = false}) =>
    MaterialApp(
      home: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.blue,
          title: const Text('PayBirr'),
          actions: [
            EmployeeInternetPill(monitor: monitor, isAmharic: isAmharic),
          ],
        ),
        body: EmployeeMoreProfileCard(
          fullName: 'Abebe',
          phoneNumber: '+251900000000',
          internetMonitor: monitor,
          isAmharic: isAmharic,
        ),
      ),
    );

void main() {
  testWidgets('Home and More share one probe and hide Connected together', (
    tester,
  ) async {
    var probes = 0;
    final monitor = InternetConnectionMonitor(
      hasNetwork: () async => true,
      probe: () async {
        probes++;
        return ProbeResult.ok;
      },
      networkChanges: const Stream.empty(),
    );
    addTearDown(monitor.dispose);
    await tester.pumpWidget(_screen(monitor));
    await tester.pump();
    expect(probes, 1);
    expect(find.text('Connected'), findsNWidgets(2));
    expect(
      find.byKey(const ValueKey('employee-avatar-connection')),
      findsOneWidget,
    );
    expect(find.text('Online'), findsNothing);
    expect(find.textContaining('ሰከንድ'), findsNothing);
    expect(find.textContaining('seconds ago'), findsNothing);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Connected'), findsNothing);
    expect(
      find.byKey(const ValueKey('employee-avatar-connection')),
      findsNothing,
    );
    // Rebuilding a retained tab must not create a second probe or success flash.
    await tester.pumpWidget(_screen(monitor));
    await tester.pump();
    expect(probes, 1);
    expect(find.text('Connected'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('both places track no internet, connecting and recovery', (
    tester,
  ) async {
    final changes = StreamController<Object?>.broadcast();
    var network = false;
    var result = ProbeResult.noAnswer;
    var probes = 0;
    final monitor = InternetConnectionMonitor(
      hasNetwork: () async => network,
      probe: () async {
        probes++;
        return result;
      },
      networkChanges: changes.stream,
    );
    addTearDown(monitor.dispose);
    addTearDown(changes.close);
    await tester.pumpWidget(_screen(monitor));
    await tester.pump();
    expect(probes, 0);
    expect(find.text('No internet'), findsNWidgets(2));
    network = true;
    changes.add(null);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Connecting…'), findsNWidgets(2));
    result = ProbeResult.ok;
    changes.add(null);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Connected'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'owner badge retains its default rendering and three-second hide',
    (tester) async {
      final monitor = InternetConnectionMonitor(
        hasNetwork: () async => true,
        probe: () async => ProbeResult.ok,
        networkChanges: const Stream.empty(),
      );
      addTearDown(monitor.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ConnectionBadge(isAmharic: false, monitor: monitor),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Connected'), findsOneWidget);
      expect(tester.widget<Text>(find.text('Connected')).style!.fontSize, 10);
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Connected'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final amharic in [false, true]) {
    for (final result in [
      ProbeResult.noRoute,
      ProbeResult.noAnswer,
      ProbeResult.ok,
    ]) {
      testWidgets('compact layout and labels ($amharic, $result)', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final monitor = InternetConnectionMonitor(
          hasNetwork: () async => true,
          probe: () async => result,
          networkChanges: const Stream.empty(),
        );
        addTearDown(monitor.dispose);
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: _screen(monitor, isAmharic: amharic),
          ),
        );
        await tester.pump();
        final label = netStatusLabel(monitor.status, isAmharic: amharic);
        expect(find.text(label), findsNWidgets(2));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
