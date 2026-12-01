import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/core/core/app_colors.dart';
import 'package:paybirr/services/app_session.dart';
import 'package:paybirr/services/app_update_service.dart';
import 'package:paybirr/services/maintenance_service.dart';
import 'package:paybirr/shared_widgets/app_update_gate.dart';
import 'package:paybirr/shared_widgets/maintenance_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String pkg = 'com.example.paybirr';
const String tg = 'https://t.me/Etpaybirr';

AppUpdateConfig cfg({
  int installed = 4,
  int min = 0,
  int latest = 0,
  String url = tg,
  String am = '',
  String en = '',
}) =>
    AppUpdateConfig(
      installedBuild: installed,
      minSupportedBuild: min,
      latestBuild: latest,
      url: url,
      messageAm: am,
      messageEn: en,
      packageName: pkg,
    );

const forceTitleAm = 'አፑን ማዘመን ያስፈልጋል';
const forceBodyAm = 'ለመቀጠል እባክዎ አፑን ያዘምኑ';
const softBodyAm = 'አዲስ ስሪት አለ';
const softLaterAm = 'ለጊዜው ተወው';
const ownerLineAm = 'አይጨነቁ፤ ክፍያዎች በስልክዎ ላይ መመዝገባቸውን ይቀጥላሉ።';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppSession.role = '';
    AppSession.signedOutOnDevice = false;
  });

  group('O97 decision (integer build numbers only)', () {
    test('all keys 0 → nothing changes', () {
      expect(decideAppUpdate(cfg()), AppUpdateDecision.none);
    });
    test('installed below min → force; same build → none', () {
      expect(decideAppUpdate(cfg(min: 5, latest: 5)), AppUpdateDecision.force);
      expect(decideAppUpdate(cfg(installed: 5, min: 5, latest: 5)),
          AppUpdateDecision.none);
    });
    test('installed below latest only → soft', () {
      expect(decideAppUpdate(cfg(latest: 5)), AppUpdateDecision.soft);
    });
    test('Console mistake min > latest → fail open', () {
      expect(decideAppUpdate(cfg(min: 99, latest: 5)), AppUpdateDecision.none);
    });
    test('unknown installed build (0) → fail open', () {
      expect(
          decideAppUpdate(cfg(installed: 0, min: 5)), AppUpdateDecision.none);
    });
    test('B1: empty link → no Play URL invented, fail open', () {
      expect(resolveAppUpdateUrl('', pkg), isNull);
      expect(resolveAppUpdateUrl('   ', pkg), isNull);
      expect(decideAppUpdate(cfg(min: 5, url: '')), AppUpdateDecision.none);
      expect(decideAppUpdate(cfg(latest: 5, url: '')), AppUpdateDecision.none);
    });
  });

  group('O97 W3 allowlist (V1: t.me/Etpaybirr + own Play page only)', () {
    test('allowed', () {
      for (final u in [
        tg,
        'https://t.me/Etpaybirr/',
        'https://t.me/etpaybirr',
        'https://play.google.com/store/apps/details?id=$pkg',
      ]) {
        expect(resolveAppUpdateUrl(u, pkg), isNotNull, reason: u);
      }
    });
    test('refused', () {
      for (final u in [
        'http://t.me/Etpaybirr',
        'https://t.me/OtherChannel',
        'https://t.me/Etpaybirr/123',
        'https://t.me/Etpaybirr?start=x',
        'https://telegram.me/Etpaybirr',
        'https://youtube.com/x',
        'https://youtu.be/x',
        'https://www.facebook.com/x',
        'https://drive.google.com/file/d/x',
        'https://play.google.com/store/apps/details?id=evil.app',
        'https://play.google.com/store/apps/dev?id=$pkg',
        'intent://x#Intent;end',
        'https://t.me.evil.com/Etpaybirr',
        'https://user@t.me/Etpaybirr',
        'https://t.me:8443/Etpaybirr',
        'not a url',
      ]) {
        expect(resolveAppUpdateUrl(u, pkg), isNull, reason: u);
      }
    });
    test('a refused link never blocks', () {
      expect(decideAppUpdate(cfg(min: 5, url: 'https://youtu.be/x')),
          AppUpdateDecision.none);
    });
  });

  group('O97 soft "Later" for 24 h', () {
    test('hidden 24 h for the same latest build, shown again for a newer one',
        () async {
      var now = DateTime(2026, 11, 29, 10);
      final s = AppUpdateService(usePlatformChannel: false, now: () => now);
      addTearDown(s.dispose);
      s.applyConfigForTest(cfg(latest: 5));
      expect(s.showSoftNotice, isTrue);

      await s.snoozeSoft();
      expect(s.showSoftNotice, isFalse);

      now = now.add(const Duration(hours: 23));
      expect(s.showSoftNotice, isFalse);

      now = now.add(const Duration(hours: 2));
      expect(s.showSoftNotice, isTrue);

      await s.snoozeSoft();
      s.applyConfigForTest(cfg(latest: 6));
      expect(s.showSoftNotice, isTrue);
    });
  });

  Widget app(
    AppUpdateService s, {
    MaintenanceService? maint,
    AppUpdateLinkOpener? opener,
    GlobalKey<NavigatorState>? navKey,
    bool am = true,
    Widget? home,
  }) {
    final m = maint ?? MaintenanceService(usePlatformChannel: false);
    return MaintenanceBackGuard(
      service: m,
      appUpdate: s,
      child: MaterialApp(
        navigatorKey: navKey,
        navigatorObservers: [s.navigatorObserver],
        builder: (context, child) => AppUpdateGate(
          service: s,
          isAmharicOverride: am,
          openLink: opener,
          child: MaintenanceGate(
            service: m,
            isAmharicOverride: am,
            child: child!,
          ),
        ),
        home: home ?? const Scaffold(body: Center(child: Text('Home'))),
      ),
    );
  }

  testWidgets('Force blocks the app, shows Update + Try again, no owner line',
      (tester) async {
    final s = AppUpdateService(usePlatformChannel: false);
    addTearDown(s.dispose);
    s.applyConfigForTest(cfg(min: 5, latest: 5));
    await tester.pumpWidget(app(s));

    expect(find.text(forceTitleAm), findsOneWidget);
    expect(find.text(forceBodyAm), findsOneWidget);
    expect(find.textContaining('አዲሱን ስሪት ይጫኑ'), findsNothing);
    expect(find.text('አዘምን'), findsOneWidget);
    expect(find.text('እንደገና ሞክር'), findsOneWidget);
    expect(find.text(ownerLineAm), findsNothing);

    // Installing build 5 unlocks it by itself.
    s.applyConfigForTest(cfg(installed: 5, min: 5, latest: 5));
    await tester.pump();
    expect(find.text(forceTitleAm), findsNothing);
  });

  testWidgets(
      'Owner line removed: hidden for employee, signed-out and signed-in owner',
      (tester) async {
    final s = AppUpdateService(usePlatformChannel: false);
    addTearDown(s.dispose);
    s.applyConfigForTest(cfg(min: 5));

    AppSession.role = 'employee';
    await tester.pumpWidget(app(s));
    expect(find.text(forceTitleAm), findsOneWidget);
    expect(find.text(ownerLineAm), findsNothing);

    AppSession.role = 'owner';
    AppSession.signedOutOnDevice = true;
    await tester.pumpWidget(app(s));
    await tester.pump();
    expect(find.text(ownerLineAm), findsNothing);

    AppSession.signedOutOnDevice = false;
    await tester.pumpWidget(app(s));
    await tester.pump();
    expect(find.text(forceTitleAm), findsOneWidget);
    expect(find.text(ownerLineAm), findsNothing);

    await tester.pumpWidget(app(s, am: false));
    await tester.pump();
    expect(find.text('Update required'), findsOneWidget);
    expect(find.textContaining('payments keep being recorded'), findsNothing);
  });

  testWidgets('English wording + W2 custom AM/EN messages', (tester) async {
    final s = AppUpdateService(usePlatformChannel: false);
    addTearDown(s.dispose);
    s.applyConfigForTest(cfg(min: 5));
    await tester.pumpWidget(app(s, am: false));
    expect(find.text('Update required'), findsOneWidget);
    expect(find.text('Update'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(
      find.text('Please update the app to continue.'),
      findsOneWidget,
    );

    s.applyConfigForTest(cfg(min: 5, am: 'የአማርኛ ጽሁፍ', en: 'English text'));
    await tester.pump();
    expect(find.text('English text'), findsOneWidget);
    expect(find.text('የአማርኛ ጽሁፍ'), findsNothing);

    await tester.pumpWidget(app(s, am: true));
    await tester.pump();
    expect(find.text('የአማርኛ ጽሁፍ'), findsOneWidget);
  });

  testWidgets('Force "Try again" unlocks when the Console value is fixed',
      (tester) async {
    var refreshed = 0;
    final s = AppUpdateService(
      usePlatformChannel: false,
      refreshConfig: () async {
        refreshed++;
        return cfg(min: 0);
      },
    );
    addTearDown(s.dispose);
    s.applyConfigForTest(cfg(min: 5));
    await tester.pumpWidget(app(s));
    expect(find.text(forceTitleAm), findsOneWidget);

    await tester.tap(find.text('እንደገና ሞክር'));
    await tester.pumpAndSettle();
    expect(refreshed, 1);
    expect(find.text(forceTitleAm), findsNothing);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('Back does not pass the Force screen', (tester) async {
    final s = AppUpdateService(usePlatformChannel: false);
    addTearDown(s.dispose);
    final navKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(app(s, navKey: navKey));
    navKey.currentState!.push(MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: Text('Second')),
    ));
    await tester.pumpAndSettle();

    s.applyConfigForTest(cfg(min: 5));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('Second'), findsOneWidget);
    expect(find.text(forceTitleAm), findsOneWidget);
  });

  testWidgets('Force and Maintenance both ON → Force is on top',
      (tester) async {
    final s = AppUpdateService(usePlatformChannel: false);
    final m = MaintenanceService(usePlatformChannel: false);
    addTearDown(s.dispose);
    addTearDown(m.dispose);
    m.applyStatusForTest(const MaintenanceStatus(enabled: true, message: ''));
    s.applyConfigForTest(cfg(min: 5));
    Uri? opened;
    await tester.pumpWidget(app(s, maint: m, opener: (u) async {
      opened = u;
      return true;
    }));

    expect(find.text(forceTitleAm), findsOneWidget);
    await tester.tap(find.text('አዘምን'));
    await tester.pump();
    expect(opened, Uri.parse(tg));
  });

  group('B2 cold start: no touch before the local read', () {
    testWidgets('cached Force blocks from the first tap', (tester) async {
      final read = Completer<AppUpdateConfig>();
      final s = AppUpdateService(
        usePlatformChannel: false,
        fetchConfig: () => read.future,
      );
      addTearDown(s.dispose);
      var taps = 0;
      await tester.pumpWidget(app(
        s,
        home: Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => taps++,
              child: const Text('Home button'),
            ),
          ),
        ),
      ));
      unawaited(s.initialize());
      await tester.pump();

      expect(s.isReady, isFalse);
      await tester.tap(find.text('Home button'), warnIfMissed: false);
      expect(taps, 0);

      read.complete(cfg(min: 5));
      await tester.pumpAndSettle();
      expect(s.isReady, isTrue);
      expect(find.text(forceTitleAm), findsOneWidget);
      await tester.tap(find.text('Home button'), warnIfMissed: false);
      expect(taps, 0);
    });

    testWidgets('no cached config → opens normally (fail open)',
        (tester) async {
      final read = Completer<AppUpdateConfig>();
      final s = AppUpdateService(
        usePlatformChannel: false,
        fetchConfig: () => read.future,
      );
      addTearDown(s.dispose);
      var taps = 0;
      await tester.pumpWidget(app(
        s,
        home: Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => taps++,
              child: const Text('Home button'),
            ),
          ),
        ),
      ));
      unawaited(s.initialize());
      await tester.pump();
      read.complete(AppUpdateConfig.off);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Home button'));
      expect(taps, 1);
      expect(find.text(forceTitleAm), findsNothing);
    });

    testWidgets('a failed local read still opens (fail open)', (tester) async {
      final s = AppUpdateService(
        usePlatformChannel: false,
        fetchConfig: () async => throw Exception('channel down'),
      );
      addTearDown(s.dispose);
      await tester.pumpWidget(app(s));
      await s.initialize();
      await tester.pumpAndSettle();
      expect(s.isReady, isTrue);
      expect(find.text(forceTitleAm), findsNothing);
    });
  });

  testWidgets('B3: Force closes the keyboard, keeps the screen state',
      (tester) async {
    final s = AppUpdateService(usePlatformChannel: false);
    addTearDown(s.dispose);
    final controller = TextEditingController();
    final field = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(field.dispose);
    await tester.pumpWidget(app(
      s,
      home: Scaffold(
        body: TextField(controller: controller, focusNode: field),
      ),
    ));
    await tester.tap(find.byType(TextField));
    await tester.enterText(find.byType(TextField), '250');
    expect(field.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);

    s.applyConfigForTest(cfg(min: 5));
    await tester.pumpAndSettle();

    expect(field.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'O97 Update');
    expect(controller.text, '250');

    // The field behind Force cannot take focus (so no keyboard) while blocked.
    field.requestFocus();
    await tester.pump();
    expect(field.hasFocus, isFalse);

    s.applyConfigForTest(cfg(installed: 5, min: 5));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(controller.text, '250');
  });

  testWidgets('W1: Soft notice returns on resume after 24 h', (tester) async {
    var now = DateTime(2026, 11, 29, 10);
    final s = AppUpdateService(usePlatformChannel: false, now: () => now);
    addTearDown(s.dispose);
    s.applyConfigForTest(cfg(latest: 5));
    await tester.pumpWidget(app(s));

    await tester.tap(find.text(softLaterAm));
    await tester.pumpAndSettle();
    expect(find.text(softLaterAm), findsNothing);

    now = now.add(const Duration(hours: 25));
    tester.binding
        .handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding
        .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text(softLaterAm), findsOneWidget);
  });

  testWidgets('Soft notice: new text, filled Update on top, Not now below',
      (tester) async {
    final s = AppUpdateService(usePlatformChannel: false);
    addTearDown(s.dispose);
    s.applyConfigForTest(cfg(latest: 5));
    await tester.pumpWidget(app(s));

    expect(find.text(softBodyAm), findsOneWidget);
    expect(find.text('አዘምን'), findsOneWidget);
    expect(find.text(softLaterAm), findsOneWidget);
    expect(find.text('በኋላ'), findsNothing);

    // Same filled blue style as the Force screen's «አዘምን».
    final update = tester.widget<ElevatedButton>(find.ancestor(
      of: find.text('አዘምን'),
      matching: find.byWidgetPredicate((w) => w is ElevatedButton),
    ));
    expect(update.style?.backgroundColor?.resolve(<WidgetState>{}),
        AppColors.blue);
    expect(update.style?.foregroundColor?.resolve(<WidgetState>{}),
        AppColors.white);
    // «ለጊዜው ተወው» stays a text button, stacked below «አዘምን».
    expect(
      find.ancestor(
        of: find.text(softLaterAm),
        matching: find.byType(TextButton),
      ),
      findsOneWidget,
    );
    expect(
      tester.getTopLeft(find.text('አዘምን')).dy,
      lessThan(tester.getTopLeft(find.text(softLaterAm)).dy),
    );

    await tester.pumpWidget(app(s, am: false));
    await tester.pump();
    expect(find.text('A new version is available.'), findsOneWidget);
    expect(find.text('Update'), findsOneWidget);
    expect(find.text('Not now'), findsOneWidget);
  });

  testWidgets('Soft notice: Not now hides it; waits while a pop-up is open',
      (tester) async {
    final s = AppUpdateService(usePlatformChannel: false);
    addTearDown(s.dispose);
    final navKey = GlobalKey<NavigatorState>();
    s.applyConfigForTest(cfg(latest: 5));
    await tester.pumpWidget(app(s, navKey: navKey));

    expect(find.text(softLaterAm), findsOneWidget);

    showDialog<void>(
      context: navKey.currentContext!,
      builder: (_) => const AlertDialog(content: Text('Payment pop-up')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Payment pop-up'), findsOneWidget);
    expect(find.text(softLaterAm), findsNothing);

    navKey.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text(softLaterAm), findsOneWidget);

    await tester.tap(find.text(softLaterAm));
    await tester.pumpAndSettle();
    expect(find.text(softLaterAm), findsNothing);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('Phone without a browser → message, no crash', (tester) async {
    final s = AppUpdateService(usePlatformChannel: false);
    addTearDown(s.dispose);
    s.applyConfigForTest(cfg(min: 5));
    await tester.pumpWidget(
      app(s, opener: (_) async => throw Exception('no browser')),
    );

    await tester.tap(find.text('አዘምን'));
    await tester.pumpAndSettle();
    expect(
        find.text('ሊንኩን መክፈት አልተቻለም። እባክዎ እንደገና ይሞክሩ።'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
