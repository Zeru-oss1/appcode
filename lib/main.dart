import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'firebase_options.dart';
import 'services/app_session.dart';
import 'services/firebase_service.dart' as fb; // Prefix to avoid conflict
import 'services/notification_listener_service.dart';
import 'services/background_notification_handler.dart';
import 'services/orphan_event_checker.dart'; // Phase 2: Retry Window
import 'screens/recovery_wrapper.dart'; // Phase 3: Recovery wrapper
import 'auth_screens/login/login_page.dart';
import 'auth_screens/pin_login_screen.dart';

// Global recovery state (Phase 3)
RecoveryState? _recoveryState;
List<Map<String, dynamic>>? _pendingEvents;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Firebase initialize with proper configuration
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // HEADLESS ISOLATE REGISTRATION
  await BackgroundNotificationHandler.registerCallback();
  debugPrint('✅ Background callback registered for headless isolate');

  // Load AppSession
  await AppSession.load();

  // DIRECTIVE 3: CRASH RECOVERY (MANDATORY)
  // Scenario: App crashed after Firestore write but before MethodChannel save
  // Result: businessId exists in Firestore but NOT in EncryptedSharedPreferences
  // Solution: Recover businessId from Firestore on startup
  await _recoverBusinessIdIfNeeded();

  // Debug: session state
  final hasSaved = await AppSession.hasSavedUser;
  debugPrint('─── AppSession.load() complete ───');
  debugPrint('  hasSavedUser : $hasSaved');
  debugPrint('  phoneNumber  : "${AppSession.phoneNumber}"');
  debugPrint('  role         : "${AppSession.role}"');
  debugPrint('  businessId   : "${AppSession.businessId}"');
  debugPrint('──────────────────────────────────');

  // Only the business owner's phone reads SMS/bank notifications
  if (hasSaved && AppSession.role == 'owner') {
    await NotificationListenerService.instance.initialize();
    debugPrint('✅ NotificationListenerService initialized (owner)');

    // Phase 2: Start OrphanEventChecker (retry window confirmation)
    OrphanEventChecker.start();
    debugPrint('✅ OrphanEventChecker started (retry window)');
  }

  runApp(const PayBirrApp());
}

/// DIRECTIVE 3: Recover businessId if app crashed during registration
/// SIMPLIFIED Architecture (ONLINE-GATED + Deterministic Recovery)
Future<void> _recoverBusinessIdIfNeeded() async {
  try {
    final user = FirebaseAuth.instance.currentUser;

    // Only recover for authenticated owners
    if (user == null || AppSession.role != 'owner') {
      _recoveryState = RecoveryState.success;
      return;
    }

    // Check if businessId is missing in AppSession
    if (AppSession.businessId.isNotEmpty) {
      debugPrint(
        '[RECOVERY] businessId already cached: ${AppSession.businessId}',
      );
      _recoveryState = RecoveryState.success;
      return; // Already have businessId
    }

    debugPrint(
      '[RECOVERY] businessId missing in AppSession - attempting recovery...',
    );

    // SIMPLIFIED RECOVERY: Just call getUserBusinessId (no complex reconciliation)
    // Step 1: Read from EncryptedPrefs (instant)
    // Step 2: If empty, query Firestore: where('ownerId', isEqualTo: uid).limit(1)
    // Step 3: If offline + empty, throw NETWORK_REQUIRED_FOR_RECOVERY
    try {
      final businessId = await fb.FirebaseService.getUserBusinessId(user.uid);

      if (businessId != null && businessId.isNotEmpty) {
        debugPrint('[RECOVERY] SUCCESS - Recovered businessId: $businessId');

        // Save to AppSession
        AppSession.businessId = businessId;
        await AppSession.save();

        _recoveryState = RecoveryState.success;
      } else {
        // No business found - first-time owner (safe to proceed to onboarding)
        debugPrint('[RECOVERY] No business found - first-time owner');
        _recoveryState = RecoveryState.success;
      }
    } on Exception catch (e) {
      if (e.toString().contains('NETWORK_REQUIRED_FOR_RECOVERY')) {
        debugPrint('[RECOVERY] Network unavailable - BLOCKING');
        _recoveryState = RecoveryState.networkRequired;
      } else {
        debugPrint('[RECOVERY] ERROR: $e');
        _recoveryState = RecoveryState.failed;
      }
    }
  } catch (e) {
    debugPrint('[RECOVERY] CRITICAL ERROR: $e');
    _recoveryState = RecoveryState.failed;
  }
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
      home: RecoveryWrapper(
        recoveryState: _recoveryState ?? RecoveryState.success,
        pendingEvents: _pendingEvents,
        child: _resolveHome(),
      ),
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
