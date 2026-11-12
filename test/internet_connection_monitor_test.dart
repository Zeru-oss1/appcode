import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/services/internet_connection_monitor.dart';

class _MonitorView extends StatelessWidget {
  const _MonitorView({required this.monitor});

  final InternetConnectionMonitor monitor;

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: ListenableBuilder(
        listenable: monitor,
        builder: (context, _) => Text(
          '${monitor.status.name}:${monitor.visible}',
          key: const ValueKey('monitor-state'),
        ),
      ),
    ),
  );
}

InternetConnectionMonitor _monitor({
  required Future<bool> Function() hasNetwork,
  required Future<ProbeResult> Function() probe,
  Stream<Object?>? networkChanges,
}) => InternetConnectionMonitor(
  hasNetwork: hasNetwork,
  probe: probe,
  networkChanges: networkChanges ?? Stream<Object?>.empty(),
);

Future<void> _mount(
  WidgetTester tester,
  InternetConnectionMonitor monitor,
) async {
  await tester.pumpWidget(_MonitorView(monitor: monitor));
  monitor.start();
  await tester.pump();
}

Future<void> Function() _cleanup(
  WidgetTester tester,
  InternetConnectionMonitor monitor, {
  StreamController<Object?>? changes,
}) {
  var complete = false;
  Future<void> dispose() async {
    if (complete) return;
    complete = true;
    await tester.pumpWidget(const SizedBox.shrink());
    monitor.dispose();
    await tester.pump();
    await changes?.close();
  }

  addTearDown(dispose);
  return dispose;
}

void main() {
  testWidgets(
    'retries after 5 seconds and rechecks connected after 60 seconds',
    (tester) async {
      var probes = 0;
      final monitor = _monitor(
        hasNetwork: () async => true,
        probe: () async =>
            ++probes == 1 ? ProbeResult.noAnswer : ProbeResult.ok,
      );
      _cleanup(tester, monitor);

      await _mount(tester, monitor);
      expect(probes, 1);
      expect(find.text('connecting:true'), findsOneWidget);

      await tester.pump(const Duration(seconds: 4, milliseconds: 999));
      expect(probes, 1);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      expect(probes, 2);
      expect(find.text('connected:true'), findsOneWidget);

      await tester.pump(const Duration(seconds: 59));
      expect(probes, 2);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(probes, 3);
    },
  );

  testWidgets('start is idempotent and subscribes to network changes once', (
    tester,
  ) async {
    var subscriptions = 0;
    var probes = 0;
    final changes = StreamController<Object?>.broadcast(
      onListen: () => subscriptions++,
    );
    final monitor = _monitor(
      hasNetwork: () async => true,
      probe: () async {
        probes++;
        return ProbeResult.ok;
      },
      networkChanges: changes.stream,
    );
    _cleanup(tester, monitor, changes: changes);

    await tester.pumpWidget(_MonitorView(monitor: monitor));
    monitor.start();
    monitor.start();
    await tester.pump();

    expect(subscriptions, 1);
    expect(probes, 1);
  });

  testWidgets(
    'pausing stops scheduled probes and resuming checks immediately',
    (tester) async {
      var probes = 0;
      final monitor = _monitor(
        hasNetwork: () async => true,
        probe: () async {
          probes++;
          return ProbeResult.noAnswer;
        },
      );
      _cleanup(tester, monitor);

      await _mount(tester, monitor);
      expect(probes, 1);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      await tester.pump(const Duration(seconds: 20));
      expect(probes, 1);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(probes, 2);
    },
  );

  testWidgets(
    'serializes a pending probe when a network event requests a check',
    (tester) async {
      final firstProbe = Completer<ProbeResult>();
      final changes = StreamController<Object?>.broadcast();
      var probes = 0;
      var activeProbes = 0;
      var maxActiveProbes = 0;
      final monitor = _monitor(
        hasNetwork: () async => true,
        probe: () async {
          probes++;
          activeProbes++;
          if (activeProbes > maxActiveProbes) maxActiveProbes = activeProbes;
          try {
            if (probes == 1) return await firstProbe.future;
            return ProbeResult.ok;
          } finally {
            activeProbes--;
          }
        },
        networkChanges: changes.stream,
      );
      _cleanup(tester, monitor, changes: changes);

      await _mount(tester, monitor);
      expect(probes, 1);
      changes.add(null);
      await tester.pump(const Duration(milliseconds: 700));
      expect(probes, 1);

      firstProbe.complete(ProbeResult.noAnswer);
      await tester.pump();
      await tester.pump();
      expect(probes, 2);
      expect(maxActiveProbes, 1);
      expect(monitor.status, NetStatus.connected);
    },
  );

  testWidgets(
    'disposing during a pending probe prevents callbacks and timers',
    (tester) async {
      final pendingProbe = Completer<ProbeResult>();
      var probes = 0;
      var notifications = 0;
      final monitor = _monitor(
        hasNetwork: () async => true,
        probe: () {
          probes++;
          return pendingProbe.future;
        },
      );
      final dispose = _cleanup(tester, monitor);
      monitor.addListener(() => notifications++);

      await _mount(tester, monitor);
      expect(probes, 1);
      await dispose();
      pendingProbe.complete(ProbeResult.ok);
      await tester.pump();
      await tester.pump(const Duration(seconds: 61));

      expect(probes, 1);
      expect(notifications, 0);
      expect(monitor.status, NetStatus.unknown);
    },
  );

  testWidgets(
    'classifies a thrown timeout as connecting when a network exists',
    (tester) async {
      final monitor = _monitor(
        hasNetwork: () async => true,
        probe: () async => throw TimeoutException('probe timed out'),
      );
      _cleanup(tester, monitor);

      await _mount(tester, monitor);

      expect(monitor.status, NetStatus.connecting);
      expect(find.text('connecting:true'), findsOneWidget);
    },
  );
}
