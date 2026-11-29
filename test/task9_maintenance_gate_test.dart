import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/services/maintenance_service.dart';
import 'package:paybirr/shared_widgets/maintenance_gate.dart';

void main() {
  Widget wrapGate(
    MaintenanceService service, {
    bool isAmharic = true,
    VoidCallback? onChildTap,
  }) {
    return MaterialApp(
      home: MaintenanceGate(
        service: service,
        isAmharicOverride: isAmharic,
        child: Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: onChildTap,
              child: const Text('Underlying Content'),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('Maintenance OFF renders child normally without overlay',
      (tester) async {
    var tapped = false;
    final service = MaintenanceService(usePlatformChannel: false);
    addTearDown(service.dispose);

    await tester.pumpWidget(
      wrapGate(service, onChildTap: () => tapped = true),
    );

    expect(find.text('Underlying Content'), findsOneWidget);
    expect(find.text('አፑ ለጥገና ለጊዜው ተዘግቷል'), findsNothing);

    await tester.tap(find.text('Underlying Content'));
    expect(tapped, isTrue);
  });

  testWidgets('Maintenance ON blocks child and displays Amharic default copy',
      (tester) async {
    var tapped = false;
    final service = MaintenanceService(usePlatformChannel: false);
    addTearDown(service.dispose);
    service.applyStatusForTest(
      const MaintenanceStatus(enabled: true, message: ''),
    );

    await tester.pumpWidget(
      wrapGate(service, isAmharic: true, onChildTap: () => tapped = true),
    );

    expect(find.text('አፑ ለጥገና ለጊዜው ተዘግቷል'), findsOneWidget);
    expect(
      find.text('PayBirr በአሁኑ ጊዜ ጥገና ላይ ነው። እባክዎ ትንሽ ቆይተው እንደገና ይሞክሩ።'),
      findsOneWidget,
    );
    expect(find.text('እንደገና ሞክር'), findsOneWidget);

    await tester.tap(find.text('Underlying Content'), warnIfMissed: false);
    expect(tapped, isFalse);
  });

  testWidgets('Custom Firebase message overrides default body text',
      (tester) async {
    final service = MaintenanceService(usePlatformChannel: false);
    addTearDown(service.dispose);
    service.applyStatusForTest(
      const MaintenanceStatus(
        enabled: true,
        message: 'ለ30 ደቂቃ የደህንነት ዝመና ላይ ነን።',
      ),
    );

    await tester.pumpWidget(wrapGate(service, isAmharic: true));

    expect(find.text('ለ30 ደቂቃ የደህንነት ዝመና ላይ ነን።'), findsOneWidget);
  });

  testWidgets('Retry button calls refresh and unlocks immediately when OFF',
      (tester) async {
    var refreshCalls = 0;
    final service = MaintenanceService(
      usePlatformChannel: false,
      refreshState: () async {
        refreshCalls++;
        return MaintenanceStatus.off;
      },
    );
    addTearDown(service.dispose);
    service.applyStatusForTest(
      const MaintenanceStatus(enabled: true, message: ''),
    );

    await tester.pumpWidget(wrapGate(service, isAmharic: true));
    expect(find.text('አፑ ለጥገና ለጊዜው ተዘግቷል'), findsOneWidget);

    await tester.tap(find.text('እንደገና ሞክር'));
    await tester.pumpAndSettle();

    expect(refreshCalls, 1);
    expect(find.text('አፑ ለጥገና ለጊዜው ተዘግቷል'), findsNothing);
    expect(find.text('Underlying Content'), findsOneWidget);
  });

  testWidgets('Real-time status push locks and unlocks automatically',
      (tester) async {
    final service = MaintenanceService(usePlatformChannel: false);
    addTearDown(service.dispose);

    await tester.pumpWidget(wrapGate(service, isAmharic: false));
    expect(find.text('Temporarily Under Maintenance'), findsNothing);

    service.applyStatusForTest(
      const MaintenanceStatus(enabled: true, message: ''),
    );
    await tester.pump();
    expect(find.text('Temporarily Under Maintenance'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);

    service.applyStatusForTest(MaintenanceStatus.off);
    await tester.pump();
    expect(find.text('Temporarily Under Maintenance'), findsNothing);
  });

  testWidgets('Maintenance pauses and resumes Firestore network without losing child state',
      (tester) async {
    final networkStates = <bool>[];
    final service = MaintenanceService(
      usePlatformChannel: false,
      onFirestoreNetworkToggle: (enabled) async {
        networkStates.add(enabled);
      },
    );
    addTearDown(service.dispose);

    final controller = TextEditingController(text: 'keep-me');
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: MaintenanceGate(
          service: service,
          isAmharicOverride: true,
          child: Scaffold(
            body: TextField(controller: controller),
          ),
        ),
      ),
    );

    service.applyStatusForTest(
      const MaintenanceStatus(enabled: true, message: ''),
    );
    await tester.pump();
    expect(networkStates, [false]);
    expect(find.text('አፑ ለጥገና ለጊዜው ተዘግቷል'), findsOneWidget);

    service.applyStatusForTest(MaintenanceStatus.off);
    await tester.pump();
    expect(networkStates, [false, true]);
    expect(controller.text, 'keep-me');
  });

  testWidgets('Back button during Maintenance does not pop underlying Navigator routes',
      (tester) async {
    final service = MaintenanceService(usePlatformChannel: false);
    addTearDown(service.dispose);

    await tester.pumpWidget(
      MaintenanceBackGuard(
        service: service,
        child: MaterialApp(
          builder: (context, child) {
            return MaintenanceGate(
              service: service,
              isAmharicOverride: true,
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const Scaffold(
                        body: Center(child: Text('Second Route')),
                      ),
                    ),
                  );
                },
                child: const Text('Open Second'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Second'));
    await tester.pumpAndSettle();
    expect(find.text('Second Route'), findsOneWidget);

    // Enable Maintenance and simulate Android hardware/gesture Back press.
    service.applyStatusForTest(
      const MaintenanceStatus(enabled: true, message: ''),
    );
    await tester.pump();
    expect(find.text('አፑ ለጥገና ለጊዜው ተዘግቷል'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    // Gate remains visible AND the underlying second route was NOT popped.
    expect(find.text('አፑ ለጥገና ለጊዜው ተዘግቷል'), findsOneWidget);
    expect(find.text('Second Route'), findsOneWidget);

    // Once Maintenance turns OFF, user returns straight to the intact second route,
    // and Back works normally again.
    service.applyStatusForTest(MaintenanceStatus.off);
    await tester.pumpAndSettle();
    expect(find.text('አፑ ለጥገና ለጊዜው ተዘግቷል'), findsNothing);
    expect(find.text('Second Route'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Second Route'), findsNothing);
    expect(find.text('Open Second'), findsOneWidget);
  });
}
