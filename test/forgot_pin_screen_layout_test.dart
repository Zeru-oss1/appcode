import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paybirr/auth_screens/forgot_pin_screen.dart';
import 'package:paybirr/core/core/app_colors.dart';

/// "PIN ይፍጠሩ" screen: keyboard layout, PIN digit colour, error box colour.
/// Written for the owner's own `flutter test` run; not run by the author.
Future<void> _pump(
  WidgetTester tester, {
  Size size = const Size(360, 640),
  double keyboard = 0,
  double textScale = 1,
  String language = 'English',
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: ForgotPinScreen(
        language: language,
        phoneNumber: '+251900000000',
        userProfile: const {},
      ),
    ),
  );
  await tester.pump();
}

double _visibleBottom(Size size, double keyboard) => size.height - keyboard;

void main() {
  const smallPhone = Size(320, 480);

  group('keyboard layout', () {
    for (final lang in ['English', 'አማርኛ']) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('no overflow, button reachable ($lang, x$scale)', (
          tester,
        ) async {
          await _pump(
            tester,
            size: smallPhone,
            keyboard: 260,
            textScale: scale,
            language: lang,
          );

          expect(tester.takeException(), isNull);
          final button = find.byType(ElevatedButton);
          expect(button, findsOneWidget);
          expect(
            tester.getRect(button).bottom,
            lessThanOrEqualTo(_visibleBottom(smallPhone, 260)),
          );
        });
      }
    }

    testWidgets('both PIN rows can be scrolled into view with keyboard open', (
      tester,
    ) async {
      await _pump(tester, size: smallPhone, keyboard: 260);

      final fields = find.byType(TextField);
      expect(fields, findsNWidgets(8));
      await tester.ensureVisible(fields.at(0));
      await tester.pump();
      await tester.ensureVisible(fields.at(7));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(fields.at(7)).bottom,
        lessThanOrEqualTo(_visibleBottom(smallPhone, 260)),
      );
    });

    testWidgets('error box and button both stay above the keyboard', (
      tester,
    ) async {
      await _pump(tester, size: smallPhone, keyboard: 260, textScale: 2);

      await tester.tap(find.byType(ElevatedButton));
      await tester.pump();

      expect(tester.takeException(), isNull);
      final visibleBottom = _visibleBottom(smallPhone, 260);
      expect(find.text('Enter 4-digit PIN'), findsOneWidget);
      expect(
        tester.getRect(find.text('Enter 4-digit PIN')).bottom,
        lessThanOrEqualTo(visibleBottom),
      );
      expect(
        tester.getRect(find.byType(ElevatedButton)).bottom,
        lessThanOrEqualTo(visibleBottom),
      );
    });

    testWidgets('typed digits and focus survive keyboard open / close', (
      tester,
    ) async {
      await _pump(tester, size: smallPhone);

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), '1');
      await tester.enterText(fields.at(1), '2');
      await tester.pump();
      final focusBefore = FocusManager.instance.primaryFocus;
      expect(focusBefore, isNotNull);

      for (final keyboard in [260.0, 0.0, 260.0]) {
        tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
        await tester.pump();
        expect(tester.takeException(), isNull);
      }

      expect(tester.widget<TextField>(fields.at(0)).controller!.text, '1');
      expect(tester.widget<TextField>(fields.at(1)).controller!.text, '2');
      expect(FocusManager.instance.primaryFocus, same(focusBefore));
    });
  });

  group('colours', () {
    testWidgets('PIN digits use AppColors.blue', (tester) async {
      await _pump(tester);
      for (final field in tester.widgetList<TextField>(
        find.byType(TextField),
      )) {
        expect(field.style?.color, AppColors.blue);
        expect(field.obscureText, isTrue);
      }
    });

    testWidgets(
      'error box is light grey; text, icon and field borders stay red',
      (tester) async {
        await _pump(tester);
        await tester.tap(find.byType(ElevatedButton));
        await tester.pump();

        final box = tester.widget<Container>(
          find
              .ancestor(
                of: find.text('Enter 4-digit PIN'),
                matching: find.byType(Container),
              )
              .first,
        );
        expect((box.decoration! as BoxDecoration).color, AppColors.greyLight);

        expect(
          tester.widget<Text>(find.text('Enter 4-digit PIN')).style?.color,
          Colors.red.shade700,
        );
        expect(
          tester.widget<Icon>(find.byIcon(Icons.error_outline)).color,
          Colors.red.shade700,
        );

        final fieldBox = tester.widget<Container>(
          find
              .ancestor(
                of: find.byType(TextField).first,
                matching: find.byType(Container),
              )
              .first,
        );
        expect(
          ((fieldBox.decoration! as BoxDecoration).border! as Border).top.color,
          Colors.red,
        );
      },
    );
  });
}
