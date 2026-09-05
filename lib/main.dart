import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'services/app_session.dart';
import 'services/notification_listener_service.dart';
import 'services/background_notification_handler.dart';
import 'auth_screens/login/login_page.dart';
import 'auth_screens/pin_login_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Firebase initialize with proper configuration
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // HEADLESS ISOLATE REGISTRATION
  // Register background callback for headless isolate execution
  // This allows background processing when app is killed
  await BackgroundNotificationHandler.registerCallback();
  debugPrint('✅ Background callback registered for headless isolate');

  // TODO: Replace with Firebase Auth / Firestore.
  await AppSession.load();

  // Debug: session state ን startup ላይ አረጋግጥ
  final hasSaved = await AppSession.hasSavedUser;
  debugPrint('─── AppSession.load() complete ───');
  debugPrint('  hasSavedUser : $hasSaved');
  debugPrint('  phoneNumber  : "${AppSession.phoneNumber}"');
  debugPrint('  PIN          : Secure storage (check PinService)');
  debugPrint('  role         : "${AppSession.role}"');
  debugPrint('  fullName     : "${AppSession.fullName}"');
  debugPrint('  businessName : "${AppSession.businessName}"');
  debugPrint('──────────────────────────────────');

  // Only the business owner's phone reads SMS/bank notifications.
  // Employees rely exclusively on Firestore + FCM (see PAYBIRR_RULES.md).
  if (hasSaved && AppSession.role == 'owner') {
    await NotificationListenerService.instance.initialize();
    debugPrint('✅ NotificationListenerService initialized (owner)');
  }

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

  /// FLOW B — ተመላሽ ተጠቃሚ: PIN + phoneNumber ሁለቱም ካሉ → PinLoginScreen ቀጥታ።
  /// FLOW A — አዲስ ተጠቃሚ: → LoginPage።
  Widget _resolveHome() {
    // hasSavedUser is now async - use FutureBuilder
    return FutureBuilder<bool>(
      future: AppSession.hasSavedUser,
      builder: (context, snapshot) {
        // Show loading while checking
        if (!snapshot.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final hasSavedUser = snapshot.data ?? false;

        if (hasSavedUser) {
          debugPrint(
            '[_resolveHome] hasSavedUser=true → PinLoginScreen (FLOW B)',
          );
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
      },
    );
  }
}
