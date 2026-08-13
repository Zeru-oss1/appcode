import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'services/app_session.dart';
import 'auth_screens/login/login_page.dart';
import 'auth_screens/pin_login_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Firebase initialize — required by firebase_core even before Auth/Firestore are used.
  // TODO: Replace with full Firebase configuration when backend is ready.
  await Firebase.initializeApp();

  // TODO: Replace with Firebase Auth / Firestore.
  await AppSession.load();

  // Debug: session state ን startup ላይ አረጋግጥ
  debugPrint('─── AppSession.load() complete ───');
  debugPrint('  hasSavedUser : ${AppSession.hasSavedUser}');
  debugPrint('  phoneNumber  : "${AppSession.phoneNumber}"');
  debugPrint('  pin          : "${AppSession.pin.isNotEmpty ? '****' : ''}"');
  debugPrint('  role         : "${AppSession.role}"');
  debugPrint('  fullName     : "${AppSession.fullName}"');
  debugPrint('  businessName : "${AppSession.businessName}"');
  debugPrint('──────────────────────────────────');

  runApp(const PayBirrApp());
}

class PayBirrApp extends StatelessWidget {
  const PayBirrApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'PayBirr',
      theme: ThemeData(
        primaryColor: const Color(0xFF0052CC),
        fontFamily: 'Roboto',
      ),
      home: _resolveHome(),
    );
  }

  /// FLOW B — ተመላሽ ተጠቃሚ: pin + phoneNumber ሁለቱም ካሉ → PinLoginScreen ቀጥታ።
  /// FLOW A — አዲስ ተጠቃሚ: → LoginPage።
  Widget _resolveHome() {
    // TODO: Replace with Firebase Auth / Firestore.
    if (AppSession.hasSavedUser) {
      debugPrint('[_resolveHome] hasSavedUser=true → PinLoginScreen (FLOW B)');
      return PinLoginScreen(
        language: AppSession.language,
        fullName: AppSession.fullName,
        phoneNumber: AppSession.phoneNumber,
        // FLOW B: onSuccess ምንም አይሆንም — navigation ሙሉ በሙሉ
        // PinLoginScreen._navigateAfterLogin() ውስጥ AppSession.role ላይ ተመስርቶ ይሰራል።
        onSuccess: () {},
      );
    }
    debugPrint('[_resolveHome] hasSavedUser=false → LoginPage (FLOW A)');
    return const LoginPage();
  }
}
